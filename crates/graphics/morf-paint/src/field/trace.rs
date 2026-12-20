//! The outline a dashed or trimmed field is measured along: the surface's
//! zero crossing, traced on the CPU through the same composition the shader
//! draws, as closed loops of points with how far along each one is.

use std::cell::RefCell;
use std::collections::BTreeMap;

use morf_layout::Geometry;

use super::{composable, composed_distance};
use crate::commands::SdfLayer;

/// Most cells a side the outline is traced over.
const MAX_CELLS: f64 = 160.0;
/// The traced cell in physical pixels, where the cap allows.
const CELL: f64 = 2.0;
/// Most points the traced outline keeps, every loop together.
const MAX_POINTS: usize = 1024;
/// How many traced outlines are kept for layers that come back unchanged.
const KEPT: usize = 8;

/// One traced outline and what it was traced from.
struct Traced {
    layers: Vec<SdfLayer>,
    place: [f64; 7],
    records: Vec<[f32; 2]>,
    total: f32,
}

thread_local! {
    /// The outlines traced last, so dashes or trim moving over layers that
    /// stand still are traced once.
    static TRACED: RefCell<Vec<Traced>> = const { RefCell::new(Vec::new()) };
}

/// Traces the field's outline across `reach`, in logical pixels, and
/// appends it to `outlines` in the field's own physical space: for each
/// point where it is, then how far along the whole outline and along its own
/// loop, the loop distance negative on the point closing a loop. Gives back
/// `[first point, point count, total length]`, or `None` when the layers
/// cannot be composed on the CPU or have no edge.
pub(crate) fn trace_outline(
    layers: &[SdfLayer],
    bounds: Geometry,
    reach: Geometry,
    scale: f64,
    outlines: &mut Vec<[f32; 2]>,
) -> Option<[f32; 3]> {
    if !composable(layers) || reach.width <= 0.0 || reach.height <= 0.0 {
        return None;
    }
    let place = [
        bounds.x,
        bounds.y,
        reach.x,
        reach.y,
        reach.width,
        reach.height,
        scale,
    ];
    let (records, total) = TRACED.with_borrow_mut(|kept| {
        if let Some(index) = kept
            .iter()
            .position(|traced| traced.place == place && traced.layers == layers)
        {
            let traced = kept.remove(index);
            let found = (traced.records.clone(), traced.total);
            kept.push(traced);
            return found;
        }
        let (records, total) = trace(layers, bounds, reach, scale);
        if kept.len() == KEPT {
            kept.remove(0);
        }
        kept.push(Traced {
            layers: layers.to_vec(),
            place,
            records: records.clone(),
            total,
        });
        (records, total)
    });
    let first = outlines.len();
    outlines.extend_from_slice(&records);
    let points = records.len() / 2;
    (points > 0 && total > 0.0).then_some([first as f32, points as f32, total])
}

/// The outline's records, two a point, and its whole length.
fn trace(
    layers: &[SdfLayer],
    bounds: Geometry,
    reach: Geometry,
    scale: f64,
) -> (Vec<[f32; 2]>, f32) {
    let cell = (CELL / scale)
        .max(reach.width / MAX_CELLS)
        .max(reach.height / MAX_CELLS);
    let local = |point: [f64; 2]| {
        [
            ((point[0] - bounds.x) * scale) as f32,
            ((point[1] - bounds.y) * scale) as f32,
        ]
    };
    let mut loops: Vec<Vec<[f32; 2]>> = march(layers, reach, cell)
        .into_iter()
        .map(|contour| start_at_top(contour.into_iter().map(local).collect()))
        .filter(|contour| contour.len() > 3)
        .collect();
    let mut tolerance = 0.2_f32;
    let mut simplified = loops
        .iter()
        .map(|contour| simplify(contour, tolerance))
        .collect::<Vec<_>>();
    while simplified.iter().map(Vec::len).sum::<usize>() > MAX_POINTS && tolerance < 64.0 {
        tolerance *= 2.0;
        simplified = loops
            .iter()
            .map(|contour| simplify(contour, tolerance))
            .collect();
    }
    loops = simplified;
    loops.sort_by(|a, b| {
        a[0][1]
            .total_cmp(&b[0][1])
            .then(a[0][0].total_cmp(&b[0][0]))
    });
    let mut records = Vec::new();
    let mut total = 0.0_f32;
    for contour in &loops {
        let mut along = 0.0_f32;
        for (index, point) in contour.iter().enumerate() {
            if index > 0 {
                let step = length(point, &contour[index - 1]);
                along += step;
                total += step;
            }
            let closing = index + 1 == contour.len();
            records.push(*point);
            records.push([
                total,
                if closing {
                    -along.max(f32::MIN_POSITIVE)
                } else {
                    along
                },
            ]);
        }
    }
    (records, total)
}

fn length(a: &[f32; 2], b: &[f32; 2]) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

/// The zero crossings of the composition over a grid of `cell`-sized cells
/// covering `reach` and a cell more, as closed loops with the surface on
/// their right: clockwise round a shape, the other way round a hole.
fn march(layers: &[SdfLayer], reach: Geometry, cell: f64) -> Vec<Vec<[f64; 2]>> {
    let across = (reach.width / cell).ceil() as usize + 2;
    let down = (reach.height / cell).ceil() as usize + 2;
    let origin = [reach.x - cell, reach.y - cell];
    let corner = |i: usize, j: usize| [origin[0] + i as f64 * cell, origin[1] + j as f64 * cell];
    let mut values = Vec::with_capacity((across + 1) * (down + 1));
    for j in 0..=down {
        for i in 0..=across {
            let [x, y] = corner(i, j);
            values.push(composed_distance(layers, [x as f32, y as f32]));
        }
    }
    let value = |i: usize, j: usize| values[j * (across + 1) + i];
    // Each grid edge by its upper-left corner and direction.
    let edge_id =
        |i: usize, j: usize, vertical: bool| 2 * (j * (across + 1) + i) + usize::from(vertical);
    let mut next = BTreeMap::new();
    let mut points = BTreeMap::new();
    for j in 0..down {
        for i in 0..across {
            let corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)];
            let level = corners.map(|(x, y)| value(x, y));
            let inside = level.map(|value| value < 0.0);
            let edges = [
                edge_id(i, j, false),
                edge_id(i + 1, j, true),
                edge_id(i, j + 1, false),
                edge_id(i, j, true),
            ];
            let leaving: Vec<usize> = (0..4)
                .filter(|&k| inside[k] && !inside[(k + 1) % 4])
                .collect();
            for k in 0..4 {
                if inside[k] != inside[(k + 1) % 4] {
                    let (a, b) = (corners[k], corners[(k + 1) % 4]);
                    let t = f64::from(level[k] / (level[k] - level[(k + 1) % 4]));
                    let (from, to) = (corner(a.0, a.1), corner(b.0, b.1));
                    points.insert(
                        edges[k],
                        [
                            from[0] + (to[0] - from[0]) * t,
                            from[1] + (to[1] - from[1]) * t,
                        ],
                    );
                }
            }
            let centre_inside = level.iter().sum::<f32>() < 0.0;
            for &k in &leaving {
                let end = if leaving.len() == 1 {
                    (0..4).find(|&e| !inside[e] && inside[(e + 1) % 4])
                } else if centre_inside {
                    Some((k + 1) % 4)
                } else {
                    Some((k + 3) % 4)
                };
                if let Some(end) = end {
                    next.insert(edges[k], edges[end]);
                }
            }
        }
    }
    let mut loops = Vec::new();
    let mut seen = std::collections::BTreeSet::new();
    for &start in next.keys() {
        if seen.contains(&start) {
            continue;
        }
        let mut contour = Vec::new();
        let mut at = start;
        let closed = loop {
            if !seen.insert(at) {
                break at == start;
            }
            contour.push(points[&at]);
            match next.get(&at) {
                Some(&following) => at = following,
                None => break false,
            }
        };
        if closed {
            loops.push(contour);
        }
    }
    loops
}

/// The loop started where it is highest across the middle of its own box,
/// and closed by repeating that point at the end.
fn start_at_top(contour: Vec<[f32; 2]>) -> Vec<[f32; 2]> {
    if contour.len() < 3 {
        return contour;
    }
    let (low, high) = contour
        .iter()
        .fold((f32::MAX, f32::MIN), |(low, high), point| {
            (low.min(point[0]), high.max(point[0]))
        });
    let middle = (low + high) / 2.0;
    let count = contour.len();
    let mut best: Option<(usize, [f32; 2])> = None;
    for index in 0..count {
        let (a, b) = (contour[index], contour[(index + 1) % count]);
        if (a[0] <= middle) != (b[0] <= middle) {
            let t = (middle - a[0]) / (b[0] - a[0]);
            let crossing = [middle, a[1] + (b[1] - a[1]) * t];
            if best.is_none_or(|(_, point)| crossing[1] < point[1]) {
                best = Some((index, crossing));
            }
        }
    }
    let Some((index, crossing)) = best else {
        return contour;
    };
    let mut started = vec![crossing];
    started.extend((1..=count).map(|step| contour[(index + step) % count]));
    started.push(crossing);
    started
}

/// Fewer points along the same line, none of the dropped ones further than
/// `tolerance` from it; the first and last kept.
fn simplify(points: &[[f32; 2]], tolerance: f32) -> Vec<[f32; 2]> {
    if points.len() < 3 {
        return points.to_vec();
    }
    let mut keep = vec![false; points.len()];
    keep[0] = true;
    keep[points.len() - 1] = true;
    let mut pending = vec![(0, points.len() - 1)];
    while let Some((from, to)) = pending.pop() {
        let (a, b) = (points[from], points[to]);
        let mut furthest = (0.0_f32, 0);
        for (index, point) in points.iter().enumerate().take(to).skip(from + 1) {
            let away = off_segment(point, &a, &b);
            if away > furthest.0 {
                furthest = (away, index);
            }
        }
        if furthest.0 > tolerance {
            keep[furthest.1] = true;
            pending.push((from, furthest.1));
            pending.push((furthest.1, to));
        }
    }
    points
        .iter()
        .zip(keep)
        .filter_map(|(point, kept)| kept.then_some(*point))
        .collect()
}

/// How far `point` lies from the segment `a`..`b`.
fn off_segment(point: &[f32; 2], a: &[f32; 2], b: &[f32; 2]) -> f32 {
    let span = [b[0] - a[0], b[1] - a[1]];
    let squared = span[0] * span[0] + span[1] * span[1];
    let t = if squared > 0.0 {
        (((point[0] - a[0]) * span[0] + (point[1] - a[1]) * span[1]) / squared).clamp(0.0, 1.0)
    } else {
        0.0
    };
    length(point, &[a[0] + span[0] * t, a[1] + span[1] * t])
}
