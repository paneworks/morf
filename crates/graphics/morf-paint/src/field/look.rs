//! A field's look packed into its material.

use super::SdfFieldMaterial;
use morf_scene::MAX_FIELD_DASHES;

use crate::commands::FieldLook;
use crate::effects::color_array;
use crate::gradient::gradient_material;

/// Writes the outline's gradient, dashes and trim and the inner shadow, glow
/// and rim light into `material`, lengths in physical pixels. `grid` is the
/// edge's cell there, zero for none, and `trace` where the traced outline
/// the dashes and trim measure along is, if it could be traced.
pub(crate) fn pack_look(
    material: &mut SdfFieldMaterial,
    look: &FieldLook,
    scale: f64,
    grid: f32,
    trace: Option<[f32; 3]>,
) {
    let physical = |length: f64| (length * scale) as f32;
    material.stroke_gradient = gradient_material(look.stroke_gradient.as_ref());
    material.stroke_style = [0.0, 0.0, 0.0, 1.0];
    if let Some([first, points, length]) = trace {
        let mut dashes: Vec<f32> = look.dash.iter().map(|length| length.max(0.0)).collect();
        if dashes.len() % 2 == 1 {
            dashes.extend_from_within(..);
        }
        dashes.truncate(MAX_FIELD_DASHES);
        for (index, dash) in dashes.iter().enumerate() {
            material.dashes[index / 4][index % 4] = physical(f64::from(*dash));
        }
        material.stroke_style = [
            physical(f64::from(look.dash_offset)),
            dashes.len() as f32,
            look.trim[0].clamp(0.0, 1.0),
            look.trim[1].clamp(0.0, 1.0),
        ];
        material.trace[0] = first;
        material.trace[1] = points;
        material.trace[2] = length;
    }
    let shadow = &look.inner_shadow;
    material.inner_shadow = [
        physical(shadow.offset[0]),
        physical(shadow.offset[1]),
        physical(shadow.blur.max(0.0)),
        physical(shadow.spread),
    ];
    material.inner_shadow_color = color_array(shadow.color);
    material.glow = [
        physical(look.glow.radius.max(0.0)),
        look.glow.falloff.max(0.0),
        0.0,
        0.0,
    ];
    material.glow_color = color_array(look.glow.color);
    let (sin, cos) = look.rim.angle.to_radians().sin_cos();
    material.rim = [
        sin,
        -cos,
        physical(look.rim.width.max(0.0)),
        if grid > 0.0 { grid } else { 1.0 },
    ];
    material.rim_color = color_array(look.rim.color);
}
