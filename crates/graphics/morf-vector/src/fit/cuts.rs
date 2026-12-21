//! Corners of a fitted loop cut the way a box's corners are, at any angle:
//! the cut meets each edge one radius from the corner, or less where the
//! next corner is nearer than two radii.

use std::f32::consts::PI;

/// How a corner is cut.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum CutKind {
    /// An arc tangent to both edges.
    Round,
    /// A straight cut between the two edges.
    Chamfer,
    /// An arc about the corner, scooped out of it.
    Notch,
    /// A staircase of this many steps whose outer corners sit on the chamfer.
    Steps(u32),
    /// The corner left sharp.
    Square,
}

/// A cut and its radius, in the units the outline is fitted in, and how far
/// it is from the round cut to its own kind: 0 is round, 1 its kind.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Cut {
    pub kind: CutKind,
    pub radius: f32,
    pub mix: f32,
}

impl Cut {
    /// A cut wholly of its kind.
    pub fn new(kind: CutKind, radius: f32) -> Self {
        Self {
            kind,
            radius,
            mix: 1.0,
        }
    }
}

/// The loop with every point marked in `corners` cut.
pub(crate) fn cut_loop(
    points: &[(f32, f32)],
    corners: &[bool],
    cut: Cut,
    tolerance: f32,
) -> Vec<(f32, f32)> {
    let count = points.len();
    let marked: Vec<usize> = (0..count).filter(|index| corners[*index]).collect();
    if cut.radius <= 0.0 || marked.is_empty() || count < 3 {
        return points.to_vec();
    }
    let mut along = Vec::with_capacity(count);
    let mut total = 0.0;
    for index in 0..count {
        along.push(total);
        total += length(points[index], points[(index + 1) % count]);
    }
    if total <= f32::EPSILON {
        return points.to_vec();
    }
    let gap = |from: usize, to: usize| match along[to] - along[from] {
        apart if apart <= 0.0 => apart + total,
        apart => apart,
    };
    let mut cut_points = Vec::new();
    for (index, corner) in marked.iter().copied().enumerate() {
        let before = marked[(index + marked.len() - 1) % marked.len()];
        let after = marked[(index + 1) % marked.len()];
        let to_next = gap(corner, after);
        let back = cut.radius.min(gap(before, corner) * 0.5);
        let ahead = cut.radius.min(to_next * 0.5);
        let from = point_at(points, &along, total, along[corner] - back);
        let to = point_at(points, &along, total, along[corner] + ahead);
        corner_cut(&mut cut_points, (from, points[corner], to), cut, tolerance);
        let mut step = 1;
        while (corner + step) % count != after && step < count {
            let index = (corner + step) % count;
            let away = gap(corner, index);
            if away > ahead + 1e-5 && away < to_next - ahead - 1e-5 {
                cut_points.push(points[index]);
            }
            step += 1;
        }
    }
    cut_points
}

/// The point `distance` along the loop from its first point.
fn point_at(points: &[(f32, f32)], along: &[f32], total: f32, distance: f32) -> (f32, f32) {
    let distance = distance.rem_euclid(total);
    let index = along
        .partition_point(|start| *start <= distance)
        .saturating_sub(1);
    let (a, b) = (points[index], points[(index + 1) % points.len()]);
    let span = length(a, b).max(f32::EPSILON);
    let t = ((distance - along[index]) / span).clamp(0.0, 1.0);
    (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
}

/// One corner about to be cut: where the cut leaves the edge arriving and
/// meets the one leaving, both a reach from the corner.
struct Corner {
    corner: (f32, f32),
    start: (f32, f32),
    arriving: (f32, f32),
    leaving: (f32, f32),
    reach: f32,
}

/// Appends the cut of `corner` reached from `from` and left towards `to`.
fn corner_cut(
    into: &mut Vec<(f32, f32)>,
    (from, corner, to): ((f32, f32), (f32, f32), (f32, f32)),
    cut: Cut,
    tolerance: f32,
) {
    let (arriving, before) = unit((corner.0 - from.0, corner.1 - from.1));
    let (leaving, after) = unit((to.0 - corner.0, to.1 - corner.1));
    let reach = before.min(after);
    if reach <= 1e-6 {
        into.push(corner);
        return;
    }
    let start = (corner.0 - arriving.0 * reach, corner.1 - arriving.1 * reach);
    let end = (corner.0 + leaving.0 * reach, corner.1 + leaving.1 * reach);
    if length(from, start) > 1e-5 {
        into.push(from);
    }
    let at = Corner {
        corner,
        start,
        arriving,
        leaving,
        reach,
    };
    let mix = cut.mix.clamp(0.0, 1.0);
    if mix >= 1.0 || cut.kind == CutKind::Round {
        at.cut(into, cut.kind, tolerance);
    } else if mix <= 0.0 {
        at.cut(into, CutKind::Round, tolerance);
    } else {
        let (mut round, mut kind) = (Vec::new(), Vec::new());
        at.cut(&mut round, CutKind::Round, tolerance);
        at.cut(&mut kind, cut.kind, tolerance);
        blend(into, &round, &kind, mix);
    }
    if length(to, end) > 1e-5 {
        into.push(to);
    }
}

impl Corner {
    /// Appends the corner cut as `kind` cuts it, from its start to its end.
    fn cut(&self, into: &mut Vec<(f32, f32)>, kind: CutKind, tolerance: f32) {
        let (corner, start, reach) = (self.corner, self.start, self.reach);
        let (arriving, leaving) = (self.arriving, self.leaving);
        let end = (corner.0 + leaving.0 * reach, corner.1 + leaving.1 * reach);
        let cross = arriving.0 * leaving.1 - arriving.1 * leaving.0;
        let turn = cross.atan2(arriving.0 * leaving.0 + arriving.1 * leaving.1);
        match kind {
            CutKind::Chamfer => into.extend([start, end]),
            CutKind::Square => into.extend([start, corner, end]),
            CutKind::Round if turn.abs() < 1e-3 => into.push(corner),
            CutKind::Round => {
                let radius = reach * ((PI - turn.abs()) * 0.5).tan();
                let normal = if cross > 0.0 {
                    (-arriving.1, arriving.0)
                } else {
                    (arriving.1, -arriving.0)
                };
                let centre = (start.0 + normal.0 * radius, start.1 + normal.1 * radius);
                arc(into, centre, start, turn, radius, tolerance);
            }
            CutKind::Notch => {
                let first = (-arriving.1).atan2(-arriving.0);
                let last = leaving.1.atan2(leaving.0);
                let sweep = (last - first + PI).rem_euclid(2.0 * PI) - PI;
                arc(into, corner, start, sweep, reach, tolerance);
            }
            CutKind::Steps(count) => {
                let count = count.max(1);
                let step = reach / count as f32;
                let mut at = start;
                into.push(at);
                for _ in 0..count {
                    at = (at.0 + leaving.0 * step, at.1 + leaving.1 * step);
                    into.push(at);
                    at = (at.0 + arriving.0 * step, at.1 + arriving.1 * step);
                    into.push(at);
                }
            }
        }
    }
}

/// Appends the path `mix` of the way from `round` to `kind`: both walked
/// at the same fractions of their lengths, every point of either kept.
fn blend(into: &mut Vec<(f32, f32)>, round: &[(f32, f32)], kind: &[(f32, f32)], mix: f32) {
    if round.len() < 2 || kind.len() < 2 {
        into.extend_from_slice(kind);
        return;
    }
    let (round_at, kind_at) = (fractions(round), fractions(kind));
    let mut stops: Vec<f32> = round_at.iter().chain(&kind_at).copied().collect();
    stops.sort_by(f32::total_cmp);
    stops.dedup_by(|next, kept| (*next - *kept).abs() < 1e-5);
    for stop in stops {
        let (a, b) = (walk(round, &round_at, stop), walk(kind, &kind_at, stop));
        into.push((a.0 + (b.0 - a.0) * mix, a.1 + (b.1 - a.1) * mix));
    }
}

/// How far along an open path each of its points is, from 0 to 1.
fn fractions(points: &[(f32, f32)]) -> Vec<f32> {
    let mut along = vec![0.0];
    for pair in points.windows(2) {
        along.push(along.last().copied().unwrap_or(0.0) + length(pair[0], pair[1]));
    }
    let total = along.last().copied().unwrap_or(0.0).max(f32::EPSILON);
    along.iter().map(|distance| distance / total).collect()
}

/// The point `fraction` of the way along an open path.
fn walk(points: &[(f32, f32)], along: &[f32], fraction: f32) -> (f32, f32) {
    let index = along
        .partition_point(|start| *start <= fraction)
        .clamp(1, points.len() - 1);
    let (a, b) = (points[index - 1], points[index]);
    let span = (along[index] - along[index - 1]).max(f32::EPSILON);
    let t = ((fraction - along[index - 1]) / span).clamp(0.0, 1.0);
    (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
}

/// `start` turned `sweep` radians about `centre`, in pieces no further than
/// `tolerance` from the arc, both ends included.
fn arc(
    into: &mut Vec<(f32, f32)>,
    centre: (f32, f32),
    start: (f32, f32),
    sweep: f32,
    radius: f32,
    tolerance: f32,
) {
    let piece = 2.0 * (1.0 - tolerance / radius.max(1e-6)).clamp(-1.0, 1.0).acos();
    let pieces = (sweep.abs() / piece.max(1e-3)).ceil().clamp(1.0, 64.0) as usize;
    let offset = (start.0 - centre.0, start.1 - centre.1);
    for index in 0..=pieces {
        let (sin, cos) = (sweep * index as f32 / pieces as f32).sin_cos();
        into.push((
            centre.0 + offset.0 * cos - offset.1 * sin,
            centre.1 + offset.0 * sin + offset.1 * cos,
        ));
    }
}

fn unit(vector: (f32, f32)) -> ((f32, f32), f32) {
    let size = vector.0.hypot(vector.1);
    if size <= f32::EPSILON {
        ((0.0, 0.0), 0.0)
    } else {
        ((vector.0 / size, vector.1 / size), size)
    }
}

fn length(a: (f32, f32), b: (f32, f32)) -> f32 {
    (a.0 - b.0).hypot(a.1 - b.1)
}
