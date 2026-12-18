//! Text shaping, measurement, and glyph rasterization for morf.

use std::collections::HashSet;
use std::io;
use std::path::Path;
use std::sync::{Arc, Mutex};

use cosmic_text::{Buffer, FontSystem, SwashCache};
use morf_layout::{TextAlignment, TextElide};
use morf_scene::{FastMap, FastSet, NodeHandle};

use crate::glyph_fields::FieldImage;

pub(crate) struct CachedBuffer {
    pub(crate) buffer: Buffer,
    input: Option<TextInput>,
    pub(crate) measured: morf_layout::Size,
    pub(crate) word_spacing: f32,
    pub(crate) alignment: TextAlignment,
    pub(crate) rich: Option<std::sync::Arc<morf_scene::RichText>>,
    pub(crate) axes: Vec<morf_layout::FontAxis>,
    pub(crate) optical: bool,
}

#[derive(Default)]
pub(crate) struct NodeBuffers {
    pub(crate) unconstrained: Option<CachedBuffer>,
    pub(crate) constrained: Option<CachedBuffer>,
    pub(crate) active_constrained: bool,
}

impl NodeBuffers {
    pub(crate) fn active(&self) -> Option<&CachedBuffer> {
        if self.active_constrained {
            self.constrained.as_ref()
        } else {
            self.unconstrained.as_ref()
        }
    }

    pub(crate) fn slot(&self, constrained: bool) -> Option<&CachedBuffer> {
        if constrained {
            self.constrained.as_ref()
        } else {
            self.unconstrained.as_ref()
        }
    }

    pub(crate) fn slot_mut(&mut self, constrained: bool) -> &mut Option<CachedBuffer> {
        if constrained {
            &mut self.constrained
        } else {
            &mut self.unconstrained
        }
    }
}

#[derive(Clone, Debug, Eq, PartialEq)]
struct TextInput {
    text: String,
    family: String,
    size: u64,
    width: Option<u64>,
    wrap: bool,
    alignment: TextAlignment,
    elide: TextElide,
    font_weight: u16,
    font_source: Option<String>,
    max_lines: usize,
    style: morf_layout::TextStyleKey,
}

/// A morph between two glyphs: the outlines paired, the box every frame is
/// measured over, and the frames themselves, measured as the morph reaches
/// them rather than all at once -- a word of new pairs measured up front
/// was a stall of a tenth of a second on the first frame of its motion.
pub(crate) struct MeasuredPair {
    pub(crate) paired: Vec<morf_vector::Paired>,
    pub(crate) area: glyph_fields::FieldBox,
    pub(crate) spread: f32,
    pub(crate) frames: Vec<Option<Arc<FieldImage>>>,
}

/// Two neighbouring frames of a morph, their atlas keys, and where between
/// them the glyph currently is.
pub(crate) type MorphStep = (Arc<FieldImage>, u64, Arc<FieldImage>, u64, f32);

/// How many shapes are measured along the way from one letter to the next.
///
/// The renderer interpolates the two either side of where it is, so this sets
/// how far apart those two are: enough of them that neighbours differ by a
/// twelfth of the journey, which is close enough that averaging their fields
/// has nothing left to get wrong.
pub(crate) const MORPH_FRAMES: usize = 13;

/// One glyph paired with the glyph it is turning into, if it has one, and how
/// far apart the two shapes are.
pub type GlyphPair = (RasterGlyph, Option<RasterGlyph>, f32);

/// Which of a node's two shaped runs a buffer holds.
///
/// A text node that is morphing has two: the text it is, and the text it is
/// turning into. Both have to stay shaped and measured, because the morph
/// interpolates between the two sets of glyphs rather than between two
/// pictures, so one key is not enough.
#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
pub(crate) struct BufferKey {
    pub(crate) node: NodeHandle,
    pub(crate) morph: bool,
}

impl BufferKey {
    pub(crate) fn own(node: NodeHandle) -> Self {
        Self { node, morph: false }
    }

    pub(crate) fn target(node: NodeHandle) -> Self {
        Self { node, morph: true }
    }
}

/// How many glyph fields are kept: plain glyphs plus the variable-font steps
/// `variations::FIELD_CAPACITY` already bounds.
const FIELD_CAPACITY: usize = 4096;
/// How many measured morphs between two glyphs are kept.
const FIELD_PAIR_CAPACITY: usize = 512;

pub(crate) struct FieldCache {
    pub(crate) fields: lru::Lru<u64, Option<Arc<FieldImage>>>,
    pub(crate) varied_field_keys: FastSet<u64>,
    pub(crate) varied_fields: usize,
}

impl FieldCache {
    fn new() -> Self {
        Self {
            fields: lru::Lru::new(FIELD_CAPACITY),
            varied_field_keys: FastSet::default(),
            varied_fields: 0,
        }
    }
}

/// Thread-safe LRU cache of rasterized glyph distance fields shared across renderers.
#[derive(Clone)]
pub struct SharedFieldCache(pub(crate) Arc<Mutex<FieldCache>>);

impl Default for SharedFieldCache {
    fn default() -> Self {
        Self(Arc::new(Mutex::new(FieldCache::new())))
    }
}

/// Shared font database, per-node shaped buffers, and glyph image cache.
pub struct TextSystem {
    fonts: FontSystem,
    glyphs: SwashCache,
    buffers: FastMap<BufferKey, NodeBuffers>,
    family_cache: FastMap<String, ResolvedFamily>,
    field_pairs: lru::Lru<(u64, u64), Option<MeasuredPair>>,
    outline_keys: FastMap<Box<str>, FastMap<char, Option<cosmic_text::CacheKey>>>,
    font_sources: HashSet<String>,
    has_custom_fonts: bool,
    fields: SharedFieldCache,
    terminal: terminal::TerminalCache,
    variations: variations::Variations,
}

/// Pixel format of one rasterized glyph image.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum RasterContent {
    /// One alpha byte per pixel.
    Mask,
    /// Four RGBA bytes per pixel.
    Color,
    /// One distance byte per pixel, measured at a fixed reference size.
    ///
    /// Shares the mask atlas — it is a single channel either way — but is read
    /// as a distance from the glyph edge rather than as coverage of it, so one
    /// entry draws the letter at any size.
    Field,
}

/// Positioned glyph bitmap ready for atlas upload.
#[derive(Clone, Debug, PartialEq)]
pub struct RasterGlyph {
    /// Process-local key identifying the cached raster image.
    pub cache_key: u64,
    /// Physical left edge relative to the render target.
    ///
    /// Fractional. A glyph measured once and drawn at any size has no reason to
    /// land on a whole pixel, and forcing it onto one is what makes letters sit
    /// unevenly apart — the spacing error is the rounding, accumulated across a
    /// word. Subpixel positioning is what a rasterizer used its subpixel bins
    /// for; a field needs only to be told where to go.
    pub x: f32,
    /// Physical top edge relative to the render target.
    pub y: f32,
    /// Bitmap width, in the pixels the bitmap was measured at.
    pub width: u32,
    /// Bitmap height, in the pixels the bitmap was measured at.
    pub height: u32,
    /// Quad width in physical pixels.
    ///
    /// The same as `width` for anything rasterized at the size it is drawn. A
    /// distance field is measured once at a reference size and then drawn at
    /// whatever size is asked for, so for those two this is the only place the
    /// two numbers part company: the atlas holds `width`, the screen gets this.
    pub draw_width: f32,
    /// Quad height in physical pixels.
    pub draw_height: f32,
    /// Bitmap pixel format.
    pub content: RasterContent,
    /// A styled run's own colour, straight RGBA, for text set in runs; `None`
    /// draws in the node's colour.
    pub tint: Option<[u8; 4]>,
    /// The logical size this glyph was set at when a run changed it; zero is
    /// the node's own size.
    pub font_size: f32,
    /// Tightly packed bitmap bytes.
    ///
    /// Shared rather than owned. The atlas reads these only on a miss — once a
    /// glyph is uploaded, every later frame finds it by key and never looks —
    /// but the bytes were copied out of the cache on every frame regardless,
    /// which for distance fields is a several-kilobyte memcpy per visible glyph
    /// per frame to hand over something nobody reads.
    pub data: Arc<Vec<u8>>,
}

pub(crate) fn system_database() -> &'static (String, cosmic_text::fontdb::Database) {
    static SCANNED: std::sync::OnceLock<(String, cosmic_text::fontdb::Database)> =
        std::sync::OnceLock::new();
    SCANNED.get_or_init(|| {
        let mut fonts = FontSystem::new();
        for path in morf_value::env::paths("MORF_FONT_PATH") {
            if path.is_dir() {
                fonts.db_mut().load_fonts_dir(&path);
            } else {
                let _ = fonts.db_mut().load_font_file(&path);
            }
        }
        configure_generic_families(&mut fonts);
        fonts.into_locale_and_db()
    })
}

fn system_fonts() -> FontSystem {
    let (locale, db) = system_database();
    FontSystem::new_with_locale_and_db(locale.clone(), db.clone())
}

/// Pre-warms the process font database, fontconfig preferences, and default UI faces.
pub fn warm_fonts() {
    warm_font_preferences();
    let mut fonts = system_fonts();
    let queries = [
        (
            cosmic_text::Family::SansSerif,
            400,
            cosmic_text::Style::Normal,
        ),
        (
            cosmic_text::Family::SansSerif,
            500,
            cosmic_text::Style::Normal,
        ),
        (
            cosmic_text::Family::SansSerif,
            600,
            cosmic_text::Style::Normal,
        ),
        (
            cosmic_text::Family::SansSerif,
            700,
            cosmic_text::Style::Normal,
        ),
        (
            cosmic_text::Family::SansSerif,
            400,
            cosmic_text::Style::Italic,
        ),
        (
            cosmic_text::Family::Monospace,
            400,
            cosmic_text::Style::Normal,
        ),
        (
            cosmic_text::Family::Monospace,
            700,
            cosmic_text::Style::Normal,
        ),
        (cosmic_text::Family::Serif, 400, cosmic_text::Style::Normal),
    ];
    for (family, weight, style) in queries {
        let weight = cosmic_text::Weight(weight);
        let query = cosmic_text::fontdb::Query {
            families: &[family],
            weight,
            stretch: cosmic_text::Stretch::Normal,
            style,
        };
        if let Some(id) = fonts.db().query(&query) {
            let _ = fonts.get_font(id, weight);
        }
    }
}

impl Default for TextSystem {
    fn default() -> Self {
        Self::new()
    }
}

impl TextSystem {
    /// Loads the system font database and initializes empty caches.
    pub fn new() -> Self {
        Self::with_field_cache(SharedFieldCache::default())
    }

    /// Loads the system font database using a shared glyph distance-field cache.
    pub fn with_field_cache(fields: SharedFieldCache) -> Self {
        Self {
            fonts: system_fonts(),
            glyphs: SwashCache::new(),
            buffers: FastMap::default(),
            family_cache: FastMap::default(),
            field_pairs: lru::Lru::new(FIELD_PAIR_CAPACITY),
            outline_keys: FastMap::default(),
            font_sources: HashSet::new(),
            has_custom_fonts: false,
            fields,
            terminal: terminal::TerminalCache::default(),
            variations: variations::Variations::default(),
        }
    }

    /// Loads one font file or every font below a directory.
    pub fn load_font_path(&mut self, path: impl AsRef<Path>) -> io::Result<usize> {
        let path = path.as_ref();
        let before = self.fonts.db().len();
        if path.is_dir() {
            self.fonts.db_mut().load_fonts_dir(path);
        } else {
            self.fonts.db_mut().load_font_file(path)?;
        }
        let loaded = self.fonts.db().len().saturating_sub(before);
        if loaded > 0 {
            self.has_custom_fonts = true;
            configure_generic_families(&mut self.fonts);
            self.family_cache.clear();
            self.buffers.clear();
            self.terminal = terminal::TerminalCache::default();
        }
        Ok(loaded)
    }

    /// Reports whether an exact family name exists in the loaded database.
    pub fn has_family(&self, family: &str) -> bool {
        installed_family(&self.fonts, family).is_some()
    }

    /// Resolves a family stack to an installed family or a generic fallback.
    pub fn resolved_family(&self, family: &str) -> String {
        if let Some(resolved) = self.family_cache.get(family) {
            return resolved.name().to_owned();
        }
        resolve_family(&self.fonts, family).name().to_owned()
    }

    fn load_font_source(&mut self, source: Option<&str>) {
        let Some(source) = source.filter(|source| !source.is_empty()) else {
            return;
        };
        if self.font_sources.insert(source.to_owned()) {
            let path = source.strip_prefix("file://").unwrap_or(source);
            let _ = self.load_font_path(path);
        }
    }

    /// Returns the shaped buffer retained for a text node.
    pub fn buffer(&self, node: NodeHandle) -> Option<&Buffer> {
        self.buffers
            .get(&BufferKey::own(node))
            .and_then(NodeBuffers::active)
            .map(|cached| &cached.buffer)
    }

    /// Provides mutable access to the glyph rasterization cache and font database.
    pub fn rasterizer(&mut self) -> (&mut FontSystem, &mut SwashCache) {
        (&mut self.fonts, &mut self.glyphs)
    }

    /// Drops the shaped buffer belonging to a removed scene node.
    pub fn remove(&mut self, node: NodeHandle) {
        self.buffers.remove(&BufferKey::own(node));
        self.buffers.remove(&BufferKey::target(node));
    }
}

pub(crate) fn normalize_font_weight(weight: f64) -> u16 {
    if weight.is_finite() {
        weight.round().clamp(100.0, 900.0) as u16
    } else {
        400
    }
}

mod caret;
mod edit;
mod elide;
mod families;
mod font_family;
pub use font_family::warm_font_preferences;
pub(crate) use font_family::{
    ResolvedFamily, cached_resolve_family, configure_generic_families, installed_family,
    resolve_family,
};
mod glyph_fields;
#[cfg(test)]
mod glyph_fields_reference;
mod glyph_morph;
mod glyph_steps;
pub use caret::{CaretLine, CaretMap, CaretRect, SpanRect};
pub use edit::{DEFAULT_HISTORY, EditBuffer};
pub mod fuzzy;
pub use families::{AxisRange, family_axes, family_files, file_axes, installed_families};
pub use glyph_morph::CONTOUR_POINTS as GLYPH_CONTOUR_POINTS;
/// A closed loop of an outline, for a caller pairing letters with shapes that
/// are not letters.
pub use morf_vector::Contour;
mod glyph_runs;
mod measure;
#[cfg(test)]
pub(crate) use elide::elided_text;
mod lru;
mod raster_glyph;
mod rich;
pub use rich::{LinkRect, SpanBand, SpanLine};
mod style;
pub use style::LineBand;
mod subpixel;
pub use subpixel::{FontSubpixel, LcdFilter, SubpixelOrder, font_subpixel};
mod terminal;
mod variations;
pub use terminal::{CellFace, CellText, drawn_here};

pub use glyph_fields::{
    FIELD_REFERENCE_PX as GLYPH_FIELD_REFERENCE_PX, FIELD_SPREAD_PX as GLYPH_FIELD_SPREAD_PX,
    field_units_per_logical_px,
};

#[cfg(test)]
mod axes_shaping_tests;
#[cfg(test)]
mod caret_tests;
#[cfg(test)]
mod probe_tests;
#[cfg(test)]
mod rich_tests;
#[cfg(test)]
mod style_tests;
#[cfg(test)]
mod tests;
#[cfg(test)]
mod variations_tests;
