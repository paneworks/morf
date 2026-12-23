//! Areas hit by the field they are drawn with: the CPU twin a press is
//! measured against.

use super::*;

/// A button area at (10, 10), 80 by 40, drawn by a field whose first layer
/// is a box with `plate`'s properties.
fn button(plate: &[(&str, Value)]) -> (Scene, NodeHandle, NodeHandle, NodeHandle) {
    let mut scene = Scene::new();
    let root = scene.create(Element::Item);
    let area = scene.create(Element::MouseArea);
    let field = scene.create(Element::Sdf);
    let layer = scene.create(Element::SdfShape);
    scene.assign(area, "x", 10.0).unwrap();
    scene.assign(area, "y", 10.0).unwrap();
    for node in [area, field, layer] {
        scene.assign(node, "width", 80.0).unwrap();
        scene.assign(node, "height", 40.0).unwrap();
    }
    scene.assign(layer, "shape", "box").unwrap();
    for (name, value) in plate {
        scene.assign(layer, name, value.clone()).unwrap();
    }
    scene.reparent(area, Some(root)).unwrap();
    scene.reparent(field, Some(area)).unwrap();
    scene.reparent(layer, Some(field)).unwrap();
    scene.set_hit_shape(area, Some(layer)).unwrap();
    (scene, root, area, field)
}

fn laid_out(scene: &Scene, root: NodeHandle) -> Layout {
    Layout::compute(
        scene,
        root,
        Size {
            width: 100.0,
            height: 60.0,
        },
        &mut NoText,
    )
    .unwrap()
}

fn covers(scene: &Scene, root: NodeHandle, area: NodeHandle, x: f64, y: f64) -> bool {
    let layout = laid_out(scene, root);
    let twin = HitTwin::of(scene, &layout, area).unwrap().unwrap();
    twin.covers(x, y, &mut |_| None)
}

#[test]
fn a_cut_corner_misses_and_the_middle_hits() {
    for corner in ["chamfer", "steps", "notch"] {
        let (scene, root, area, _) = button(&[
            ("radius", Value::Number(12.0)),
            ("corner", Value::String(corner.into())),
        ]);
        assert!(!covers(&scene, root, area, 11.0, 11.0), "{corner}");
        assert!(!covers(&scene, root, area, 88.5, 48.5), "{corner}");
        assert!(covers(&scene, root, area, 50.0, 30.0), "{corner}");
        assert!(covers(&scene, root, area, 30.0, 11.0), "{corner}");
    }
    let (scene, root, area, _) = button(&[("shape", Value::String("hexagon".into()))]);
    assert!(!covers(&scene, root, area, 12.0, 30.0) || !covers(&scene, root, area, 30.0, 11.0));
    assert!(covers(&scene, root, area, 50.0, 30.0));
}

#[test]
fn an_area_hit_by_its_box_or_by_a_hidden_field_has_no_twin() {
    let (mut scene, root, area, field) = button(&[]);
    scene.assign(area, "hit", "box").unwrap();
    assert!(
        HitTwin::of(&scene, &laid_out(&scene, root), area)
            .unwrap()
            .is_none()
    );
    scene.assign(area, "hit", "auto").unwrap();
    scene.assign(field, "visible", false).unwrap();
    assert!(
        HitTwin::of(&scene, &laid_out(&scene, root), area)
            .unwrap()
            .is_none()
    );
}

#[test]
fn an_outline_only_hit_layer_takes_its_band_unless_it_asks_for_its_fill() {
    let (mut scene, root, area, field) = button(&[("radius", Value::Number(6.0))]);
    scene.assign(field, "fill_color", "#00000000").unwrap();
    scene.assign(field, "stroke_width", 4.0).unwrap();
    scene.assign(field, "stroke_color", "#ff0000").unwrap();
    // The field draws an inside outline four wide and no fill.
    assert!(covers(&scene, root, area, 12.0, 30.0));
    assert!(!covers(&scene, root, area, 50.0, 30.0));
    let layer = scene.children(field).unwrap()[0];
    scene.assign(layer, "hit", "fill").unwrap();
    assert!(covers(&scene, root, area, 50.0, 30.0));
    scene.assign(layer, "hit", "auto").unwrap();
    scene.assign(field, "fill_color", "#202020").unwrap();
    assert!(covers(&scene, root, area, 50.0, 30.0), "a filled field");
}

#[test]
fn a_layer_that_opts_in_joins_with_its_operation() {
    let (mut scene, root, area, field) = button(&[]);
    let hole = scene.create(Element::SdfShape);
    scene.assign(hole, "x", 30.0).unwrap();
    scene.assign(hole, "y", 10.0).unwrap();
    scene.assign(hole, "width", 20.0).unwrap();
    scene.assign(hole, "height", 20.0).unwrap();
    scene.assign(hole, "operation", "subtract").unwrap();
    scene.reparent(hole, Some(field)).unwrap();
    assert!(covers(&scene, root, area, 50.0, 30.0), "not counted");
    scene.assign(hole, "hit", "fill").unwrap();
    assert!(!covers(&scene, root, area, 50.0, 30.0));
    assert!(covers(&scene, root, area, 20.0, 30.0));
    // Absent while it has no opacity.
    scene.assign(hole, "opacity", 0.0).unwrap();
    assert!(covers(&scene, root, area, 50.0, 30.0));
}

#[test]
fn a_registered_shape_is_measured_by_its_twin_or_as_its_box() {
    let (mut scene, root, area, field) = button(&[]);
    let id = scene
        .define_shape("ellipse_twin", &[("inset".to_owned(), 2.0)])
        .unwrap();
    let layer = scene.children(field).unwrap()[0];
    scene.assign(layer, "shape", "ellipse_twin").unwrap();
    scene.assign(layer, "inset", 5.0).unwrap();
    let layout = laid_out(&scene, root);
    let twin = HitTwin::of(&scene, &layout, area).unwrap().unwrap();
    assert!(twin.has_custom());
    assert!(
        twin.covers(11.0, 11.0, &mut |_| None),
        "a box without a twin"
    );
    let mut asked = Vec::new();
    let mut circle = |call: CustomCall| {
        asked.push(call);
        Some(call.point[0].hypot(call.point[1]) - 15.0)
    };
    assert!(!twin.covers(11.0, 11.0, &mut circle));
    assert!(twin.covers(50.0, 30.0, &mut circle));
    assert_eq!(asked[0].id, id);
    assert_eq!(asked[0].params[0], 5.0);
    assert_eq!(asked[0].half, [40.0, 20.0]);
    assert_eq!(asked[1].point, [0.0, 0.0]);
}

#[test]
fn a_moved_and_scaled_area_is_hit_where_its_field_is_drawn() {
    let (mut scene, root, area, _) = button(&[
        ("radius", Value::Number(12.0)),
        ("corner", Value::String("chamfer".into())),
    ]);
    scene.assign(area, "scale", 0.5).unwrap();
    // Scaled about its centre (50, 30) to 40 by 20.
    assert!(covers(&scene, root, area, 50.0, 30.0));
    assert!(!covers(&scene, root, area, 30.5, 20.5));
    assert!(covers(&scene, root, area, 40.0, 21.0));
}

#[test]
fn the_mask_keeps_what_finer_samples_reach() {
    let (scene, root, area, _) = button(&[
        ("radius", Value::Number(12.5)),
        ("corner", Value::String("chamfer".into())),
    ]);
    let layout = laid_out(&scene, root);
    let twin = HitTwin::of(&scene, &layout, area).unwrap().unwrap();
    let window = [10, 10, 80, 40];
    let coarse = twin.mask(window, 1);
    let fine = twin.mask(window, 3);
    let at = |mask: &[bool], x: usize, y: usize| mask[y * 80 + x];
    for mask in [&coarse, &fine] {
        assert!(!at(mask, 0, 0) && !at(mask, 79, 39));
        assert!(at(mask, 40, 20) && at(mask, 0, 20) && at(mask, 40, 0));
    }
    let counted = |mask: &[bool]| mask.iter().filter(|inside| **inside).count();
    assert!(
        counted(&fine) > counted(&coarse),
        "{} {}",
        counted(&fine),
        counted(&coarse)
    );
    // Each pixel's centre agrees with the twin, leaps or not.
    for y in 0..40 {
        for x in 0..80 {
            let centre = twin.covers(10.5 + x as f64, 10.5 + y as f64, &mut |_| None);
            assert_eq!(at(&coarse, x, y), centre, "{x},{y}");
        }
    }
}

#[test]
fn the_mask_on_a_grid_is_what_its_samples_say_one_by_one() {
    for (edge, grid, at) in [
        ("pixel", 2.0, 10.0),
        ("pixel", 3.0, 10.4),
        ("grid", 2.0, 10.7),
        ("smooth", 2.0, 10.3),
    ] {
        for corner in ["steps", "round", "chamfer"] {
            let (mut scene, root, area, field) = button(&[
                ("radius", Value::Number(12.0)),
                ("corner", Value::String(corner.into())),
            ]);
            scene.assign(area, "x", at).unwrap();
            scene.assign(area, "y", at).unwrap();
            scene.assign(field, "edge", edge).unwrap();
            scene.assign(field, "edge_grid", grid).unwrap();
            let layout = laid_out(&scene, root);
            let twin = HitTwin::of(&scene, &layout, area).unwrap().unwrap();
            for samples in [1, 3] {
                let mask = twin.mask([8, 8, 86, 46], samples);
                for (index, inside) in mask.iter().enumerate() {
                    let (x, y) = (8 + index % 86, 8 + index / 86);
                    let step = 1.0 / f64::from(samples);
                    let any = (0..samples * samples).any(|sample| {
                        let (i, j) = (f64::from(sample % samples), f64::from(sample / samples));
                        let (x, y) = (x as f64 + (i + 0.5) * step, y as f64 + (j + 0.5) * step);
                        twin.covers(x, y, &mut |_| None)
                    });
                    assert_eq!(*inside, any, "{edge} {grid} {corner} x{samples} at {x},{y}");
                }
            }
        }
    }
}

#[test]
fn the_rectangles_are_the_mask() {
    let boxed = |x: f64, y: f64, width: f64, height: f64, more: &[(&'static str, Value)]| {
        let mut props = vec![
            ("shape", Value::String("box".into())),
            ("x", Value::Number(x)),
            ("y", Value::Number(y)),
            ("width", Value::Number(width)),
            ("height", Value::Number(height)),
        ];
        props.extend(more.iter().cloned());
        props
    };
    let word = |value: &str| Value::String(value.into());
    let number = Value::Number;
    for (edge, grid, at, rotation) in [
        ("smooth", 1.0, 0.0, 0.0),
        ("smooth", 1.0, 3.3, 0.0),
        ("pixel", 2.0, 0.0, 0.0),
        ("pixel", 3.0, 1.4, 0.0),
        ("grid", 2.0, 0.7, 0.0),
        ("smooth", 1.0, 5.0, 11.0),
    ] {
        for (round, seam) in [("round", 14.0), ("steps", 0.0), ("chamfer", 6.0)] {
            // A screen's frame: a ground less its opening, a panel joined
            // to its edge, an edge that slopes and a ring apart.
            let shapes = [
                boxed(0.0, 0.0, 300.0, 200.0, &[]),
                boxed(
                    9.5,
                    7.0,
                    280.0,
                    184.0,
                    &[
                        ("operation", word("subtract")),
                        ("radius", number(22.0)),
                        ("corner", word(round)),
                    ],
                ),
                boxed(
                    90.0,
                    -10.0,
                    120.0,
                    70.6,
                    &[
                        ("operation", word("smooth_union")),
                        ("blend", number(seam)),
                        ("radius", number(16.0)),
                        ("corner", word(round)),
                    ],
                ),
                boxed(30.0, 110.0, 70.0, 40.0, &[("rotation", number(17.0))]),
                boxed(200.0, 100.0, 60.0, 60.0, &[("shape", word("ring"))]),
            ];
            let mut scene = Scene::new();
            let root = scene.create(Element::Item);
            let area = scene.create(Element::MouseArea);
            let field = scene.create(Element::Sdf);
            for node in [area, field] {
                scene.assign(node, "width", 300.0).unwrap();
                scene.assign(node, "height", 200.0).unwrap();
            }
            scene.assign(area, "x", at).unwrap();
            scene.assign(area, "y", at).unwrap();
            scene.assign(area, "rotation", rotation).unwrap();
            scene.assign(field, "edge", edge).unwrap();
            scene.assign(field, "edge_grid", grid).unwrap();
            scene.reparent(area, Some(root)).unwrap();
            scene.reparent(field, Some(area)).unwrap();
            for props in &shapes {
                let shape = scene.create(Element::SdfShape);
                for (name, value) in props {
                    scene.assign(shape, name, value.clone()).unwrap();
                }
                scene.assign(shape, "hit", "fill").unwrap();
                scene.reparent(shape, Some(field)).unwrap();
            }
            scene.set_hit_shape(area, Some(field)).unwrap();
            let layout = laid_out(&scene, root);
            let twin = HitTwin::of(&scene, &layout, area).unwrap().unwrap();
            for samples in [1, 3] {
                let window = morf_value::region::Rect {
                    x: -5,
                    y: -9,
                    width: 320,
                    height: 221,
                };
                let mask = twin.mask([-5, -9, 320, 221], samples);
                let mut filled = vec![0_u8; mask.len()];
                for rect in twin.rects(window, samples) {
                    for y in rect.y + 9..rect.y + 9 + rect.height {
                        for x in rect.x + 5..rect.x + 5 + rect.width {
                            filled[(y * 320 + x) as usize] += 1;
                        }
                    }
                }
                let wrong = mask
                    .iter()
                    .zip(&filled)
                    .filter(|(inside, count)| u8::from(**inside) != **count)
                    .count();
                assert_eq!(
                    wrong, 0,
                    "{edge} {grid} {round} turned {rotation} x{samples}"
                );
                assert!(mask.contains(&true) && mask.contains(&false));
            }
        }
    }
}
