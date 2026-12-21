//! A field's composition on the CPU: `field.wgsl`'s `compose`, operator
//! for operator, over the distance functions `morf_value::region` keeps.
//! Culling asks it where a field can paint, and a hit test where it covers.

use std::sync::Arc;

use morf_value::region::{Operation, Shape, ShapeParams, combine_profiled, distance};

use super::fitted::{FittedOutline, fitted_twin, is_fitted};
use super::{MAX_FIELD_LAYERS, layer_frame};
use crate::commands::SdfLayer;

/// One layer with everything that does not depend on the point worked out.
pub(super) struct Prepared<'a> {
    pub(super) layer: &'a SdfLayer,
    centre: [f32; 2],
    /// The rotation's sine and cosine, as the shader turns the point.
    turn: Option<(f32, f32)>,
    frame: [f32; 4],
    scale: f32,
    pub(super) half: [f32; 2],
    params: ShapeParams,
    outline: Option<Arc<FittedOutline>>,
}

pub(super) fn prepare(layers: &[SdfLayer]) -> Vec<Prepared<'_>> {
    layers
        .iter()
        .take(MAX_FIELD_LAYERS)
        .map(|layer| {
            let (frame, scale) = layer_frame(layer.matrix);
            Prepared {
                layer,
                centre: [
                    (layer.bounds.x + layer.bounds.width / 2.0) as f32,
                    (layer.bounds.y + layer.bounds.height / 2.0) as f32,
                ],
                turn: (layer.rotation != 0.0).then(|| (-layer.rotation).to_radians().sin_cos()),
                frame,
                scale,
                half: [
                    (layer.bounds.width / 2.0) as f32,
                    (layer.bounds.height / 2.0) as f32,
                ],
                params: ShapeParams {
                    radii: layer.radii,
                    points: layer.points,
                    inner_radius: layer.inner_radius,
                    thickness: layer.thickness,
                    angle: layer.angle,
                    corners: layer.corners,
                    modifiers: layer.modifiers,
                },
                outline: is_fitted(layer).then(|| fitted_twin(layer)).flatten(),
            }
        })
        .collect()
}

/// Which layers a CPU composition takes, when some are fading: a fading
/// layer is there in some of the combinations the shader mixes and not in
/// others.
#[derive(Clone, Copy, Eq, PartialEq)]
pub(super) enum Take {
    /// Every layer, whatever its opacity.
    All,
    /// Every layer with any opacity.
    Present,
    /// The combination that covers the most: fading layers that add
    /// surface, and not those that take it away.
    Most,
    /// The one that covers the least: the other way about.
    Least,
}

/// Whether a composition taking `take` includes the layer at `index`.
fn takes(take: Take, index: usize, layer: &SdfLayer) -> bool {
    if take == Take::All {
        return true;
    }
    if layer.opacity <= 0.0 {
        return false;
    }
    if layer.opacity >= 1.0 || take == Take::Present {
        return true;
    }
    // The first layer is where the composition starts, which adds.
    let adds = index == 0
        || matches!(
            layer.operation,
            Operation::Union | Operation::SmoothUnion | Operation::Xor
        );
    adds == (take == Take::Most)
}

/// `field.wgsl`'s `compose` at `point` over the layers `take` takes.
pub(super) fn compose(layers: &[Prepared<'_>], point: [f32; 2], take: Take) -> f32 {
    compose_by(layers, point, take, &mut |_, prepared, local| {
        layer_value(prepared, local, &mut shape_distance)
    })
}

/// [`compose`] with each layer's distance at its local point read by
/// `value`, given the layer's index.
pub(super) fn compose_by(
    layers: &[Prepared<'_>],
    point: [f32; 2],
    take: Take,
    value: &mut dyn FnMut(usize, &Prepared<'_>, [f32; 2]) -> f32,
) -> f32 {
    let mut accumulated = 1e20_f32;
    let mut group = 0;
    for (index, prepared) in layers.iter().enumerate() {
        let layer = prepared.layer;
        // Left out as the shader leaves it out: joined to what is there as if
        // it were not, which every operator answers from `1e20` for nothing.
        if !takes(take, index, layer) {
            continue;
        }
        let offset = [point[0] - prepared.centre[0], point[1] - prepared.centre[1]];
        let turned = match prepared.turn {
            Some((sin, cos)) => [
                offset[0] * cos - offset[1] * sin,
                offset[0] * sin + offset[1] * cos,
            ],
            None => offset,
        };
        let frame = prepared.frame;
        let local = [
            frame[0] * turned[0] + frame[2] * turned[1],
            frame[1] * turned[0] + frame[3] * turned[1],
        ];
        let value = value(index, prepared, local);
        if index == 0 {
            accumulated = value;
            group = layer.blend_group;
            continue;
        }
        let mut operation = layer.operation;
        if layer.blend_group != 0 && group != 0 && layer.blend_group != group {
            operation = operation.hard();
        }
        let before = accumulated;
        accumulated = combine_profiled(
            operation,
            layer.profile,
            before,
            value,
            layer.blend,
            layer.blend_steps,
        );
        let adds = matches!(
            operation,
            Operation::Union | Operation::SmoothUnion | Operation::Xor
        );
        if adds && value < before {
            group = layer.blend_group;
        }
    }
    accumulated
}

/// A layer's distance at its local point, scaled out of its frame and
/// morphed, each of its shapes measured by `shape`.
pub(super) fn layer_value(
    prepared: &Prepared<'_>,
    local: [f32; 2],
    shape: &mut dyn FnMut(&Prepared<'_>, Shape, [f32; 2]) -> f32,
) -> f32 {
    let layer = prepared.layer;
    let start = shape(prepared, layer.shape, local) * prepared.scale;
    if layer.morph > 0.0 && layer.morph_to != layer.shape {
        let end = shape(prepared, layer.morph_to, local) * prepared.scale;
        start + (end - start) * layer.morph
    } else {
        start
    }
}

/// One shape's distance at a layer's local point: a fitted outline's from
/// its twin, in the physical pixels it was fitted in.
pub(super) fn shape_distance(prepared: &Prepared<'_>, shape: Shape, local: [f32; 2]) -> f32 {
    match (&prepared.outline, shape) {
        (Some(outline), Shape::Polygon) => {
            let at = (local[0] * outline.scale, local[1] * outline.scale);
            outline.fitted.distance(at) / outline.scale - prepared.layer.thickness
        }
        _ => distance(shape, &prepared.params, prepared.half, local),
    }
}
