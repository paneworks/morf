//! Outlines that walk onto no other, fitted to polygons at the size they are
//! drawn: a run of text, or a drawing. Each is fitted once per drawing, size
//! and corner cut, written where `field.wgsl`'s `sd_fitted` reads it, and
//! measured on the CPU by the same arithmetic.

use std::cell::RefCell;
use std::hash::{DefaultHasher, Hash, Hasher};
use std::sync::Arc;

use morf_scene::FastMap;
use morf_value::region::Corner;
use morf_vector::fit::{Cut, CutKind, Fitted, Placement, fit};

use super::glyph_layer::OUTLINE_SPAN;
use crate::commands::SdfLayer;

/// The shader's kind for a fitted outline, in place of `Polygon`'s.
pub(crate) const FITTED_CODE: u32 = 11;
/// How far a fitted outline may stray from its curves, in physical pixels.
pub const FIT_TOLERANCE: f32 = 0.125;
/// Fitted outlines kept at most before the cache starts over.
const KEPT: usize = 512;
/// The steps `corner_mix` moves a fitted outline's corners in.
const MIX_STEPS: f32 = 32.0;

/// An outline fitted in a layer's own physical space, centred on the layer,
/// and the physical pixels a logical one was at.
#[derive(Debug, PartialEq)]
pub struct FittedOutline {
    pub fitted: Fitted,
    pub scale: f32,
}

#[derive(Default)]
struct Kept {
    by_size: FastMap<u64, Option<Arc<FittedOutline>>>,
    by_layer: FastMap<u64, Arc<FittedOutline>>,
}

thread_local! {
    static KEPT_FITS: RefCell<Kept> = RefCell::new(Kept::default());
}

/// Whether a layer's outline is fitted rather than walked: a run of text, or
/// a drawing with nothing to morph into.
pub fn is_fitted(layer: &SdfLayer) -> bool {
    layer.run.is_some()
        || (layer.glyph.is_none()
            && layer.glyph_morph_to.is_none()
            && layer.svg_source.is_some()
            && layer.svg_source_morph_to.is_none())
}

/// The layer's outline fitted at `scale`, fitted now when it has not been
/// at that size.
pub(crate) fn fitted_outline(
    layer: &SdfLayer,
    scale: f64,
    text: &mut morf_text::TextSystem,
    drawings: &mut morf_vector::svg::SvgOutlines,
) -> Option<Arc<FittedOutline>> {
    let identity = identity(layer);
    let mut hasher = DefaultHasher::new();
    identity.hash(&mut hasher);
    scale.to_bits().hash(&mut hasher);
    let sized = hasher.finish();
    if let Some(found) = KEPT_FITS.with_borrow(|kept| kept.by_size.get(&sized).cloned()) {
        if let Some(outline) = &found {
            KEPT_FITS.with_borrow_mut(|kept| kept.by_layer.insert(identity, Arc::clone(outline)));
        }
        return found;
    }
    let outline = fit_layer(layer, scale, text, drawings).map(Arc::new);
    KEPT_FITS.with_borrow_mut(|kept| {
        if kept.by_size.len() >= KEPT {
            kept.by_size.clear();
            kept.by_layer.clear();
        }
        kept.by_size.insert(sized, outline.clone());
        if let Some(outline) = &outline {
            kept.by_layer.insert(identity, Arc::clone(outline));
        }
    });
    outline
}

/// The outline last fitted for a layer like this one, at whatever scale:
/// the CPU's twin of what the shader measures.
pub fn fitted_twin(layer: &SdfLayer) -> Option<Arc<FittedOutline>> {
    let identity = identity(layer);
    KEPT_FITS.with_borrow(|kept| kept.by_layer.get(&identity).cloned())
}

/// A layer's fitted outline packed after `outlines`: its params, and its
/// loop count (0 when it has none).
pub(crate) fn fitted_params(
    layer: &SdfLayer,
    scale: f64,
    outlines: &mut Vec<[f32; 2]>,
    text: &mut morf_text::TextSystem,
    drawings: &mut morf_vector::svg::SvgOutlines,
) -> ([f32; 4], f32) {
    let thickness = (f64::from(layer.thickness) * scale) as f32;
    let plain = [0.0, layer.points, layer.inner_radius, thickness];
    let Some(outline) = fitted_outline(layer, scale, text, drawings) else {
        return (plain, 0.0);
    };
    let first = pack(&outline.fitted, outlines);
    (
        [first as f32, plain[1], plain[2], plain[3]],
        outline.fitted.loops.len() as f32,
    )
}

/// Writes a fitted outline where the shader reads it, returning where it
/// starts. Four entries a loop come first: where its points start and how
/// many, where its edge boxes start and its role (a body's hole count plus
/// one, or -1 for a hole), and its box. The points follow, then the boxes,
/// each over `OUTLINE_SPAN` edges; offsets count from the start.
pub(crate) fn pack(fitted: &Fitted, outlines: &mut Vec<[f32; 2]>) -> usize {
    const SLACK: f32 = 1.0 / 1024.0;
    let first = outlines.len();
    let points: usize = fitted.loops.iter().map(|each| each.points.len()).sum();
    let mut point_at = fitted.loops.len() * 4;
    let mut box_at = point_at + points;
    for each in &fitted.loops {
        let role = each.holes.map_or(-1.0, |holes| holes as f32 + 1.0);
        outlines.push([point_at as f32, each.points.len() as f32]);
        outlines.push([box_at as f32, role]);
        outlines.push([each.low.0, each.low.1]);
        outlines.push([each.high.0, each.high.1]);
        point_at += each.points.len();
        box_at += each.points.len().div_ceil(OUTLINE_SPAN) * 2;
    }
    for each in &fitted.loops {
        outlines.extend(each.points.iter().map(|point| [point.0, point.1]));
    }
    for each in &fitted.loops {
        let count = each.points.len();
        for span in (0..count).step_by(OUTLINE_SPAN) {
            let mut low = [f32::MAX, f32::MAX];
            let mut high = [f32::MIN, f32::MIN];
            for step in 0..=OUTLINE_SPAN.min(count - span) {
                let point = each.points[(span + step) % count];
                low = [low[0].min(point.0), low[1].min(point.1)];
                high = [high[0].max(point.0), high[1].max(point.1)];
            }
            let slack = SLACK * (1.0 + (high[0] - low[0]).max(high[1] - low[1]));
            outlines.push([low[0] - slack, low[1] - slack]);
            outlines.push([high[0] + slack, high[1] + slack]);
        }
    }
    first
}

/// What a layer's fitted outline depends on, but for the scale.
fn identity(layer: &SdfLayer) -> u64 {
    let mut hasher = DefaultHasher::new();
    if let Some(run) = &layer.run {
        run.text.hash(&mut hasher);
        run.family.hash(&mut hasher);
        for axis in &run.axes {
            axis.tag.hash(&mut hasher);
            axis.value.to_bits().hash(&mut hasher);
        }
    } else {
        layer.svg_source.hash(&mut hasher);
    }
    layer.fit_canvas.hash(&mut hasher);
    layer.bounds.width.to_bits().hash(&mut hasher);
    layer.bounds.height.to_bits().hash(&mut hasher);
    layer.corners.kinds[0].hash(&mut hasher);
    layer.corners.steps.to_bits().hash(&mut hasher);
    mix_of(layer).to_bits().hash(&mut hasher);
    layer.radii[0].to_bits().hash(&mut hasher);
    hasher.finish()
}

/// How far a layer's corners are from round to their kind, in the
/// thirty-seconds an outline is fitted at.
fn mix_of(layer: &SdfLayer) -> f32 {
    (layer.corners.mix.clamp(0.0, 1.0) * MIX_STEPS).round() / MIX_STEPS
}

fn fit_layer(
    layer: &SdfLayer,
    scale: f64,
    text: &mut morf_text::TextSystem,
    drawings: &mut morf_vector::svg::SvgOutlines,
) -> Option<FittedOutline> {
    let half = (
        (layer.bounds.width / 2.0 * scale) as f32,
        (layer.bounds.height / 2.0 * scale) as f32,
    );
    let cut = cut_of(layer, scale);
    let fitted = match &layer.run {
        Some(run) => {
            let outline = text.run_outline(&run.text, &run.family, &run.axes)?;
            let frame = layer.fit_canvas.then_some(outline.frame);
            fit(
                &outline.steps,
                Placement { frame, half },
                FIT_TOLERANCE,
                cut,
            )
        }
        None => {
            let outline = drawings.written(layer.svg_source.as_deref()?)?;
            let frame = layer
                .fit_canvas
                .then_some([0.0, -outline.height, outline.width, 0.0]);
            fit(
                &outline.steps,
                Placement { frame, half },
                FIT_TOLERANCE,
                cut,
            )
        }
    };
    (!fitted.loops.is_empty()).then_some(FittedOutline {
        fitted,
        scale: scale as f32,
    })
}

/// The cut a layer's first corner names, in physical pixels, mixed from
/// round as its `corner_mix` says.
fn cut_of(layer: &SdfLayer, scale: f64) -> Option<Cut> {
    let radius = (f64::from(layer.radii[0]) * scale) as f32;
    let mix = mix_of(layer);
    let kind = match layer.corners.kinds[0] {
        Corner::Round => CutKind::Round,
        Corner::Chamfer => CutKind::Chamfer,
        Corner::Notch => CutKind::Notch,
        Corner::Steps => CutKind::Steps(layer.corners.steps.round().clamp(1.0, 64.0) as u32),
        Corner::Square if mix >= 1.0 => return None,
        Corner::Square => CutKind::Square,
    };
    (radius > 0.0).then_some(Cut { kind, radius, mix })
}
