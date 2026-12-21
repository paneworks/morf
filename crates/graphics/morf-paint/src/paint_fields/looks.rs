//! What a field and its layers name for their look: corners and seams, a
//! layer's own outline and what moves or repeats it, and the field's outline
//! dashes, trim and effects.

use std::hash::{DefaultHasher, Hash, Hasher};

use morf_scene::{Color, Gradient, NodeHandle, Scene, Value};
use morf_value::region::{BlendProfile, Corner, Corners, Modifiers, jitter, noise_phase};

use super::FieldDefaults;
use crate::commands::{FieldLook, Glow, InnerShadow, Rim};
use crate::effects::apply_overlay;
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

/// What a layer names for its own outline and what moves it: noise read at
/// the scene's clock, repetition, scanlines, and where its jitter has it now.
pub(super) struct LayerLook {
    pub(super) modifiers: Modifiers,
    pub(super) scanlines: [f32; 2],
    pub(super) stroke_color: Color,
    pub(super) stroke_width: f32,
    pub(super) jitter: [f32; 2],
}

pub(super) fn layer_look(
    scene: &Scene,
    node: NodeHandle,
    defaults: FieldDefaults,
) -> Result<LayerLook, RenderError> {
    let number = |name: &str| -> Result<f32, RenderError> { Ok(scene.number(node, name)? as f32) };
    let clock = scene.clock();
    let mut hasher = DefaultHasher::new();
    node.hash(&mut hasher);
    Ok(LayerLook {
        modifiers: Modifiers {
            noise_amplitude: number("noise_amplitude")?,
            noise_scale: number("noise_scale")?.max(0.01),
            noise_phase: noise_phase(clock, number("noise_speed")?),
            repeat_cell: number("repeat_cell")?.max(0.0),
            repeat_gap: number("repeat_gap")?.max(0.0),
        },
        scanlines: [
            number("scanline_period")?.max(0.0),
            number("scanline_strength")?.clamp(0.0, 1.0),
        ],
        stroke_color: apply_overlay(scene.color_value(node, "stroke_color")?, defaults.overlay),
        stroke_width: number("stroke_width")?,
        jitter: jitter(
            hasher.finish() as u32,
            clock,
            number("jitter_rate")?,
            number("jitter_amplitude")?,
        ),
    })
}

/// The field's outline gradient, dashes and trim and its effects, or `None`
/// when it uses none of them.
pub(crate) fn field_look(
    scene: &Scene,
    node: NodeHandle,
    overlay: Color,
) -> Result<Option<Box<FieldLook>>, RenderError> {
    let number = |name: &str| -> Result<f64, RenderError> { Ok(scene.number(node, name)?) };
    let color = |name: &str| -> Result<Color, RenderError> {
        Ok(apply_overlay(scene.color_value(node, name)?, overlay))
    };
    let look = FieldLook {
        stroke_gradient: Gradient::parse(scene.current(node, "stroke_gradient")?)
            .map_err(RenderError::Scene)?,
        dash: morf_scene::path_dash(scene.current(node, "stroke_dash")?)
            .map_err(RenderError::Scene)?
            .into_iter()
            .map(|length| length as f32)
            .collect(),
        dash_offset: number("stroke_dash_offset")? as f32,
        trim: [
            number("stroke_trim_start")?.clamp(0.0, 1.0) as f32,
            number("stroke_trim_end")?.clamp(0.0, 1.0) as f32,
        ],
        inner_shadow: InnerShadow {
            color: color("inner_shadow_color")?,
            blur: number("inner_shadow_blur")?.max(0.0),
            spread: number("inner_shadow_spread")?,
            offset: [
                number("inner_shadow_offset_x")?,
                number("inner_shadow_offset_y")?,
            ],
        },
        glow: Glow {
            color: color("glow_color")?,
            radius: number("glow_radius")?.max(0.0),
            falloff: number("glow_falloff")?.max(0.0) as f32,
        },
        rim: Rim {
            color: color("rim_color")?,
            angle: number("rim_angle")? as f32,
            width: number("rim_width")?.max(0.0),
        },
    };
    Ok((!look.is_plain()).then(|| Box::new(look)))
}
