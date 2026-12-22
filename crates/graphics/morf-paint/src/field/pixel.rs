//! Boxes rounded to whole cells of a field's own grid (`edge = "pixel"`).

use morf_value::region::{Corner, EdgeMode, Shape};

use crate::SdfLayer;

/// Rounds each upright layer of a field whose corner is at `origin` to whole
/// cells of its own grid, its corners with it: one cut in steps goes no
/// deeper than a quarter of the shorter side. A side that had any length
/// keeps at least one cell. Letters and drawings stay as they are placed.
pub(crate) fn snap_layers(layers: &mut [SdfLayer], edge: EdgeMode, origin: [f64; 2]) {
    let Some(cell) = edge.own_grid().map(f64::from) else {
        return;
    };
    for layer in layers {
        if layer.rotation != 0.0
            || layer.matrix != [1.0, 0.0, 0.0, 1.0]
            || layer.shape == Shape::Polygon
            || (layer.morph > 0.0 && layer.morph_to == Shape::Polygon)
        {
            continue;
        }
        let side = |at: f64, length: f64, origin: f64| {
            let start = ((at - origin) / cell).round();
            let end = ((at + length - origin) / cell).round();
            let cells = (end - start).max(if length > 0.0 { 1.0 } else { 0.0 });
            (origin + start * cell, cells * cell)
        };
        let bounds = &mut layer.bounds;
        (bounds.x, bounds.width) = side(bounds.x, bounds.width, origin[0]);
        (bounds.y, bounds.height) = side(bounds.y, bounds.height, origin[1]);
        let cell = cell as f32;
        let quarter = (bounds.width.min(bounds.height) as f32 / 4.0 / cell).floor() * cell;
        for (radius, kind) in layer.radii.iter_mut().zip(layer.corners.kinds) {
            *radius = (*radius / cell).round() * cell;
            if kind == Corner::Steps {
                *radius = radius.min(quarter);
            }
        }
    }
}
