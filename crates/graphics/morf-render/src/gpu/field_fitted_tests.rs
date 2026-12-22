//! Runs of text and drawings fitted to polygons, drawn and held against
//! their CPU twins: a pixel is painted exactly where the twin says.

use super::field_hard_tests::{SIZE, agrees, list};
use super::field_pass::FieldVariant;
use super::field_tests::{alpha_at, field_layer, read_frame};
use crate::*;
use crate::{Corner, Corners, EdgeMode, GlyphRun, SdfLayer, Shape};

/// A frame with a square hole, a triangle in the hole and a notch in its side.
const DRAWING: &str = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'>\
    <path fill-rule='evenodd' d='M1 1H15V15H1ZM4 4V12H12V4Z'/>\
    <path d='M6 10L8 6L10 10Z'/></svg>";

fn run_layer(text: &str) -> SdfLayer {
    let mut layer = field_layer(4.0, 12.0, 56.0, Shape::Polygon);
    layer.bounds.height = 40.0;
    layer.run = Some(Box::new(GlyphRun {
        text: text.into(),
        family: "sans-serif".into(),
        axes: Vec::new(),
    }));
    layer
}

fn drawing_layer(corner: Corner, radius: f32) -> SdfLayer {
    let mut layer = field_layer(4.0, 4.0, 56.0, Shape::Polygon);
    layer.svg_source = Some(DRAWING.into());
    layer.fit_canvas = true;
    layer.corners = Corners::all(corner);
    layer.radii = [radius; 4];
    layer
}

fn fitted_agrees(backend: &mut WgpuBackend, layers: Vec<SdfLayer>, edge: EdgeMode, what: &str) {
    let drawn = list(layers.clone(), edge, (0.0, 0.0));
    assert_eq!(
        FieldVariant::for_command(&drawn.commands[0]),
        FieldVariant::General
    );
    let pixels = read_frame(backend, &drawn, SIZE);
    assert!(
        morf_paint::field::composable(&layers),
        "{what}: no twin was fitted"
    );
    agrees(&pixels, 0.01, what, |point| {
        morf_paint::field::composed_distance(&layers, edge.snap(point, [0.0, 0.0]))
    });
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_run_of_text_paints_where_its_twin_says() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    for text in ["Ag", "8@", "fi"] {
        fitted_agrees(&mut backend, vec![run_layer(text)], EdgeMode::Hard, text);
    }
    let mut bold = run_layer("Ag");
    bold.thickness = 1.5;
    fitted_agrees(&mut backend, vec![bold], EdgeMode::Hard, "thickened");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn every_corner_cut_of_a_drawing_paints_where_its_twin_says() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    for corner in [
        Corner::Square,
        Corner::Chamfer,
        Corner::Round,
        Corner::Notch,
        Corner::Steps,
    ] {
        let layer = drawing_layer(corner, 2.5);
        fitted_agrees(
            &mut backend,
            vec![layer],
            EdgeMode::Hard,
            &format!("{corner:?}"),
        );
    }
    for corner in [Corner::Chamfer, Corner::Square, Corner::Steps] {
        let mut layer = drawing_layer(corner, 2.5);
        layer.corners.mix = 0.5;
        fitted_agrees(
            &mut backend,
            vec![layer],
            EdgeMode::Hard,
            &format!("{corner:?} halfway from round"),
        );
    }
    let mut cut = drawing_layer(Corner::Chamfer, 2.0);
    cut.operation = crate::Operation::Subtract;
    let plate = field_layer(0.0, 0.0, 64.0, Shape::Box);
    fitted_agrees(&mut backend, vec![plate, cut], EdgeMode::Hard, "cut out");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_fitted_drawing_on_a_grid_paints_whole_cells() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let edge = EdgeMode::Grid(4.0);
    let layer = drawing_layer(Corner::Chamfer, 4.0);
    fitted_agrees(&mut backend, vec![layer.clone()], edge, "grid");
    let pixels = read_frame(&mut backend, &list(vec![layer], edge, (0.0, 0.0)), SIZE);
    for y in 0..SIZE {
        for x in 0..SIZE {
            let cell = alpha_at(&pixels, SIZE, x / 4 * 4, y / 4 * 4);
            assert_eq!(
                alpha_at(&pixels, SIZE, x, y),
                cell,
                "({x}, {y}) is not its cell"
            );
        }
    }
}
