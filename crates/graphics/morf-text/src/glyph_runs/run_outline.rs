//! A run of text as one outline: shaped with its ligatures, every glyph's
//! outline placed where the shaper set it.

use std::hash::{DefaultHasher, Hash, Hasher};
use std::sync::Arc;

use morf_layout::FontAxis;
use morf_vector::Step;

use crate::TextSystem;

/// Runs kept at most before the cache starts over.
const KEPT_RUNS: usize = 256;

/// A run's outline at the reference size, y growing upwards from the first
/// baseline, and the line box it was set in.
#[derive(Clone, Debug, PartialEq)]
pub struct RunOutline {
    pub steps: Vec<Step>,
    /// `[left, bottom, right, top]` of the lines the run was set on.
    pub frame: [f32; 4],
}

impl TextSystem {
    /// `text` set in `family` (a weight may follow a NUL) at `axes`, as one
    /// outline; `None` when no glyph of it has an outline.
    pub fn run_outline(
        &mut self,
        text: &str,
        family: &str,
        axes: &[FontAxis],
    ) -> Option<Arc<RunOutline>> {
        let mut hasher = DefaultHasher::new();
        text.hash(&mut hasher);
        family.hash(&mut hasher);
        for axis in axes {
            axis.tag.hash(&mut hasher);
            axis.value.to_bits().hash(&mut hasher);
        }
        let key = hasher.finish();
        if let Some(known) = self.run_outlines.get(&key) {
            return known.clone();
        }
        if self.run_outlines.len() >= KEPT_RUNS {
            self.run_outlines.clear();
        }
        let outline = self.set_run(text, family, axes).map(Arc::new);
        self.run_outlines.insert(key, outline.clone());
        outline
    }

    fn set_run(&mut self, text: &str, family: &str, axes: &[FontAxis]) -> Option<RunOutline> {
        let size = crate::glyph_fields::FIELD_REFERENCE_PX;
        let mut buffer =
            cosmic_text::Buffer::new(&mut self.fonts, cosmic_text::Metrics::new(size, size));
        let (family, weight) = match family.split_once('\0') {
            Some((name, weight)) => (name, weight.parse::<u16>().ok()),
            None => (family, None),
        };
        let family = crate::cached_resolve_family(&self.fonts, &mut self.family_cache, family);
        let mut attrs = cosmic_text::Attrs::new()
            .family(family.family())
            .font_variations(crate::variations::font_variations(axes));
        if let Some(weight) = weight {
            attrs = attrs.weight(cosmic_text::Weight(weight));
        }
        buffer.set_text(text, &attrs, cosmic_text::Shaping::Advanced, None);
        buffer.shape_until_scroll(&mut self.fonts, false);
        let mut frame = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
        let mut glyphs = Vec::new();
        for run in buffer.layout_runs() {
            frame = [
                frame[0].min(0.0),
                frame[1].min(-(run.line_top + run.line_height)),
                frame[2].max(run.line_w),
                frame[3].max(-run.line_top),
            ];
            for glyph in run.glyphs {
                let mut key = glyph.physical((0.0, 0.0), 1.0).cache_key;
                key.font_size_bits = size.to_bits();
                key.x_bin = cosmic_text::SubpixelBin::Zero;
                key.y_bin = cosmic_text::SubpixelBin::Zero;
                let x = glyph.x + glyph.font_size * glyph.x_offset;
                let y = glyph.y - glyph.font_size * glyph.y_offset;
                glyphs.push((key, (x, -(run.line_y + y))));
            }
        }
        let mut steps = Vec::new();
        for (key, origin) in glyphs {
            let commands = match self.variations.coords(&mut self.fonts, &key, axes) {
                Some(coords) if !axes.is_empty() => self
                    .variations
                    .outline(&mut self.fonts, &key, &coords)
                    .map(|commands| crate::glyph_steps::steps(&commands)),
                _ => self
                    .glyphs
                    .get_outline_commands(&mut self.fonts, key)
                    .map(crate::glyph_steps::steps),
            };
            steps.extend(
                commands
                    .unwrap_or_default()
                    .into_iter()
                    .map(|step| moved(step, origin)),
            );
        }
        (!steps.is_empty()).then_some(RunOutline { steps, frame })
    }
}

fn moved(step: Step, (dx, dy): (f32, f32)) -> Step {
    match step {
        Step::Move(x, y) => Step::Move(x + dx, y + dy),
        Step::Line(x, y) => Step::Line(x + dx, y + dy),
        Step::Quad(cx, cy, x, y) => Step::Quad(cx + dx, cy + dy, x + dx, y + dy),
        Step::Cubic(ax, ay, bx, by, x, y) => {
            Step::Cubic(ax + dx, ay + dy, bx + dx, by + dy, x + dx, y + dy)
        }
        Step::Close => Step::Close,
    }
}
