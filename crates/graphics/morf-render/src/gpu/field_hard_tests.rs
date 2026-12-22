//! Corner kinds, seam profiles and edge modes, drawn and held against their
//! CPU twins: a pixel is painted exactly where a click on it lands.

use morf_layout::Geometry;

use super::field_pass::FieldVariant;
use super::field_tests::{alpha_at, field_command, field_layer, read_frame};
use crate::*;
use crate::{BlendProfile, Corner, Corners, EdgeMode, Operation, SdfLayer, Shape};

pub(super) const SIZE: u32 = 64;
/// How far from the edge a smooth pixel must be before its coverage is
/// asserted; a hard or grid edge is asserted everywhere but on the edge.
const MARGIN: f32 = 2.0;

pub(super) fn list(layers: Vec<SdfLayer>, edge: EdgeMode, origin: (f64, f64)) -> DrawList {
    let mut scene = morf_scene::Scene::new();
    let node = scene.create(morf_scene::Element::Sdf);
    let mut command = field_command(node, layers);
    if let DrawCommand::Field {
        bounds, edge: mode, ..
    } = &mut command
    {
        *bounds = Geometry {
            x: origin.0,
            y: origin.1,
            width: 64.0 - origin.0,
            height: 64.0 - origin.1,
        };
        *mode = edge;
    }
    DrawList {
        commands: vec![command],
        layers: Vec::new(),
    }
}

/// Every pixel further than `margin` from the CPU's edge is painted as the
/// CPU says, and enough of them are on each side to prove something.
pub(super) fn agrees(pixels: &[u8], margin: f32, what: &str, distance: impl Fn([f32; 2]) -> f32) {
    let (mut inside, mut outside) = (0, 0);
    for y in 0..SIZE {
        for x in 0..SIZE {
            let signed = distance([x as f32 + 0.5, y as f32 + 0.5]);
            let alpha = alpha_at(pixels, SIZE, x, y);
            if signed < -margin {
                inside += 1;
                assert_eq!(alpha, 255, "{what}: {signed:.2} inside at ({x}, {y})");
            } else if signed > margin {
                outside += 1;
                assert_eq!(alpha, 0, "{what}: {signed:.2} outside at ({x}, {y})");
            }
        }
    }
    assert!(
        inside >= 8 && outside >= 8,
        "{what}: {inside} in, {outside} out"
    );
}

fn cornered(shape: Shape, corners: Corners) -> SdfLayer {
    let mut layer = field_layer(6.0, 10.0, 52.0, shape);
    layer.bounds.height = 40.0;
    layer.radii = [14.0, 10.0, 14.0, 10.0];
    layer.corners = corners;
    layer
}

fn kinds() -> Vec<Corners> {
    let mut all: Vec<Corners> = [
        Corner::Chamfer,
        Corner::Notch,
        Corner::Square,
        Corner::Steps,
    ]
    .map(Corners::all)
    .into();
    all.push(Corners {
        kinds: [Corner::Chamfer, Corner::Round, Corner::Steps, Corner::Notch],
        steps: 2.5,
        mix: 1.0,
    });
    all.push(Corners {
        mix: 0.5,
        ..Corners::all(Corner::Chamfer)
    });
    all
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn every_corner_kind_paints_where_it_is_clickable() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    for shape in [Shape::Box, Shape::Capsule] {
        for corners in kinds() {
            let layer = cornered(shape, corners);
            let pixels = read_frame(
                &mut backend,
                &list(vec![layer.clone()], EdgeMode::Smooth, (0.0, 0.0)),
                SIZE,
            );
            agrees(
                &pixels,
                MARGIN,
                &format!("{shape:?} {corners:?}"),
                |point| morf_paint::field::composed_distance(std::slice::from_ref(&layer), point),
            );
        }
    }
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_cornered_box_draws_the_same_through_the_general_pipeline() {
    require_gpu!();
    // A polygon of no opacity is left out of the composition and sends the
    // field to the general pipeline, the one every option falls back to.
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    for corners in kinds() {
        let layer = cornered(Shape::Box, corners);
        let analytic = list(vec![layer.clone()], EdgeMode::Smooth, (0.0, 0.0));
        let mut absent = layer.clone();
        absent.shape = Shape::Polygon;
        absent.opacity = 0.0;
        let general = list(vec![layer, absent], EdgeMode::Smooth, (0.0, 0.0));
        assert_eq!(
            FieldVariant::for_command(&analytic.commands[0]),
            FieldVariant::AnalyticOpaque
        );
        assert_eq!(
            FieldVariant::for_command(&general.commands[0]),
            FieldVariant::General
        );
        assert_eq!(
            read_frame(&mut backend, &analytic, SIZE),
            read_frame(&mut backend, &general, SIZE),
            "{corners:?}"
        );
    }
}

/// A wide bar and a tall one crossing it, the second joined by `operation`
/// with a `profile` seam.
fn crossing(operation: Operation, profile: BlendProfile) -> Vec<SdfLayer> {
    let mut bar = field_layer(4.0, 26.0, 56.0, Shape::Box);
    bar.bounds.height = 32.0;
    let mut post = field_layer(16.0, 4.0, 32.0, Shape::Box);
    post.bounds.height = 44.0;
    post.operation = operation;
    // A narrower groove for the thin arms of a subtraction.
    post.blend = if profile == BlendProfile::Groove {
        4.0
    } else {
        8.0
    };
    post.profile = profile;
    post.blend_steps = 3.0;
    vec![bar, post]
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn every_seam_profile_paints_what_the_cpu_composes() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    for profile in [
        BlendProfile::Chamfer,
        BlendProfile::Stairs,
        BlendProfile::Groove,
    ] {
        for operation in [
            Operation::SmoothUnion,
            Operation::SmoothSubtract,
            Operation::SmoothIntersect,
        ] {
            let layers = crossing(operation, profile);
            let drawn = list(layers.clone(), EdgeMode::Smooth, (0.0, 0.0));
            assert_eq!(
                FieldVariant::for_command(&drawn.commands[0]),
                FieldVariant::BoxesOpaque
            );
            let pixels = read_frame(&mut backend, &drawn, SIZE);
            agrees(
                &pixels,
                MARGIN,
                &format!("{profile:?} {operation:?}"),
                |point| morf_paint::field::composed_distance(&layers, point),
            );
        }
    }
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_hard_edge_is_in_or_out_by_the_sign_at_each_pixel() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let mut layers = crossing(Operation::SmoothUnion, BlendProfile::Stairs);
    layers[0].shape = Shape::Circle;
    let pixels = read_frame(
        &mut backend,
        &list(layers.clone(), EdgeMode::Hard, (0.0, 0.0)),
        SIZE,
    );
    for alpha in pixels.chunks(4).map(|pixel| pixel[3]) {
        assert!(alpha == 0 || alpha == 255, "a hard edge left {alpha}");
    }
    agrees(&pixels, 0.01, "hard", |point| {
        morf_paint::field::composed_distance(&layers, point)
    });
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_grid_edge_paints_whole_cells_where_they_are_clickable() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let edge = EdgeMode::Grid(4.0);
    let mut star = field_layer(6.0, 6.0, 52.0, Shape::Star);
    star.rotation = 10.0;
    let mut fading = field_layer(10.0, 12.0, 30.0, Shape::Box);
    fading.radii = [9.0; 4];
    let mut other = fading.clone();
    other.bounds.x = 30.0;
    other.opacity = 0.5;
    other.operation = Operation::SmoothUnion;
    other.blend = 6.0;
    // An analytic field, one box, and fading boxes: each its own pipeline.
    for (layers, variant) in [
        (vec![star], FieldVariant::AnalyticOpaque),
        (vec![fading.clone()], FieldVariant::OneBox),
        (vec![fading, other], FieldVariant::BoxesUniform),
    ] {
        // The node sits off the cell boundaries; the grid stays on the
        // surface's own pixels.
        let drawn = list(layers.clone(), edge, (3.0, 5.0));
        assert_eq!(FieldVariant::for_command(&drawn.commands[0]), variant);
        let pixels = read_frame(&mut backend, &drawn, SIZE);
        for y in 0..SIZE {
            for x in 0..SIZE {
                let alpha = alpha_at(&pixels, SIZE, x, y);
                let cell = alpha_at(&pixels, SIZE, x / 4 * 4, y / 4 * 4);
                assert_eq!(alpha, cell, "{variant:?}: ({x}, {y}) is not its cell");
            }
        }
        if variant != FieldVariant::BoxesUniform {
            agrees(&pixels, 0.01, &format!("{variant:?}"), |point| {
                morf_paint::field::composed_distance(&layers, edge.snap(point, [0.0, 0.0]))
            });
        }
    }
}

#[test]
fn hard_looks_route_away_from_the_pipelines_that_cannot_draw_them() {
    let mut scene = morf_scene::Scene::new();
    let node = scene.create(morf_scene::Element::Sdf);
    let variant = |layers: Vec<SdfLayer>| FieldVariant::for_command(&field_command(node, layers));
    let mut layer = field_layer(0.0, 0.0, 40.0, Shape::Box);
    layer.corners = Corners {
        mix: 0.0,
        ..Corners::all(Corner::Notch)
    };
    assert_eq!(variant(vec![layer.clone()]), FieldVariant::OneBox);
    layer.corners.mix = 0.2;
    assert_eq!(variant(vec![layer.clone()]), FieldVariant::AnalyticOpaque);
    layer.opacity = 0.5;
    assert_eq!(variant(vec![layer.clone()]), FieldVariant::Analytic);
    let mut seam = field_layer(20.0, 0.0, 40.0, Shape::Box);
    seam.operation = Operation::SmoothUnion;
    seam.opacity = 0.5;
    let round = field_layer(0.0, 0.0, 40.0, Shape::Box);
    seam.profile = BlendProfile::Circular;
    assert_eq!(
        variant(vec![round.clone(), seam.clone()]),
        FieldVariant::BoxesUniform
    );
    seam.profile = BlendProfile::Groove;
    assert_eq!(variant(vec![round, seam]), FieldVariant::Boxes);
}

/// On a grid of its own, a box is the same picture wherever its node lands:
/// whole cells of outline on every side, at any fraction of a pixel.
#[test]
#[ignore = "requires a GPU adapter"]
fn a_field_on_its_own_grid_has_even_sides_wherever_it_lands() {
    require_gpu!();
    let drawn = |x: f64, y: f64| {
        let mut scene = morf_scene::Scene::new();
        let root = scene.create(morf_scene::Element::Item);
        let field = scene.create(morf_scene::Element::Sdf);
        let shape = scene.create(morf_scene::Element::SdfShape);
        for (node, width, height) in [(root, 64.0, 64.0), (field, 31.0, 17.0), (shape, 31.0, 17.0)]
        {
            scene.assign(node, "width", width).unwrap();
            scene.assign(node, "height", height).unwrap();
        }
        scene.assign(field, "x", x).unwrap();
        scene.assign(field, "y", y).unwrap();
        scene.assign(field, "edge", "pixel").unwrap();
        scene.assign(field, "edge_grid", 2.0).unwrap();
        scene.assign(field, "fill_color", "#0000ff").unwrap();
        scene.assign(field, "stroke_color", "#ff0000").unwrap();
        scene.assign(field, "stroke_width", 2.0).unwrap();
        scene.assign(field, "stroke_alignment", "inside").unwrap();
        scene.assign(shape, "shape", "box").unwrap();
        scene.reparent(shape, Some(field)).unwrap();
        scene.reparent(field, Some(root)).unwrap();
        let size = morf_layout::Size {
            width: 64.0,
            height: 64.0,
        };
        let layout =
            morf_layout::Layout::compute(&scene, root, size, &mut crate::tests::NoText).unwrap();
        let list = DrawList::from_scene(&scene, &layout).unwrap();
        super::field_tests::render_readback(&list, SIZE)
    };
    let pixel = |pixels: &[u8], x: u32, y: u32| {
        let at = ((y * SIZE + x) * 4) as usize;
        [pixels[at], pixels[at + 2], pixels[at + 3]]
    };
    let picture = |pixels: &[u8], left: u32, top: u32| -> Vec<[u8; 3]> {
        (0..20)
            .flat_map(|y| (0..34).map(move |x| (x, y)))
            .map(|(x, y)| pixel(pixels, left + x, top + y))
            .collect()
    };
    let still = drawn(4.0, 6.0);
    // 31 by 17 is 16 by 9 cells: 32 by 18 pixels, two of them outline.
    for (x, y) in [(4, 14), (5, 14), (34, 14), (35, 14), (20, 6), (20, 23)] {
        assert_eq!(pixel(&still, x, y), [255, 0, 255], "outline at {x},{y}");
    }
    for (x, y) in [(6, 14), (33, 14), (20, 8), (20, 21)] {
        assert_eq!(pixel(&still, x, y), [0, 255, 255], "fill at {x},{y}");
    }
    for (x, y) in [(3, 14), (36, 14), (20, 5), (20, 24)] {
        assert_eq!(pixel(&still, x, y), [0, 0, 0], "nothing at {x},{y}");
    }
    for (x, y) in [(5.0, 6.0), (4.0, 7.0), (5.4, 7.3), (4.6, 6.7)] {
        let moved = drawn(x, y);
        let (left, top) = (x.round() as u32, y.round() as u32);
        assert_eq!(
            picture(&still, 4, 6),
            picture(&moved, left, top),
            "at {x},{y}"
        );
    }
}
