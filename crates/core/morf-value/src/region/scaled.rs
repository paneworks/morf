//! Rasterising a region on a coarser grid.
//!
//! Split from `lib` because it is a different bargain, not a different
//! implementation: [`build`] answers exactly, and this answers to
//! within a cell in exchange for the square of the saving. Whether that is a
//! good trade is the caller's to know, so the two are named apart.

use crate::region::{
    MAX_PIXELS, Rect, Region, RegionError, ShapeParams, build, collect, compose, merge, rectangles,
};

/// The most samples a pixel is split into along each axis.
const MAX_SAMPLES: u32 = 4;

/// The divisor to use when the caller paints its own antialiased edge over the
/// region's boundary — a backdrop blur, a shadow.
///
/// Four pixels is sixteen times less work than one. Eight was tried, and is
/// four times cheaper again, but rectangles round outward — so a shape that
/// moves gets a region up to a cell larger on its leading edge, and at eight
/// that is visible: the blur appears to run ahead of the thing it belongs to.
/// The cost of a coarse grid is not blur, it is *registration*, and that is
/// what limits how coarse it can be.
pub const COVERED_EDGE_GRID: u32 = 4;

/// Builds a region on a grid `divisor` times coarser, and scales it back.
///
/// Rasterising is O(area) and a caller that rebuilds a full-screen region every
/// frame pays that every frame: measured at six milliseconds for six circles on
/// a 3456x2160 surface, in release, against a frame budget of sixteen. A
/// divisor of four is sixteen times less work.
///
/// What it costs is a boundary accurate to `divisor` pixels *in either
/// direction*. Rectangles round outward, so a region never shrinks wholesale —
/// but a shape sampled on a coarser grid can still miss a sliver a cell wide,
/// which is what happens along the tangent of a circle. Anything more than a
/// cell inside the fine region is covered; the last cell is a coin toss.
///
/// That is the right trade wherever the caller paints its own antialiased edge
/// over the boundary — a blur region, a shadow — and the wrong one wherever the
/// region's edge is itself the product, which is why this is a separate
/// function and [`build`] still means what it said.
pub fn build_scaled(
    width: u32,
    height: u32,
    regions: &[Region],
    divisor: u32,
) -> Result<Vec<Rect>, RegionError> {
    let divisor = divisor.max(1);
    if divisor == 1 {
        return build(width, height, regions);
    }
    let step = divisor as i32;
    let coarse: Vec<Region> = regions.iter().map(|region| shrink(region, step)).collect();
    let rects = build(width.div_ceil(divisor), height.div_ceil(divisor), &coarse)?;
    Ok(rects
        .into_iter()
        .map(|rect| Rect {
            x: rect.x * step,
            y: rect.y * step,
            width: rect.width * step,
            height: rect.height * step,
        })
        .collect())
}

/// One region and its children on a grid `step` times coarser.
///
/// Rectangles round outward, so the coarse region covers the fine one. A blur
/// that stops a pixel short of the shape drawn over it shows a hard edge; one
/// that overshoots by a pixel shows nothing at all.
fn shrink(region: &Region, step: i32) -> Region {
    let left = region.rect.x.div_euclid(step);
    let top = region.rect.y.div_euclid(step);
    let right = (region.rect.x + region.rect.width + step - 1).div_euclid(step);
    let bottom = (region.rect.y + region.rect.height + step - 1).div_euclid(step);
    let scale = step as f32;
    Region {
        rect: Rect {
            x: left,
            y: top,
            width: right - left,
            height: bottom - top,
        },
        shape: region.shape,
        params: scaled_params(&region.params, 1.0 / scale),
        operation: region.operation,
        children: region
            .children
            .iter()
            .map(|child| shrink(child, step))
            .collect(),
    }
}

/// How many samples along each axis of a logical pixel match an output at
/// `scale_120` (physical pixels per logical one, in 120ths, as Wayland gives
/// it): one at 1x, two up to 2x, three up to 3x.
pub fn samples_for_scale(scale_120: u32) -> u32 {
    scale_120.div_ceil(120).clamp(1, MAX_SAMPLES)
}

/// Builds a region in whole logical pixels, each sampled `samples` times
/// along both axes: a pixel is in when any of its samples is, so a shape's
/// edge on a finer output keeps every pixel it reaches into.
///
/// The tree is composed exactly on the finer grid, window by window, and
/// folded back, so a subtraction takes out only the pixels it covers whole.
/// A surface too large for the finer grid is sampled more coarsely.
pub fn build_sampled(
    width: u32,
    height: u32,
    regions: &[Region],
    samples: u32,
) -> Result<Vec<Rect>, RegionError> {
    let area = u64::from(width) * u64::from(height);
    let mut samples = samples.clamp(1, MAX_SAMPLES);
    while samples > 1 && area * u64::from(samples * samples) > MAX_PIXELS as u64 {
        samples -= 1;
    }
    if samples == 1 {
        return build(width, height, regions);
    }
    let surface = Rect {
        x: 0,
        y: 0,
        width: width as i32,
        height: height as i32,
    };
    let mut bounds = Vec::new();
    for region in regions {
        collect(region, surface, 0, &mut bounds)?;
    }
    let step = samples as i32;
    let fine: Vec<Region> = regions.iter().map(|region| grow(region, step)).collect();
    let mut rects = Vec::new();
    for window in merge(bounds) {
        let sampled = Rect {
            x: window.x * step,
            y: window.y * step,
            width: window.width * step,
            height: window.height * step,
        };
        let mut mask = vec![false; sampled.width as usize * sampled.height as usize];
        for region in &fine {
            compose(sampled, region, &mut mask, 0)?;
        }
        let (stride, fine_stride) = (window.width as usize, sampled.width as usize);
        let mut folded = vec![false; stride * window.height as usize];
        for (index, &inside) in mask.iter().enumerate() {
            if inside {
                let (x, y) = (index % fine_stride, index / fine_stride);
                folded[(y / samples as usize) * stride + x / samples as usize] = true;
            }
        }
        rectangles(window, &folded, &mut rects)?;
    }
    rects.sort_by_key(|rect| (rect.y, rect.x));
    Ok(rects)
}

/// The set pixels of `mask`, `window`'s pixels row by row, merged into
/// rectangles in the surface's frame.
pub fn mask_rects(window: Rect, mask: &[bool]) -> Result<Vec<Rect>, RegionError> {
    let mut rects = Vec::new();
    if window.width > 0 && window.height > 0 {
        rectangles(window, mask, &mut rects)?;
    }
    Ok(rects)
}

/// One region and its children on a grid `step` times finer.
fn grow(region: &Region, step: i32) -> Region {
    Region {
        rect: Rect {
            x: region.rect.x * step,
            y: region.rect.y * step,
            width: region.rect.width * step,
            height: region.rect.height * step,
        },
        shape: region.shape,
        params: scaled_params(&region.params, step as f32),
        operation: region.operation,
        children: region
            .children
            .iter()
            .map(|child| grow(child, step))
            .collect(),
    }
}

/// A shape's lengths multiplied by `factor`: its radii, wall, noise and
/// repetition. Counts, angles and fractions stay.
fn scaled_params(params: &ShapeParams, factor: f32) -> ShapeParams {
    let modifiers = params.modifiers;
    ShapeParams {
        radii: params.radii.map(|radius| radius * factor),
        thickness: params.thickness * factor,
        modifiers: crate::region::Modifiers {
            noise_amplitude: modifiers.noise_amplitude * factor,
            noise_scale: modifiers.noise_scale * factor,
            repeat_cell: modifiers.repeat_cell * factor,
            repeat_gap: modifiers.repeat_gap * factor,
            ..modifiers
        },
        ..*params
    }
}
