//! An outline fitted to a polygon at the size it is drawn.
//!
//! Its curves are flattened and its straight runs simplified within a
//! tolerance in the pixels it is drawn in, its corners are cut the way a box's
//! are, and its loops are sorted into bodies, each followed by the holes that
//! lie in it. The polygon is measured by `Fitted::distance` on the CPU and by
//! `sd_fitted` in `field.wgsl`, which agree.

use crate::corners::corner_points;
use crate::flatten::{flatten, flatten_within};
use crate::step::Step;

mod cuts;
#[cfg(test)]
mod tests;

pub use cuts::{Cut, CutKind};

/// Distance reported where there is no outline, as the shader reports it.
const FAR: f32 = 1.0e9;

/// One closed loop of a fitted outline.
#[derive(Clone, Debug, PartialEq)]
pub struct FittedLoop {
    pub points: Vec<(f32, f32)>,
    /// How many holes follow a body; `None` for a hole.
    pub holes: Option<usize>,
    /// The corners of the loop's bounding box.
    pub low: (f32, f32),
    pub high: (f32, f32),
}

/// An outline as closed loops, every body followed by its holes.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Fitted {
    pub loops: Vec<FittedLoop>,
}

/// Where an outline is fitted: the part of its own space that is placed
/// (`frame`, `[left, bottom, right, top]`, or its bounds when `None`),
/// scaled without distortion to fit a box of half size `half` centred on the
/// origin, with y turned to grow downwards.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Placement {
    pub frame: Option<[f32; 4]>,
    pub half: (f32, f32),
}

/// Fits `steps`, an outline with y growing upwards, as `placement` places it,
/// no point of it further than `tolerance` from the curves, with every corner
/// cut by `cut`.
pub fn fit(steps: &[Step], placement: Placement, tolerance: f32, cut: Option<Cut>) -> Fitted {
    let Some(frame) = placement.frame.or_else(|| bounds(steps)) else {
        return Fitted::default();
    };
    let span = (
        (frame[2] - frame[0]).max(f32::EPSILON),
        (frame[3] - frame[1]).max(f32::EPSILON),
    );
    let scale = (placement.half.0 * 2.0 / span.0).min(placement.half.1 * 2.0 / span.1);
    let centre = ((frame[0] + frame[2]) * 0.5, (frame[1] + frame[3]) * 0.5);
    let place = |x: f32, y: f32| ((x - centre.0) * scale, -(y - centre.1) * scale);
    let placed: Vec<Step> = steps
        .iter()
        .map(|step| placed_step(*step, &place))
        .collect();
    let sharp: Vec<(f32, f32)> = corner_points(&placed).into_iter().flatten().collect();
    let tolerance = tolerance.max(1e-4);
    let mut loops = Vec::new();
    for points in polylines(&placed, tolerance * 0.5) {
        let corners: Vec<bool> = points
            .iter()
            .map(|point| sharp.iter().any(|corner| length(*point, *corner) < 1e-4))
            .collect();
        let (points, corners) = simplify(&points, &corners, tolerance * 0.5);
        let points = match cut {
            Some(cut) => cuts::cut_loop(&points, &corners, cut, tolerance),
            None => points,
        };
        if points.len() >= 3 {
            loops.push(points);
        }
    }
    sort_loops(loops, tolerance)
}

impl Fitted {
    /// The signed distance at `point`, negative inside: each body less the
    /// holes in it, and the bodies joined.
    pub fn distance(&self, point: (f32, f32)) -> f32 {
        let mut result = FAR;
        let mut index = 0;
        while index < self.loops.len() {
            let holes = self.loops[index].holes.unwrap_or(0);
            let mut hollow = FAR;
            let end = (index + 1 + holes).min(self.loops.len());
            for hole in &self.loops[index + 1..end] {
                hollow = hollow.min(loop_distance(&hole.points, point));
            }
            let body = loop_distance(&self.loops[index].points, point);
            result = result.min(body.max(-hollow));
            index = end;
        }
        result
    }
}

/// The signed distance to one loop, negative where it winds round the point.
fn loop_distance(points: &[(f32, f32)], point: (f32, f32)) -> f32 {
    let mut nearest = FAR * FAR;
    for index in 0..points.len() {
        let (a, b) = (points[index], points[(index + 1) % points.len()]);
        let edge = (b.0 - a.0, b.1 - a.1);
        let to_point = (point.0 - a.0, point.1 - a.1);
        let along = ((to_point.0 * edge.0 + to_point.1 * edge.1)
            / (edge.0 * edge.0 + edge.1 * edge.1).max(1e-9))
        .clamp(0.0, 1.0);
        let offset = (to_point.0 - edge.0 * along, to_point.1 - edge.1 * along);
        nearest = nearest.min(offset.0 * offset.0 + offset.1 * offset.1);
    }
    let distance = nearest.sqrt();
    if winding(points, point) != 0 {
        -distance
    } else {
        distance
    }
}

/// How many times a loop winds round `point`, counted along a ray to the right.
fn winding(points: &[(f32, f32)], point: (f32, f32)) -> i32 {
    let mut count = 0;
    for index in 0..points.len() {
        let (a, b) = (points[index], points[(index + 1) % points.len()]);
        if (a.1 <= point.1) != (b.1 <= point.1) {
            let t = (point.1 - a.1) / (b.1 - a.1);
            if a.0 + t * (b.0 - a.0) > point.0 {
                count += if b.1 > a.1 { 1 } else { -1 };
            }
        }
    }
    count
}

fn bounds(steps: &[Step]) -> Option<[f32; 4]> {
    let segments = flatten(steps);
    let first = segments.first()?;
    let mut frame = [first.x0, first.y0, first.x0, first.y0];
    for segment in &segments {
        for (x, y) in [(segment.x0, segment.y0), (segment.x1, segment.y1)] {
            frame = [
                frame[0].min(x),
                frame[1].min(y),
                frame[2].max(x),
                frame[3].max(y),
            ];
        }
    }
    Some(frame)
}

fn placed_step(step: Step, place: &impl Fn(f32, f32) -> (f32, f32)) -> Step {
    match step {
        Step::Move(x, y) => {
            let (x, y) = place(x, y);
            Step::Move(x, y)
        }
        Step::Line(x, y) => {
            let (x, y) = place(x, y);
            Step::Line(x, y)
        }
        Step::Quad(cx, cy, x, y) => {
            let ((cx, cy), (x, y)) = (place(cx, cy), place(x, y));
            Step::Quad(cx, cy, x, y)
        }
        Step::Cubic(ax, ay, bx, by, x, y) => {
            let ((ax, ay), (bx, by), (x, y)) = (place(ax, ay), place(bx, by), place(x, y));
            Step::Cubic(ax, ay, bx, by, x, y)
        }
        Step::Close => Step::Close,
    }
}

/// The closed loops of the flattened outline, without repeated points.
fn polylines(steps: &[Step], tolerance: f32) -> Vec<Vec<(f32, f32)>> {
    let mut loops = Vec::new();
    let mut current: Vec<(f32, f32)> = Vec::new();
    let mut last: Option<(f32, f32)> = None;
    for segment in flatten_within(steps, tolerance) {
        let start = (segment.x0, segment.y0);
        if last.is_some_and(|point| length(point, start) > 1e-5) {
            loops.push(std::mem::take(&mut current));
        }
        if current
            .last()
            .is_none_or(|point| length(*point, start) > 1e-5)
        {
            current.push(start);
        }
        last = Some((segment.x1, segment.y1));
    }
    loops.push(current);
    loops.retain(|points| points.len() >= 3);
    loops
}

/// Fewer points along the same loop, none dropped further than `tolerance`
/// from what replaces it, and every corner kept.
fn simplify(
    points: &[(f32, f32)],
    corners: &[bool],
    tolerance: f32,
) -> (Vec<(f32, f32)>, Vec<bool>) {
    let count = points.len();
    if count < 4 {
        return (points.to_vec(), corners.to_vec());
    }
    let mut keep = corners.to_vec();
    let mut anchors: Vec<usize> = (0..count).filter(|index| keep[*index]).collect();
    if anchors.is_empty() {
        let far = (1..count)
            .max_by(|a, b| length(points[0], points[*a]).total_cmp(&length(points[0], points[*b])))
            .unwrap_or(count / 2);
        anchors = vec![0, far];
    }
    for anchor in &anchors {
        keep[*anchor] = true;
    }
    for (index, from) in anchors.iter().enumerate() {
        let to = anchors[(index + 1) % anchors.len()];
        let span = match (to + count - from) % count {
            0 => count,
            span => span,
        };
        mark_chain(points, *from, span, tolerance, &mut keep);
    }
    (0..count)
        .filter(|index| keep[*index])
        .map(|index| (points[index], corners[index]))
        .unzip()
}

/// Keeps the points of the chain `span` long from `from` that a line between
/// its kept ends would pass further than `tolerance` from.
fn mark_chain(points: &[(f32, f32)], from: usize, span: usize, tolerance: f32, keep: &mut [bool]) {
    let count = points.len();
    let at = |offset: usize| points[(from + offset) % count];
    let mut pending = vec![(0, span)];
    while let Some((low, high)) = pending.pop() {
        if high <= low + 1 {
            continue;
        }
        let (a, b) = (at(low), at(high));
        let mut furthest = (0.0_f32, low);
        for offset in low + 1..high {
            let away = off_segment(at(offset), a, b);
            if away > furthest.0 {
                furthest = (away, offset);
            }
        }
        if furthest.0 > tolerance {
            keep[(from + furthest.1) % count] = true;
            pending.push((low, furthest.1));
            pending.push((furthest.1, high));
        }
    }
}

/// Bodies, each followed by the holes whose smallest enclosing body it is. A
/// loop is a hole where the other loops wind round it and it unwinds them,
/// as the nonzero rule fills; a hole in no body is dropped.
fn sort_loops(loops: Vec<Vec<(f32, f32)>>, tolerance: f32) -> Fitted {
    let floor = tolerance * tolerance;
    let areas: Vec<f32> = loops.iter().map(|points| signed_area(points)).collect();
    let solid: Vec<usize> = (0..loops.len())
        .filter(|index| areas[*index].abs() > floor)
        .collect();
    let probes: Vec<(f32, f32)> = loops.iter().map(|points| probe(points)).collect();
    let is_hole = |index: usize| {
        let around: i32 = solid
            .iter()
            .filter(|other| **other != index)
            .map(|other| winding(&loops[*other], probes[index]))
            .sum();
        around != 0 && around + areas[index].signum() as i32 == 0
    };
    let (holes, bodies): (Vec<usize>, Vec<usize>) =
        solid.iter().partition(|index| is_hole(**index));
    let mut holes_of: Vec<Vec<usize>> = vec![Vec::new(); loops.len()];
    for hole in holes {
        let probe = probes[hole];
        let owner = bodies
            .iter()
            .copied()
            .filter(|body| winding(&loops[*body], probe) != 0)
            .min_by(|a, b| areas[*a].abs().total_cmp(&areas[*b].abs()));
        if let Some(owner) = owner {
            holes_of[owner].push(hole);
        }
    }
    let mut slots: Vec<Option<Vec<(f32, f32)>>> = loops.into_iter().map(Some).collect();
    let mut fitted = Fitted::default();
    for body in bodies {
        let holes = std::mem::take(&mut holes_of[body]);
        if let Some(points) = slots[body].take() {
            fitted.loops.push(boxed(points, Some(holes.len())));
        }
        for hole in holes {
            if let Some(points) = slots[hole].take() {
                fitted.loops.push(boxed(points, None));
            }
        }
    }
    fitted
}

/// The middle of a loop's longest edge, a point on the loop and on no other
/// unless they touch.
fn probe(points: &[(f32, f32)]) -> (f32, f32) {
    let longest = (0..points.len())
        .max_by(|a, b| {
            let span = |index: usize| length(points[index], points[(index + 1) % points.len()]);
            span(*a).total_cmp(&span(*b))
        })
        .unwrap_or(0);
    let (a, b) = (points[longest], points[(longest + 1) % points.len()]);
    ((a.0 + b.0) * 0.5, (a.1 + b.1) * 0.5)
}

fn boxed(points: Vec<(f32, f32)>, holes: Option<usize>) -> FittedLoop {
    let (mut low, mut high) = ((f32::MAX, f32::MAX), (f32::MIN, f32::MIN));
    for point in &points {
        low = (low.0.min(point.0), low.1.min(point.1));
        high = (high.0.max(point.0), high.1.max(point.1));
    }
    FittedLoop {
        points,
        holes,
        low,
        high,
    }
}

fn signed_area(points: &[(f32, f32)]) -> f32 {
    let mut total = 0.0;
    for index in 0..points.len() {
        let (a, b) = (points[index], points[(index + 1) % points.len()]);
        total += a.0 * b.1 - b.0 * a.1;
    }
    total * 0.5
}

fn length(a: (f32, f32), b: (f32, f32)) -> f32 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

/// How far `point` lies from the segment `a`..`b`.
fn off_segment(point: (f32, f32), a: (f32, f32), b: (f32, f32)) -> f32 {
    let span = (b.0 - a.0, b.1 - a.1);
    let squared = span.0 * span.0 + span.1 * span.1;
    let t = if squared > 0.0 {
        (((point.0 - a.0) * span.0 + (point.1 - a.1) * span.1) / squared).clamp(0.0, 1.0)
    } else {
        0.0
    };
    length(point, (a.0 + span.0 * t, a.1 + span.1 * t))
}
