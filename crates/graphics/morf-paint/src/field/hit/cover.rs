//! Where a field covers, as rectangles: settled a block at a time, so a wide
//! shape costs what its corners do and not its pixels.

use morf_value::region::{Corner, Rect, mask_rects};

use super::HitTwin;
use crate::field::twin::{Prepared, prepare};

/// A block's side, in samples.
const BLOCK: usize = 16;
/// How far apart distances may be and still count as the same.
const FLAT: f32 = 0.02;

/// Rows `from` to before `to`, covered alike: from and to before each span.
#[derive(Debug, PartialEq)]
struct Run {
    from: i32,
    to: i32,
    spans: Vec<(i32, i32)>,
}

/// The points one axis is measured at: the first of them, how far apart
/// they are, and the pixels each stands for, first and last.
struct Axis {
    start: f32,
    pitch: f32,
    pixels: Vec<(i32, i32)>,
}

impl Axis {
    /// The axis of `size` pixels sampled `samples` times each from `first`,
    /// a sample measured where `snap` puts it.
    fn of(first: f64, size: i32, samples: i32, grid: f32, snap: impl Fn(f32) -> f32) -> Self {
        let step = 1.0 / f64::from(samples);
        let mut pixels: Vec<(i32, i32)> = Vec::with_capacity(size.max(0) as usize);
        let (mut start, mut last) = (0.0, None);
        for sample in 0..size * samples {
            let at = snap((first + (f64::from(sample) + 0.5) * step) as f32);
            let pixel = sample / samples;
            match pixels.last_mut() {
                Some(range) if grid > 0.0 && last == Some(at) => range.1 = pixel,
                _ => pixels.push((pixel, pixel)),
            }
            if last.is_none() {
                start = at;
            }
            last = Some(at);
        }
        let pitch = if grid > 0.0 { grid } else { step as f32 };
        Self {
            start,
            pitch,
            pixels,
        }
    }

    fn at(&self, index: usize) -> f32 {
        self.start + index as f32 * self.pitch
    }
}

/// A field measured over a lattice of points, those on every eighth line
/// kept.
struct Lattice<'a> {
    twin: &'a HitTwin,
    prepared: Vec<Prepared<'a>>,
    x: Axis,
    y: Axis,
    kept: Vec<f32>,
    across: usize,
    /// How near nothing a distance read off a plane is measured instead.
    doubt: f32,
}

impl Lattice<'_> {
    fn measure(&self, column: usize, row: usize) -> f32 {
        let point = [self.x.at(column), self.y.at(row)];
        self.twin.distance(&self.prepared, point, &mut |_| None)
    }

    /// The distance at half-block line `column`, `row`.
    fn line(&mut self, column: usize, row: usize) -> f32 {
        let slot = row * self.across + column;
        if self.kept[slot].is_nan() {
            self.kept[slot] = self.measure(column * BLOCK / 2, row * BLOCK / 2);
        }
        self.kept[slot]
    }

    /// The rows of the block whose first point is `column`, `row`, a bit to
    /// each covered point.
    fn block(&mut self, column: usize, row: usize) -> [u16; BLOCK] {
        let (left, top) = (column * 2 / BLOCK, row * 2 / BLOCK);
        let mut lines = [[0.0_f32; 3]; 3];
        for (j, line) in lines.iter_mut().enumerate() {
            for (i, distance) in line.iter_mut().enumerate() {
                *distance = self.line(left + i, top + j);
            }
        }
        // Each point answers for those half way to the next.
        let clear = (BLOCK / 4) as f32 * self.x.pitch * 1.415 * 2.0;
        let inside = lines[0][0] <= 0.0;
        if (lines.iter().flatten()).all(|&each| each.abs() > clear && (each <= 0.0) == inside) {
            return [if inside { u16::MAX } else { 0 }; BLOCK];
        }
        let [across, down] =
            [lines[0][2], lines[2][0]].map(|far| (far - lines[0][0]) / BLOCK as f32);
        let plane = |x: usize, y: usize| lines[0][0] + across * x as f32 + down * y as f32;
        let half = BLOCK / 2;
        let near = |distance: f32, expected: f32| (distance - expected).abs() <= FLAT;
        let odd = [(3, 5), (12, 1), (1, 13), (11, 10)];
        let mut rows = [0_u16; BLOCK];
        if (0..9).all(|each| {
            near(
                lines[each / 3][each % 3],
                plane(each % 3 * half, each / 3 * half),
            )
        }) && odd
            .iter()
            .all(|&(x, y)| near(self.measure(column + x, row + y), plane(x, y)))
        {
            for (y, bits) in rows.iter_mut().enumerate() {
                for x in 0..BLOCK {
                    let mut distance = plane(x, y);
                    if distance.abs() < self.doubt {
                        distance = self.measure(column + x, row + y);
                    }
                    *bits |= u16::from(distance <= 0.0) << x;
                }
            }
        } else if (0..3).all(|i| near(lines[1][i], lines[0][i]) && near(lines[2][i], lines[0][i]))
            && (0..3).all(|i| {
                near(
                    self.measure(column + i * half, row + 3 + 4 * i),
                    lines[0][i],
                )
            })
        {
            let mut bits = 0;
            self.strip(|at| self.measure(column + at, row), 0, BLOCK, &mut bits);
            rows.fill(bits);
        } else if lines
            .iter()
            .all(|line| near(line[1], line[0]) && near(line[2], line[0]))
            && (0..3).all(|j| {
                near(
                    self.measure(column + 3 + 4 * j, row + j * half),
                    lines[j][0],
                )
            })
        {
            let mut bits = 0;
            self.strip(|at| self.measure(column, row + at), 0, BLOCK, &mut bits);
            for (y, line) in rows.iter_mut().enumerate() {
                *line = if bits >> y & 1 == 1 { u16::MAX } else { 0 };
            }
        } else {
            self.quarter((column, row), BLOCK, (0, 0), &mut rows);
        }
        rows
    }

    /// Sets the covered ones of the `length` points from `from` that
    /// `measure` gives the distances of.
    fn strip(
        &self,
        measure: impl Fn(usize) -> f32 + Copy,
        from: usize,
        length: usize,
        bits: &mut u16,
    ) {
        let half = length / 2;
        let middle = measure(from + half);
        if length > 1 && middle.abs() * 0.5 <= half as f32 * self.x.pitch {
            self.strip(measure, from, half, bits);
            self.strip(measure, from + half, half, bits);
        } else if middle <= 0.0 {
            *bits |= (((1_u32 << length) - 1) << from) as u16;
        }
    }

    /// Fills the square of `side` points at `offset` in `block`: by its
    /// middle's distance where that settles it, else by its quarters.
    fn quarter(
        &self,
        block: (usize, usize),
        side: usize,
        offset: (usize, usize),
        rows: &mut [u16; BLOCK],
    ) {
        let half = side / 2;
        let middle = self.measure(block.0 + offset.0 + half, block.1 + offset.1 + half);
        if side > 1 && middle.abs() * 0.5 <= half as f32 * self.x.pitch * 1.415 {
            for each in 0..4 {
                let quarter = (offset.0 + each % 2 * half, offset.1 + each / 2 * half);
                self.quarter(block, half, quarter, rows);
            }
        } else if middle <= 0.0 {
            let bits = (((1_u32 << side) - 1) << offset.0) as u16;
            for line in &mut rows[offset.1..offset.1 + side] {
                *line |= bits;
            }
        }
    }

    /// The rows from `row`, a block of them: whether they are all alike, and
    /// each one's covered points, block by block.
    fn band(&mut self, row: usize, blocks: &mut [[u16; BLOCK]]) -> bool {
        let mut alike = true;
        let mut block = 0;
        while block < blocks.len() {
            let distance = self.line(block * 2 + 1, row * 2 / BLOCK + 1);
            let reach = distance.abs() * 0.5 / self.x.pitch;
            let half = (BLOCK / 2) as f32;
            if reach <= half * 1.415 {
                blocks[block] = self.block(block * BLOCK, row);
                alike = false;
                block += 1;
                continue;
            }
            let along = (reach * reach - half * half).sqrt() - half;
            let settled = 1 + (along / BLOCK as f32) as usize;
            let end = (block + settled).min(blocks.len());
            blocks[block..end].fill([if distance <= 0.0 { u16::MAX } else { 0 }; BLOCK]);
            block = end;
        }
        alike
    }
}

impl HitTwin {
    /// Where the field covers in `window`, as disjoint rectangles of whole
    /// pixels: those of [`HitTwin::mask`].
    pub fn rects(&self, window: Rect, samples: u32) -> Vec<Rect> {
        let bounds = [window.x, window.y, window.width, window.height];
        if window.width <= 0 || window.height <= 0 {
            return Vec::new();
        }
        let samples = samples.max(1);
        let (grid, step) = (self.edge.grid(), 1.0 / samples as f32);
        match self.plain_inverse() {
            Some(move_by) if grid <= 0.0 || grid >= step => self
                .runs(bounds, samples as i32, move_by)
                .into_iter()
                .flat_map(|run| {
                    let (y, height) = (window.y + run.from, run.to - run.from);
                    run.spans.into_iter().map(move |(from, to)| Rect {
                        x: window.x + from,
                        y,
                        width: to - from,
                        height,
                    })
                })
                .collect(),
            _ => {
                let mask = self.mask(bounds, samples);
                mask_rects(window, &mask).unwrap_or_else(|_| vec![window])
            }
        }
    }

    /// The runs of rows in `bounds` that are covered alike.
    fn runs(&self, bounds: [i32; 4], samples: i32, move_by: [f64; 2]) -> Vec<Run> {
        let grid = self.edge.grid();
        let axis = |index: usize| {
            let first = f64::from(bounds[index]) + move_by[index];
            Axis::of(first, bounds[index + 2], samples, grid, |at| {
                self.edge.snap([at, at], self.origin)[index]
            })
        };
        let (x, y) = (axis(0), axis(1));
        let (columns, height) = (x.pixels.len(), y.pixels.len());
        let blocks = columns.div_ceil(BLOCK);
        let across = blocks * 2 + 1;
        let kept = vec![f32::NAN; across * (height.div_ceil(BLOCK) * 2 + 1)];
        // A stair keeps to a plane but for a step either side of it.
        let stairs = self
            .layers
            .iter()
            .any(|layer| layer.corners.kinds.contains(&Corner::Steps));
        let doubt = if stairs { 1.5 * x.pitch } else { 0.05 };
        let mut lattice = Lattice {
            twin: self,
            prepared: prepare(&self.layers),
            x,
            y,
            kept,
            across,
            doubt,
        };
        let mut covered = vec![[0_u16; BLOCK]; blocks];
        let mut runs = Vec::new();
        for row in (0..height).step_by(BLOCK) {
            let alike = lattice.band(row, &mut covered);
            let end = (row + BLOCK).min(height);
            let lines = if alike { row..row + 1 } else { row..end };
            for line in lines {
                let last = if alike { end - 1 } else { line };
                let run = Run {
                    from: lattice.y.pixels[line].0,
                    to: lattice.y.pixels[last].1 + 1,
                    spans: spans(&covered, line - row, &lattice.x.pixels),
                };
                join(&mut runs, run);
            }
        }
        runs
    }
}

/// The pixels covered in line `line` of `blocks`, as spans.
fn spans(blocks: &[[u16; BLOCK]], line: usize, pixels: &[(i32, i32)]) -> Vec<(i32, i32)> {
    let mut spans = Vec::new();
    let mut open: Option<usize> = None;
    let mut close = |from: usize, to: usize| {
        if from < pixels.len() {
            let to = to.min(pixels.len());
            add(&mut spans, (pixels[from].0, pixels[to - 1].1 + 1));
        }
    };
    for (index, block) in blocks.iter().enumerate() {
        let bits = block[line];
        // The points where covered turns to not, or back.
        let before = u16::from(open.is_some());
        let mut turns = bits ^ (bits << 1 | before);
        while turns != 0 {
            let column = index * BLOCK + turns.trailing_zeros() as usize;
            match open.take() {
                Some(from) => close(from, column),
                None => open = Some(column),
            }
            turns &= turns - 1;
        }
    }
    if let Some(from) = open {
        close(from, pixels.len());
    }
    spans
}

/// Adds a span that starts no earlier than the last one does.
fn add(spans: &mut Vec<(i32, i32)>, span: (i32, i32)) {
    match spans.last_mut() {
        Some(last) if last.1 >= span.0 => last.1 = last.1.max(span.1),
        _ => spans.push(span),
    }
}

/// Puts `run` after `runs`: a pixel row both reach is covered where either
/// is, and rows alike make one run.
fn join(runs: &mut Vec<Run>, mut run: Run) {
    if let Some(last) = runs.last_mut()
        && last.to > run.from
    {
        let mut both: Vec<_> = last.spans.iter().chain(&run.spans).copied().collect();
        both.sort_unstable();
        let mut spans = Vec::new();
        for span in both {
            add(&mut spans, span);
        }
        let shared = Run {
            from: run.from,
            to: run.from + 1,
            spans,
        };
        last.to = run.from;
        if last.from == last.to {
            runs.pop();
        }
        run.from += 1;
        append(runs, shared);
    }
    append(runs, run);
}

fn append(runs: &mut Vec<Run>, run: Run) {
    if run.from >= run.to {
        return;
    }
    match runs.last_mut() {
        Some(last) if last.to == run.from && last.spans == run.spans => last.to = run.to,
        _ => runs.push(run),
    }
}
