//! What a field draws beyond its fill, its outline and its one shadow: an
//! outline gradient, dashes and trim, an inner shadow, a glow and a rim light.

use morf_scene::{Color, Gradient};

use super::{BorderAlignment, DrawCommand};
use crate::field::ShadowReach;

/// The outline's gradient, dashes and trim, and the effects the field's
/// distance gives. A field that uses none of them carries no look at all.
#[derive(Clone, Debug, PartialEq)]
pub struct FieldLook {
    /// Paints the outline in place of its flat colour.
    pub stroke_gradient: Option<Gradient>,
    /// Dash then gap lengths along the outline in logical pixels, an odd
    /// list repeated once; empty draws it whole.
    pub dash: Vec<f32>,
    /// How far along the outline the dashes start.
    pub dash_offset: f32,
    /// The part of the outline drawn, as fractions of its whole length.
    pub trim: [f32; 2],
    pub inner_shadow: InnerShadow,
    pub glow: Glow,
    pub rim: Rim,
}

/// A shadow inside the surface, darkest along the edges it is cast from.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct InnerShadow {
    /// Fully transparent casts none.
    pub color: Color,
    pub blur: f64,
    /// How far it reaches further in.
    pub spread: f64,
    pub offset: [f64; 2],
}

/// Light around the surface, fading over `radius` as `falloff` bends it.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Glow {
    /// Fully transparent shines none.
    pub color: Color,
    pub radius: f64,
    /// One fades in a straight line; more pulls the light in to the edge.
    pub falloff: f32,
}

/// A highlight inside the edge where it faces a light.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Rim {
    /// Fully transparent lights nothing.
    pub color: Color,
    /// Where the light comes from in degrees: zero from above, clockwise.
    pub angle: f32,
    /// How far in from the edge it reaches.
    pub width: f64,
}

const NONE: Color = Color::rgba8(0, 0, 0, 0);

impl Default for FieldLook {
    fn default() -> Self {
        Self {
            stroke_gradient: None,
            dash: Vec::new(),
            dash_offset: 0.0,
            trim: [0.0, 1.0],
            inner_shadow: InnerShadow {
                color: NONE,
                blur: 0.0,
                spread: 0.0,
                offset: [0.0; 2],
            },
            glow: Glow {
                color: NONE,
                radius: 0.0,
                falloff: 1.0,
            },
            rim: Rim {
                color: NONE,
                angle: 0.0,
                width: 0.0,
            },
        }
    }
}

impl FieldLook {
    /// Whether nothing here changes what the field draws.
    pub fn is_plain(&self) -> bool {
        self.stroke_gradient.is_none()
            && !self.traced()
            && self.inner_shadow.color.alpha <= 0.0
            && !self.glows()
            && self.rim.color.alpha <= 0.0
    }

    /// Whether the outline is measured along its length: dashed or trimmed.
    pub fn traced(&self) -> bool {
        self.dash.iter().any(|length| *length > 0.0) || self.trim != [0.0, 1.0]
    }

    /// Whether the field shines past its surface.
    pub fn glows(&self) -> bool {
        self.glow.color.alpha > 0.0 && self.glow.radius > 0.0
    }

    /// Whether anything is drawn inside the surface over its fill.
    pub fn lights_inside(&self) -> bool {
        self.inner_shadow.color.alpha > 0.0 || (self.rim.color.alpha > 0.0 && self.rim.width > 0.0)
    }

    /// How far from a point inside the surface the effects there look: the
    /// inner shadow's offset, blur and spread, and the step the rim's
    /// direction is measured over.
    pub fn inner_reach(&self) -> f64 {
        let shadow = &self.inner_shadow;
        let cast = if shadow.color.alpha > 0.0 {
            shadow.offset[0].abs().max(shadow.offset[1].abs())
                + shadow.blur.max(0.0)
                + shadow.spread.abs()
        } else {
            0.0
        };
        cast.max(if self.rim.color.alpha > 0.0 {
            self.rim.width + 1.0
        } else {
            0.0
        })
    }
}

impl DrawCommand {
    /// How far a field's outline and its edge carry past its surface: the
    /// widest of its own outline and its layers', doubled when it sits
    /// outside, and the softness, the grid cell and the glow. `None` for any
    /// other command.
    pub fn field_extent(&self) -> Option<(f64, f64)> {
        let Self::Field {
            stroke_width,
            stroke_alignment,
            softness,
            edge,
            layers,
            look,
            ..
        } = self
        else {
            return None;
        };
        let widest = layers
            .iter()
            .map(|layer| f64::from(layer.stroke_width))
            .fold(stroke_width.max(0.0), f64::max);
        let stroke = match stroke_alignment {
            BorderAlignment::Outside => widest * 2.0,
            _ => widest,
        };
        let glow = look
            .as_ref()
            .filter(|look| look.glows())
            .map_or(0.0, |look| look.glow.radius);
        Some((stroke, softness + f64::from(edge.grid()) + glow))
    }

    /// The shadow a field casts outside itself, if it casts one: an inner
    /// shadow falls inside the surface and needs no room.
    pub fn field_shadow(&self) -> Option<ShadowReach> {
        let Self::Field {
            shadow_color,
            shadow_blur,
            shadow_spread,
            shadow_offset_x,
            shadow_offset_y,
            shadow_inner,
            ..
        } = self
        else {
            return None;
        };
        (shadow_color.alpha > 0.0 && !shadow_inner).then_some(ShadowReach {
            offset_x: *shadow_offset_x,
            offset_y: *shadow_offset_y,
            blur: *shadow_blur,
            spread: *shadow_spread,
        })
    }
}
