//! How two distances join: the hard booleans, and the profiles a smooth
//! seam can take.

use super::shapes::{Operation, length};

/// Combines a layer's distance into the composition so far.
///
/// `blend` is the seam radius in pixels, and is ignored by the hard operations.
pub fn combine(operation: Operation, accumulated: f32, layer: f32, blend: f32) -> f32 {
    let k = blend.max(0.0001);
    match operation {
        Operation::Union => accumulated.min(layer),
        Operation::Subtract => accumulated.max(-layer),
        Operation::Intersect => accumulated.max(layer),
        Operation::SmoothUnion => smooth_union(accumulated, layer, k),
        Operation::SmoothSubtract => -smooth_union(-accumulated, layer, k),
        Operation::SmoothIntersect => -smooth_union(-accumulated, -layer, k),
        // In one or the other but not both: outside their union, or inside
        // their intersection, whichever boundary is nearer.
        Operation::Xor => accumulated.min(layer).max(-accumulated.max(layer)),
    }
}

/// The shape of a smooth seam.
///
/// Every profile leaves the two shapes exactly as they were outside a band the
/// width of the blend radius around where they meet; they differ in what they
/// put inside it. The discriminant is the shader's, so variants append.
#[derive(Clone, Copy, Debug, Default, Eq, Hash, PartialEq)]
pub enum BlendProfile {
    /// The polynomial smooth minimum: a soft joint that also swells where two
    /// shapes merely pass close to one another. What a field has always done.
    #[default]
    Quadratic,
    /// A circular fillet: where two edges meet, the joint is an arc of the
    /// blend radius tangent to both — a true quarter circle where they meet at
    /// a right angle, the inverted corner of a panel growing out of a frame.
    Circular,
    /// A straight 45 degree joint that meets each edge the blend radius from
    /// the corner.
    Chamfer,
    /// A staircase of `steps` steps across the blend radius.
    Stairs,
    /// The hard joint, with a channel the blend radius wide and deep cut into
    /// it where the two edges meet.
    Groove,
}

impl BlendProfile {
    /// Parses the name a configuration uses.
    pub fn parse(name: &str) -> Option<Self> {
        match name {
            "quadratic" => Some(Self::Quadratic),
            "circular" => Some(Self::Circular),
            "chamfer" => Some(Self::Chamfer),
            "stairs" => Some(Self::Stairs),
            "groove" => Some(Self::Groove),
            _ => None,
        }
    }

    /// The name a configuration reads back.
    pub fn name(self) -> &'static str {
        match self {
            Self::Quadratic => "quadratic",
            Self::Circular => "circular",
            Self::Chamfer => "chamfer",
            Self::Stairs => "stairs",
            Self::Groove => "groove",
        }
    }

    /// The discriminant the shader switches on.
    pub fn code(self) -> u32 {
        self as u32
    }
}

/// [`combine`] with a choice of seam: the CPU twin of the shader's profiled
/// operators, and what the numbers in its tests are checked against.
///
/// `steps` is the stair count of a `Stairs` seam; fractional counts are
/// blended as fields.
pub fn combine_profiled(
    operation: Operation,
    profile: BlendProfile,
    accumulated: f32,
    layer: f32,
    blend: f32,
    steps: f32,
) -> f32 {
    if profile == BlendProfile::Quadratic {
        return combine(operation, accumulated, layer, blend);
    }
    let r = blend.max(0.0001);
    let (union, other) = match operation {
        Operation::SmoothUnion => (true, layer),
        Operation::SmoothSubtract => (false, -layer),
        Operation::SmoothIntersect => (false, layer),
        other => return combine(other, accumulated, layer, blend),
    };
    match profile {
        BlendProfile::Circular if union => round_union(accumulated, layer, r),
        BlendProfile::Circular => round_intersect(accumulated, other, r),
        BlendProfile::Groove => groove(accumulated, other, r, union),
        // An intersection is the union of the two outsides, turned inside out.
        _ => {
            let flip = if union { 1.0 } else { -1.0 };
            let (a, b) = (accumulated * flip, other * flip);
            let joined = if profile == BlendProfile::Chamfer {
                chamfer_union(a, b, r)
            } else {
                stairs_union(a, b, r, steps)
            };
            joined * flip
        }
    }
}

/// A union whose inside corner is an arc of radius `r`.
///
/// Outside the band where both shapes are nearer than `r` it is the plain
/// minimum. Inside it the surface is the circle of radius `r` whose centre is
/// `r` away from both — the fillet — which is why the joint of two
/// perpendicular edges comes out as an exact quarter circle.
fn round_union(a: f32, b: f32, r: f32) -> f32 {
    r.max(a.min(b)) - length([(r - a).max(0.0), (r - b).max(0.0)])
}

/// The intersection twin of [`round_union`], and with the second shape
/// negated, a subtraction whose cut edge is rounded the same way.
fn round_intersect(a: f32, b: f32, r: f32) -> f32 {
    (-r).min(a.max(b)) + length([(r + a).max(0.0), (r + b).max(0.0)])
}

/// A union whose inside corner is filled by a straight line meeting each edge
/// `r` from where they cross.
fn chamfer_union(a: f32, b: f32, r: f32) -> f32 {
    a.min(b).min((a + b - r) * std::f32::consts::FRAC_1_SQRT_2)
}

/// A union whose inside corner is filled by a staircase reaching `r` up each
/// edge, blending the two whole counts either side of a fractional one.
fn stairs_union(a: f32, b: f32, r: f32, steps: f32) -> f32 {
    let n = steps.max(1.0);
    let lower = n.floor();
    let fraction = n - lower;
    let whole = stairs_union_n(a, b, r, lower);
    if fraction <= 0.0001 {
        return whole;
    }
    let next = stairs_union_n(a, b, r, lower + 1.0);
    whole * (1.0 - fraction) + next * fraction
}

fn stairs_union_n(a: f32, b: f32, r: f32, n: f32) -> f32 {
    let s = r / n;
    let t = b - a - r;
    let period = 2.0 * s;
    let folded = t - period * (t / period).floor();
    a.min(b).min(0.5 * (a + b - r - s + (folded - s).abs()))
}

/// The hard union (or intersection) with a channel `r` wide and `r` deep cut
/// along the line where the two edges meet.
fn groove(a: f32, b: f32, r: f32, union: bool) -> f32 {
    let hard = if union { a.min(b) } else { a.max(b) };
    hard.max((hard + r).min(r * 0.5 - (a - b).abs() * std::f32::consts::FRAC_1_SQRT_2))
}

fn smooth_union(a: f32, b: f32, k: f32) -> f32 {
    let h = (0.5 + 0.5 * (b - a) / k).clamp(0.0, 1.0);
    b * (1.0 - h) + a * h - k * h * (1.0 - h)
}
