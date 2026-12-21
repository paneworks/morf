//! An area hit by its field, held against the field drawn on a real
//! adapter: where the twin says a press lands is where the field paints.

use morf_layout::{Layout, Size};
use morf_scene::{Element, NodeHandle, Scene, Value};

use super::field_tests::{alpha_at, read_frame};
use super::*;
use crate::tests::NoText;
use crate::*;

const SIZE: u32 = 64;

/// A 64 by 64 surface holding an area at (8, 10), 48 by 40, drawn by an
/// opaque field set up by `field` whose one layer is set up by `plate`.
fn button(
    area: &[(&str, Value)],
    field: &[(&str, Value)],
    plate: &[(&str, Value)],
) -> (Scene, NodeHandle, NodeHandle) {
    let mut scene = Scene::new();
    let root = scene.create(Element::Item);
    scene.assign(root, "width", 64.0).unwrap();
    scene.assign(root, "height", 64.0).unwrap();
    let mouse = scene.create(Element::MouseArea);
    let sdf = scene.create(Element::Sdf);
    let layer = scene.create(Element::SdfShape);
    scene.assign(mouse, "x", 8.0).unwrap();
    scene.assign(mouse, "y", 10.0).unwrap();
    for node in [mouse, sdf, layer] {
        scene.assign(node, "width", 48.0).unwrap();
        scene.assign(node, "height", 40.0).unwrap();
    }
    scene.assign(sdf, "fill_color", "#ffffff").unwrap();
    scene.assign(layer, "shape", "box").unwrap();
    for (node, properties) in [(mouse, area), (sdf, field), (layer, plate)] {
        for (name, value) in properties {
            scene.assign(node, name, value.clone()).unwrap();
        }
    }
    scene.reparent(mouse, Some(root)).unwrap();
    scene.reparent(sdf, Some(mouse)).unwrap();
    scene.reparent(layer, Some(sdf)).unwrap();
    scene.set_hit_shape(mouse, Some(layer)).unwrap();
    (scene, root, mouse)
}

/// Asserts that every pixel the twin answers alike a pixel around paints as
/// the twin says, and that the box's corner pixel is among those it misses.
fn agrees(
    backend: &mut WgpuBackend,
    scene: &Scene,
    root: NodeHandle,
    area: NodeHandle,
    what: &str,
) {
    let size = Size {
        width: 64.0,
        height: 64.0,
    };
    let layout = Layout::compute(scene, root, size, &mut NoText).unwrap();
    let pixels = read_frame(
        backend,
        &DrawList::from_scene(scene, &layout).unwrap(),
        SIZE,
    );
    let twin = HitTwin::of(scene, &layout, area).unwrap().unwrap();
    let covers = |x: f64, y: f64| twin.covers(x, y, &mut |_| None);
    let mut asked = 0;
    for y in 0..SIZE {
        for x in 0..SIZE {
            let (cx, cy) = (f64::from(x) + 0.5, f64::from(y) + 0.5);
            let inside = covers(cx, cy);
            let settled = [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)]
                .iter()
                .all(|(dx, dy)| covers(cx + dx, cy + dy) == inside);
            if !settled {
                continue;
            }
            asked += 1;
            let painted = alpha_at(&pixels, SIZE, x, y) > 127;
            assert_eq!(painted, inside, "{what}: ({x}, {y})");
        }
    }
    assert!(
        asked > 3000,
        "{what}: only {asked} pixels away from the edge"
    );
    assert!(!covers(8.5, 10.5), "{what}: the box's corner");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn every_corner_kind_is_hit_where_it_is_painted() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let hard = [("edge", Value::String("hard".into()))];
    for corner in ["chamfer", "steps", "notch", "round"] {
        let (scene, root, area) = button(
            &[],
            &hard,
            &[
                ("radius", Value::Number(14.0)),
                ("corner", Value::String(corner.into())),
            ],
        );
        agrees(&mut backend, &scene, root, area, corner);
    }
    let (scene, root, area) = button(&[], &hard, &[("shape", Value::String("hexagon".into()))]);
    agrees(&mut backend, &scene, root, area, "hexagon");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_grid_edge_and_a_turned_area_are_hit_where_they_are_painted() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let (scene, root, area) = button(
        &[],
        &[
            ("edge", Value::String("grid".into())),
            ("edge_grid", Value::Number(2.0)),
        ],
        &[
            ("radius", Value::Number(8.0)),
            ("corner", Value::String("steps".into())),
            ("corner_steps", Value::Number(4.0)),
        ],
    );
    agrees(&mut backend, &scene, root, area, "a grid");
    let (scene, root, area) = button(
        &[("rotation", Value::Number(12.0))],
        &[("edge", Value::String("hard".into()))],
        &[
            ("radius", Value::Number(12.0)),
            ("corner", Value::String("chamfer".into())),
        ],
    );
    agrees(&mut backend, &scene, root, area, "turned");
}
