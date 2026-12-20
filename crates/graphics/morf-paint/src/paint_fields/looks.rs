//! The corners and seam a field layer names for itself.

use morf_scene::{NodeHandle, Scene, Value};
use morf_value::region::{BlendProfile, Corner, Corners};

use super::FieldDefaults;
use crate::sdf::RenderError;

/// How a layer's box corners are cut: its `corner`, `corner_steps` and
/// `corner_mix`.
pub(super) fn layer_corners(scene: &Scene, node: NodeHandle) -> Result<Corners, RenderError> {
    let kind = |item: &Value| match item {
        Value::String(name) => Corner::parse(name).unwrap_or_default(),
        _ => Corner::Round,
    };
    let kinds = match scene.current(node, "corner")? {
        Value::List(items) => {
            let mut kinds = [Corner::Round; 4];
            for (slot, item) in kinds.iter_mut().zip(items) {
                *slot = kind(item);
            }
            kinds
        }
        other => [kind(other); 4],
    };
    Ok(Corners {
        kinds,
        steps: scene.number(node, "corner_steps")?.clamp(1.0, 64.0) as f32,
        mix: scene.number(node, "corner_mix")?.clamp(0.0, 1.0) as f32,
    })
}

/// A shape's seam profile and stair count, the field's where it names none.
pub(super) fn layer_seam(
    scene: &Scene,
    node: NodeHandle,
    defaults: FieldDefaults,
) -> Result<(BlendProfile, f32), RenderError> {
    let profile =
        BlendProfile::parse(scene.string_value(node, "blend_profile")?).unwrap_or(defaults.profile);
    let steps = scene.number(node, "blend_steps")?;
    let steps = if steps < 0.0 {
        defaults.blend_steps
    } else {
        steps.clamp(1.0, 64.0) as f32
    };
    Ok((profile, steps))
}
