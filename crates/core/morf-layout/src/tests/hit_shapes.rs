use super::*;

/// A panel area under a button area, the button holding a field.
fn panel_and_button() -> (Scene, NodeHandle, NodeHandle, NodeHandle, NodeHandle) {
    let mut scene = Scene::new();
    let root = scene.create(Element::Item);
    let panel = scene.create(Element::MouseArea);
    let button = scene.create(Element::MouseArea);
    let field = scene.create(Element::Sdf);
    let plate = scene.create(Element::SdfShape);
    for node in [panel, button, field, plate] {
        scene.assign(node, "width", 40.0).unwrap();
        scene.assign(node, "height", 20.0).unwrap();
    }
    scene.reparent(panel, Some(root)).unwrap();
    scene.reparent(button, Some(root)).unwrap();
    scene.reparent(field, Some(button)).unwrap();
    scene.reparent(plate, Some(field)).unwrap();
    (scene, root, panel, button, plate)
}

fn laid_out(scene: &Scene, root: NodeHandle) -> Layout {
    Layout::compute(
        scene,
        root,
        Size {
            width: 100.0,
            height: 40.0,
        },
        &mut FixedText,
    )
    .unwrap()
}

#[test]
fn a_shaped_area_hands_on_to_the_areas_beneath_it() {
    let (mut scene, root, panel, button, plate) = panel_and_button();
    let layout = laid_out(&scene, root);
    let nodes = |scene: &Scene| -> Vec<NodeHandle> {
        layout
            .hit_candidates(scene, 5.0, 5.0, &|_| true)
            .unwrap()
            .into_iter()
            .map(|hit| hit.node)
            .collect()
    };
    // Hit by its box, the button is the only candidate.
    assert_eq!(nodes(&scene), [button]);
    assert_eq!(hit_shape(&scene, button), None);
    scene.set_hit_shape(button, Some(plate)).unwrap();
    assert_eq!(hit_shape(&scene, button), Some(plate));
    assert_eq!(nodes(&scene), [button, panel]);
    // `box` overrides the shape it names.
    scene.assign(button, "hit", "box").unwrap();
    assert_eq!(nodes(&scene), [button]);
    assert!(scene.assign(button, "hit", "round").is_err());
}

#[test]
fn shape_finds_the_area_s_own_field_and_the_relation_goes_with_its_nodes() {
    let (mut scene, root, _panel, button, plate) = panel_and_button();
    scene.assign(button, "hit", "shape").unwrap();
    let field = scene.parent(plate).unwrap().unwrap();
    assert_eq!(hit_shape(&scene, button), Some(field));
    scene.set_hit_shape(button, Some(plate)).unwrap();
    assert!(scene.is_hit_target(plate));
    assert!(scene.set_hit_shape(button, Some(root)).is_err());
    scene.remove(plate).unwrap();
    assert!(!scene.is_hit_target(plate));
    assert_eq!(scene.hit_shape(button), None);
    assert_eq!(hit_shape(&scene, button), Some(field));
}

#[test]
fn the_input_region_marks_the_boxes_of_shaped_areas() {
    let (mut scene, root, panel, button, plate) = panel_and_button();
    scene.set_hit_shape(button, Some(plate)).unwrap();
    let layout = laid_out(&scene, root);
    let boxes = layout.input_boxes(&scene).unwrap();
    let shaped: Vec<_> = boxes.iter().map(|each| each.shaped).collect();
    assert_eq!(shaped, [None, Some(button)]);
    assert_eq!(boxes[0].bounds, layout.geometry(panel).unwrap());
    // A write to the shape an area is hit by moves the input region.
    let before = scene.input_stamp(root).unwrap();
    scene.assign(plate, "radius", 6.0).unwrap();
    assert!(scene.input_stamp(root).unwrap() > before);
}
