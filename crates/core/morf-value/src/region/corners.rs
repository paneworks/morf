//! How the corners of a box are cut: round, chamfer, notch, square or steps.

use std::f32::consts::FRAC_1_SQRT_2;

use super::shapes::length;

/// How one corner of a box is cut.
///
/// The discriminant is what `field.wgsl`'s `sd_box_cut` reads, three bits a
/// corner, so variants append.
#[derive(Clone, Copy, Debug, Default, Eq, Hash, PartialEq)]
pub enum Corner {
    /// A quarter circle of the corner's radius.
    #[default]
    Round,
    /// A straight 45 degree cut across the radius.
    Chamfer,
    /// A quarter circle of the radius scooped out of the corner.
    Notch,
    /// No cut at all, whatever the radius.
    Square,
    /// A staircase of [`Corners::steps`] steps within the radius.
    Steps,
}

impl Corner {
    /// Parses the name a configuration uses.
    pub fn parse(name: &str) -> Option<Self> {
        Some(match name {
            "round" => Self::Round,
            "chamfer" => Self::Chamfer,
            "notch" => Self::Notch,
            "square" => Self::Square,
            "steps" => Self::Steps,
            _ => return None,
        })
    }

    /// The name a configuration reads back.
    pub fn name(self) -> &'static str {
        match self {
            Self::Round => "round",
            Self::Chamfer => "chamfer",
            Self::Notch => "notch",
            Self::Square => "square",
            Self::Steps => "steps",
        }
    }

    /// The discriminant the shader switches on.
    pub fn code(self) -> u32 {
        self as u32
    }
}

/// The corners of a box: a kind for each, top-left clockwise, how many steps
/// a stepped one has, and how far every corner has turned from round into its
/// kind.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Corners {
    pub kinds: [Corner; 4],
    /// Steps in a `Steps` corner. Fractional counts are blended as fields.
    pub steps: f32,
    /// From 0, every corner round, to 1, every corner its own kind.
    pub mix: f32,
}

impl Default for Corners {
    fn default() -> Self {
        Self::all(Corner::Round)
    }
}

impl Corners {
    /// Every corner of one kind.
    pub fn all(kind: Corner) -> Self {
        Self {
            kinds: [kind; 4],
            steps: 3.0,
            mix: 1.0,
        }
    }

    /// Whether this is the plain rounded box.
    pub fn is_round(&self) -> bool {
        self.mix <= 0.0 || self.kinds == [Corner::Round; 4]
    }

    /// The four kinds, three bits each with top-left lowest, and zero for the
    /// plain rounded box.
    pub fn packed(&self) -> u32 {
        if self.is_round() {
            return 0;
        }
        self.kinds
            .iter()
            .enumerate()
            .fold(0, |packed, (index, kind)| {
                packed | kind.code() << (index * 3)
            })
    }
}

/// Which corner a point relative to the centre is nearest: top-left clockwise.
fn quadrant(point: [f32; 2]) -> usize {
    if point[0] >= 0.0 {
        if point[1] >= 0.0 { 2 } else { 1 }
    } else if point[1] >= 0.0 {
        3
    } else {
        0
    }
}

/// A box with a radius per corner.
///
/// The radius is clamped to the box's own half-extent, so asking for a corner
/// larger than the box can hold gives the largest one it can — a capsule, then
/// a circle — rather than a shape that inverts.
pub fn sd_box(point: [f32; 2], half: [f32; 2], radii: [f32; 4]) -> f32 {
    let r = radii[quadrant(point)];
    let r = r.max(0.0).min(half[0].min(half[1]));
    let q = [point[0].abs() - half[0] + r, point[1].abs() - half[1] + r];
    length([q[0].max(0.0), q[1].max(0.0)]) + q[0].max(q[1]).min(0.0) - r
}

/// A box with a radius and a kind per corner: the CPU twin of `field.wgsl`'s
/// `sd_box_cut`.
///
/// Every cut is the square box intersected with what the corner keeps, so
/// the sign is exact and the magnitude never overstates the distance.
pub fn sd_box_cut(point: [f32; 2], half: [f32; 2], radii: [f32; 4], corners: &Corners) -> f32 {
    let round = sd_box(point, half, radii);
    if corners.is_round() {
        return round;
    }
    let index = quadrant(point);
    let kind = corners.kinds[index];
    if kind == Corner::Round {
        return round;
    }
    let r = radii[index].max(0.0).min(half[0].min(half[1]));
    let w = [point[0].abs() - half[0], point[1].abs() - half[1]];
    let square = length([w[0].max(0.0), w[1].max(0.0)]) + w[0].max(w[1]).min(0.0);
    let cut = match kind {
        Corner::Chamfer => square.max((w[0] + w[1] + r) * FRAC_1_SQRT_2),
        Corner::Notch => square.max(r - length(w)),
        Corner::Steps => square.max(staircase(w, r, corners.steps)),
        Corner::Round | Corner::Square => square,
    };
    let t = corners.mix.min(1.0);
    round * (1.0 - t) + cut * t
}

/// What a stepped corner keeps, blending the two whole counts either side of a
/// fractional one.
fn staircase(w: [f32; 2], r: f32, steps: f32) -> f32 {
    let n = steps.max(1.0);
    let lower = n.floor();
    let fraction = n - lower;
    let whole = staircase_n(w, r, lower);
    if fraction <= 0.0001 {
        return whole;
    }
    let next = staircase_n(w, r, lower + 1.0);
    whole * (1.0 - fraction) + next * fraction
}

/// The distance to a staircase of `n` steps whose outer corners sit on the
/// chamfer line across the corner, folded into one step along the diagonal.
fn staircase_n(w: [f32; 2], r: f32, n: f32) -> f32 {
    let s = r / n;
    if s <= 0.0001 {
        return -1e20;
    }
    let a = w[0] + r;
    let b = -w[1];
    let across = (b - a) * FRAC_1_SQRT_2;
    let along = (a + b) * FRAC_1_SQRT_2;
    let period = s * std::f32::consts::SQRT_2;
    let folded = along - period * (along / period).floor() - period * 0.5;
    (s * FRAC_1_SQRT_2 - across - folded.abs()) * FRAC_1_SQRT_2
}
