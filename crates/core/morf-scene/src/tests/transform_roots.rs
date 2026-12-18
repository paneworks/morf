use std::time::Duration;

use crate::*;

#[test]
fn has_transform_tracks_transform_properties_and_resets() {
    let mut scene = Scene::new();
    let rect = scene.create(Element::Rect);
    assert!(!scene.has_transform(rect));

    scene.assign(rect, "x", 40.0).unwrap();
    scene.assign(rect, "opacity", 0.5).unwrap();
    assert!(!scene.has_transform(rect));

    let numeric_cases = [
        ("scale", 1.5, 1.0),
        ("scale_x", 2.0, 1.0),
        ("scale_y", 0.5, 1.0),
        ("skew_x", 15.0, 0.0),
        ("skew_y", -10.0, 0.0),
        ("translate_x", 12.0, 0.0),
        ("translate_y", -8.0, 0.0),
        ("transform_origin_x", 0.0, 0.5),
        ("transform_origin_y", 1.0, 0.5),
        ("rotation", 45.0, 0.0),
    ];
    for (prop, active, default) in numeric_cases {
        scene.assign(rect, prop, active).unwrap();
        assert!(scene.has_transform(rect), "{prop} should set has_transform");
        scene.assign(rect, prop, default).unwrap();
        assert!(
            !scene.has_transform(rect),
            "resetting {prop} should clear has_transform"
        );
    }

    let matrix = Value::List(vec![
        Value::Number(1.0),
        Value::Number(0.0),
        Value::Number(0.0),
        Value::Number(2.0),
    ]);
    scene.assign(rect, "transform_matrix", matrix).unwrap();
    assert!(scene.has_transform(rect));
    scene.assign(rect, "transform_matrix", Value::Nil).unwrap();
    assert!(!scene.has_transform(rect));

    let shape = scene.create(Element::SdfShape);
    assert!(!scene.has_transform(shape));
    scene
        .assign(
            shape,
            "matrix",
            Value::List(vec![
                Value::Number(1.0),
                Value::Number(0.2),
                Value::Number(0.0),
                Value::Number(1.0),
            ]),
        )
        .unwrap();
    assert!(scene.has_transform(shape));
    scene.assign(shape, "matrix", Value::Nil).unwrap();
    assert!(!scene.has_transform(shape));
}

#[test]
fn has_transform_tracks_stretch_and_animations() {
    let mut scene = Scene::new();
    let rect = scene.create(Element::Rect);
    scene.set_stretch(rect, Some(Stretch::default())).unwrap();
    assert!(scene.has_transform(rect));
    scene.set_stretch(rect, None).unwrap();
    assert!(!scene.has_transform(rect));

    scene
        .set_behavior(
            rect,
            "rotation",
            Some(Behavior {
                duration: Duration::from_millis(100),
                ..Behavior::default()
            }),
        )
        .unwrap();
    scene.assign(rect, "rotation", 90.0).unwrap();
    assert!(scene.has_transform(rect));
    scene.tick_animations(Duration::from_millis(100)).unwrap();
    assert!(scene.has_transform(rect));

    scene.assign(rect, "rotation", 0.0).unwrap();
    assert!(scene.has_transform(rect));
    scene.tick_animations(Duration::from_millis(100)).unwrap();
    assert!(!scene.has_transform(rect));

    scene.remove(rect).unwrap();
    assert!(!scene.has_transform(rect));
}

#[test]
fn incremental_roots_matches_create_reparent_and_remove() {
    let mut scene = Scene::new();
    assert!(scene.roots().is_empty());
    assert!(scene.roots_slice().is_empty());

    let a = scene.create(Element::Item);
    let b = scene.create(Element::Item);
    let c = scene.create(Element::Rect);
    assert_eq!(scene.roots(), vec![a, b, c]);
    assert_eq!(scene.roots_slice(), &[a, b, c]);

    scene.reparent(c, Some(a)).unwrap();
    assert_eq!(scene.roots(), vec![a, b]);

    scene.reparent(c, Some(b)).unwrap();
    assert_eq!(scene.roots(), vec![a, b]);

    scene.reparent(a, None).unwrap();
    assert_eq!(scene.roots(), vec![a, b]);

    scene.reparent(c, None).unwrap();
    assert_eq!(scene.roots(), vec![a, b, c]);

    scene.reparent(c, Some(a)).unwrap();
    scene.remove(a).unwrap();
    assert_eq!(scene.roots(), vec![b]);

    scene.remove(b).unwrap();
    assert!(scene.roots().is_empty());
}
