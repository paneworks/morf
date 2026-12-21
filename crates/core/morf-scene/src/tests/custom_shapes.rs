use std::time::Duration;

use crate::*;

fn wave(scene: &mut Scene) -> NodeHandle {
    scene
        .define_shape(
            "wave",
            &[("amplitude".to_owned(), 4.0), ("waves".to_owned(), 3.0)],
        )
        .unwrap();
    let node = scene.create(Element::SdfShape);
    scene.assign(node, "shape", "wave").unwrap();
    node
}

#[test]
fn a_registered_shape_takes_its_own_parameter_names() {
    let mut scene = Scene::new();
    let node = wave(&mut scene);
    assert_eq!(
        scene.custom_shape("wave"),
        Some((0, &["amplitude".to_owned(), "waves".to_owned()][..]))
    );
    assert_eq!(scene.number(node, "amplitude").unwrap(), 4.0);
    assert_eq!(scene.number(node, "waves").unwrap(), 3.0);
    scene.assign(node, "waves", 5.0).unwrap();
    assert_eq!(scene.number(node, "waves").unwrap(), 5.0);
    assert_eq!(scene.number(node, "param_2").unwrap(), 5.0);
    let plain = scene.create(Element::SdfShape);
    assert!(
        scene.number(plain, "amplitude").is_err(),
        "a circle has no amplitude"
    );
}

#[test]
fn a_parameter_animates_from_the_shape_default() {
    let mut scene = Scene::new();
    let node = wave(&mut scene);
    scene
        .set_behavior(
            node,
            "amplitude",
            Some(Behavior {
                duration: Duration::from_millis(100),
                easing: Easing::Linear,
                ..Behavior::default()
            }),
        )
        .unwrap();
    scene.assign(node, "amplitude", 12.0).unwrap();
    scene.tick_animations(Duration::from_millis(50)).unwrap();
    let halfway = scene.number(node, "amplitude").unwrap();
    assert!((halfway - 8.0).abs() < 0.01, "{halfway}");
    scene.tick_animations(Duration::from_millis(60)).unwrap();
    assert_eq!(scene.number(node, "amplitude").unwrap(), 12.0);
}

#[test]
fn registering_again_keeps_the_id_and_refuses_taken_names() {
    let mut scene = Scene::new();
    assert_eq!(scene.define_shape("wave", &[]).unwrap(), 0);
    assert_eq!(scene.define_shape("blob", &[]).unwrap(), 1);
    assert_eq!(
        scene
            .define_shape("wave", &[("amplitude".to_owned(), 1.0)])
            .unwrap(),
        0
    );
    assert!(
        scene
            .define_shape("bad", &[("radius".to_owned(), 1.0)])
            .is_err()
    );
    let five: Vec<_> = (0..5).map(|index| (format!("p{index}"), 0.0)).collect();
    assert!(scene.define_shape("many", &five).is_err());
}
