//! Where a field layer sits in its field: its own layout box, or the box
//! of the node it tracks brought into the field's space.

use morf_layout::{Geometry, Layout, Transform2D};
use morf_scene::{NodeHandle, Scene, Value};

use crate::sdf::RenderError;

/// The identity as a column-major 2×2.
pub(super) const IDENTITY_LINEAR: [f32; 4] = [1.0, 0.0, 0.0, 1.0];

/// Where a layer sits in its field and how it is bent.
pub(super) struct Placement {
    pub(super) bounds: Geometry,
    pub(super) rotation: f32,
    pub(super) matrix: [f32; 4],
    pub(super) radii: [f32; 4],
}

/// What a tracking layer adds of its own on top of its node's placement.
pub(super) struct TrackedLayer {
    pub(super) rotation: f32,
    pub(super) matrix: [f32; 4],
    pub(super) radii: [f32; 4],
}

/// A layer's own `matrix`, or the identity.
pub(super) fn layer_matrix(scene: &Scene, node: NodeHandle) -> Result<[f32; 4], RenderError> {
    Ok(match scene.current(node, "matrix")? {
        Value::List(items) if items.len() == 4 => {
            let mut matrix = IDENTITY_LINEAR;
            for (slot, item) in matrix.iter_mut().zip(items) {
                if let Value::Number(value) = item {
                    *slot = *value as f32;
                }
            }
            matrix
        }
        _ => IDENTITY_LINEAR,
    })
}

/// Where `target` is drawn, as a layer in the field drawn through `field`.
///
/// The target's layout box through every transform above it and its own —
/// animated values, a stretch, a matrix — brought into the field's own space.
/// A scale along the axes becomes the layer's size, so a stretched panel is
/// still an exact rounded box with round corners; anything else (a turn, a
/// shear, a stretch along a diagonal) rides in the layer's matrix.
///
/// Nothing when the target is hidden, or not laid out in this surface.
pub(super) fn tracked_placement(
    scene: &Scene,
    layout: &Layout,
    target: NodeHandle,
    field: Transform2D,
    own: TrackedLayer,
) -> Result<Option<Placement>, RenderError> {
    let Some(geometry) = layout.geometry(target) else {
        return Ok(None);
    };
    let mut current = Some(target);
    while let Some(node) = current {
        if !scene.bool_value(node, "visible")? {
            return Ok(None);
        }
        current = scene.parent(node)?;
    }
    let Ok(drawn) = layout.chain_transform(scene, target) else {
        return Ok(None);
    };
    let Some(field_inverse) = field.inverse() else {
        return Ok(None);
    };
    let placed = field_inverse.then(drawn);
    let centre = placed.point(
        geometry.x + geometry.width / 2.0,
        geometry.y + geometry.height / 2.0,
    );
    let [a, b, c, d, _, _] = placed.matrix;
    // The node's map, then the layer's own turn and matrix inside it.
    let linear = multiply(
        [a as f32, b as f32, c as f32, d as f32],
        multiply(rotation_matrix(own.rotation), own.matrix),
    );
    let axis_aligned = linear[1].abs() < 1e-6 && linear[2].abs() < 1e-6;
    let (size, matrix, radii) = if axis_aligned && linear[0] > 0.0 && linear[3] > 0.0 {
        let (sx, sy) = (f64::from(linear[0]), f64::from(linear[3]));
        (
            (geometry.width * sx, geometry.height * sy),
            IDENTITY_LINEAR,
            own.radii.map(|radius| radius * linear[0].min(linear[3])),
        )
    } else {
        ((geometry.width, geometry.height), linear, own.radii)
    };
    Ok(Some(Placement {
        bounds: Geometry {
            x: centre.0 - size.0 / 2.0,
            y: centre.1 - size.1 / 2.0,
            width: size.0,
            height: size.1,
        },
        rotation: 0.0,
        matrix,
        radii,
    }))
}

/// `left * right`, both column major.
fn multiply(left: [f32; 4], right: [f32; 4]) -> [f32; 4] {
    [
        left[0] * right[0] + left[2] * right[1],
        left[1] * right[0] + left[3] * right[1],
        left[0] * right[2] + left[2] * right[3],
        left[1] * right[2] + left[3] * right[3],
    ]
}

/// A clockwise turn by `degrees` on a surface whose `y` grows downwards, as
/// the field's own `rotation` turns a layer.
fn rotation_matrix(degrees: f32) -> [f32; 4] {
    if degrees == 0.0 {
        return IDENTITY_LINEAR;
    }
    let (sin, cos) = degrees.to_radians().sin_cos();
    [cos, sin, -sin, cos]
}
