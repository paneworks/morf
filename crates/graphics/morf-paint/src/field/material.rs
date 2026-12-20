//! A field's material: everything about its surface that is not its shape.

use crate::gradient::GradientMaterial;

/// How an outline sits against the shape's edge.
///
/// One outline serves both the inset border a rectangle has always drawn and
/// the centred stroke a field has always drawn — they were the same band of
/// pixels described by two shaders.
#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub enum BorderAlignment {
    /// Entirely inside the shape, which is what a rectangle border means.
    #[default]
    Inside,
    /// Straddling the crossing, so widening it does not move the edge.
    Centred,
    /// Entirely outside the shape.
    Outside,
}

impl BorderAlignment {
    pub(crate) fn code(self) -> f32 {
        self as u32 as f32
    }
}

/// Everything about a field's surface that is not its shape.
///
/// One per instance, read by instance index. It is a storage buffer rather
/// than more vertex attributes because the quad pipeline this pass absorbed
/// already used sixteen of them, and sixteen is the limit.
#[repr(C)]
#[derive(bytemuck::Pod, bytemuck::Zeroable, Clone, Copy, Debug, Default, PartialEq)]
pub struct SdfFieldMaterial {
    /// `[alignment, antialiased, union-only, edge grid]`. The width itself rides
    /// in the instance's `style.x`, where the host already needs it to size the
    /// quad the field is drawn into; the grid is the cell size positions snap
    /// to, in physical pixels, and zero when they do not.
    pub border: [f32; 4],
    pub border_color: [f32; 4],
    /// `[offset x, offset y, inner, fade combination count]`.
    pub shadow: [f32; 4],
    pub shadow_color: [f32; 4],
    /// `[absent layers, shadow blur, shadow spread, fading layers]`: the
    /// two layer masks of [`opacity_masks`], bit `i` for the field's layer
    /// `i`, carried as floats (exact, sixteen bits).
    pub effects: [f32; 4],
    /// `[kind, centre x, centre y, radius]`; kind is 0 none, 1 linear, 2
    /// radial, 3 conic, and the centre and radius are fractions of the shape.
    pub gradient: [f32; 4],
    /// `[angle in radians, stop count, space, unused]`.
    pub gradient_extra: [f32; 4],
    /// Stop positions, four to a vector.
    pub gradient_positions: [[f32; 4]; 4],
    /// Linear-light stop colours, straight alpha.
    pub gradient_colors: [[f32; 4]; morf_scene::MAX_GRADIENT_STOPS],
    /// The outline's gradient, laid out as the fill's.
    pub stroke_gradient: GradientMaterial,
    pub color_overlay: [f32; 4],
    /// The rectangle a gradient is measured across, in the field's own space.
    pub shape: [f32; 4],
    /// Per fade subset: weight then omitted-layer mask.
    pub fade_combinations: [[f32; 4]; 8],
    /// `[dash offset, dash count, trim start, trim end]`, the trim as
    /// fractions of the traced length.
    pub stroke_style: [f32; 4],
    /// Dash then gap lengths, four to a vector.
    pub dashes: [[f32; 4]; 2],
    /// `[first traced point, traced point count, traced length, layers' own
    /// outlines]`: where in the outline buffer the outline dashes and trim
    /// measure along begins, two entries a point, and whether any layer has
    /// an outline of its own.
    pub trace: [f32; 4],
    /// `[offset x, offset y, blur, spread]`.
    pub inner_shadow: [f32; 4],
    pub inner_shadow_color: [f32; 4],
    /// `[radius, falloff, unused, unused]`.
    pub glow: [f32; 4],
    pub glow_color: [f32; 4],
    /// `[towards the light x, towards the light y, width, sample step]`.
    pub rim: [f32; 4],
    pub rim_color: [f32; 4],
}

impl SdfFieldMaterial {
    /// The material a plain composed field wants: an antialiased outline, no
    /// gradient, no shadow.
    pub fn plain(alignment: BorderAlignment, shape: [f32; 4]) -> Self {
        Self {
            border: [alignment.code(), 1.0, 0.0, 0.0],
            shape,
            ..Self::default()
        }
    }
}
