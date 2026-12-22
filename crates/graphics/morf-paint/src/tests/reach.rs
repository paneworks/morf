use super::*;

/// Measures every run at 40 by 30, whatever box it is given.
struct WideText;

impl TextMeasurer for WideText {
    fn measure(
        &mut self,
        _node: NodeHandle,
        _text: &str,
        _family: &str,
        _size: f64,
        _options: morf_layout::TextOptions,
    ) -> Size {
        Size {
            width: 40.0,
            height: 30.0,
        }
    }
}

/// A run larger than its box is drawn past it, so moving one repaints all it
/// covered: an icon a skin draws larger than its box left its edge behind.
#[test]
fn a_run_past_its_box_is_repainted_whole_when_it_moves() {
    let mut scene = Scene::new();
    let root = scene.create(Element::Item);
    let icon = scene.create(Element::Text);
    scene.assign(root, "width", 200.0).unwrap();
    scene.assign(root, "height", 100.0).unwrap();
    for (property, value) in [("x", 100.0), ("y", 50.0), ("width", 20.0), ("height", 20.0)] {
        scene.assign(icon, property, value).unwrap();
    }
    scene.assign(icon, "text", "hand").unwrap();
    scene.assign(icon, "font_size", 20.0).unwrap();
    scene.reparent(icon, Some(root)).unwrap();
    let laid = |scene: &Scene| {
        let size = Size {
            width: 200.0,
            height: 100.0,
        };
        Layout::compute(scene, root, size, &mut WideText).unwrap()
    };
    let mut engine = RenderEngine::new(RecordingBackend::default());
    let layout = laid(&scene);
    engine.render(&scene, &layout, 120, |_| {}).unwrap();
    scene.assign(icon, "x", 10.0).unwrap();
    scene.assign(icon, "y", 10.0).unwrap();
    let layout = laid(&scene);
    let damage = engine.render(&scene, &layout, 120, |_| {}).unwrap();
    // The last pixels of the run where it was and where it is, and the one its
    // edges fade over beside it.
    for (x, y) in [(139, 79), (99, 50), (49, 39), (9, 10)] {
        assert!(
            damage.iter().any(|rect| {
                (rect.x..rect.x + rect.width).contains(&x)
                    && (rect.y..rect.y + rect.height).contains(&y)
            }),
            "{x},{y} is not repainted: {damage:?}"
        );
    }
}

/// A surface's shadow moves with it: a dialog settling left its shadow drawn
/// only as far as the dialog itself had been.
#[test]
fn a_moved_field_repaints_its_shadow() {
    let mut scene = Scene::new();
    let root = scene.create(Element::Item);
    let card = scene.create(Element::Sdf);
    let shape = scene.create(Element::SdfShape);
    scene.assign(root, "width", 300.0).unwrap();
    scene.assign(root, "height", 200.0).unwrap();
    for node in [card, shape] {
        scene.assign(node, "width", 60.0).unwrap();
        scene.assign(node, "height", 40.0).unwrap();
    }
    for (property, value) in [
        ("x", 40.0),
        ("y", 40.0),
        ("shadow_blur", 14.0),
        ("shadow_spread", 5.0),
        ("shadow_offset_y", 2.0),
    ] {
        scene.assign(card, property, value).unwrap();
    }
    scene.assign(card, "shadow_color", "#00000080").unwrap();
    scene.reparent(shape, Some(card)).unwrap();
    scene.reparent(card, Some(root)).unwrap();
    let laid = |scene: &Scene| {
        let size = Size {
            width: 300.0,
            height: 200.0,
        };
        Layout::compute(scene, root, size, &mut NoText).unwrap()
    };
    let mut engine = RenderEngine::new(RecordingBackend::default());
    engine.render(&scene, &laid(&scene), 120, |_| {}).unwrap();
    scene.assign(card, "x", 41.0).unwrap();
    let damage = engine.render(&scene, &laid(&scene), 120, |_| {}).unwrap();
    // The blur and spread past the box on every side, and the offset below.
    for (x, y) in [(22, 60), (118, 60), (70, 24), (70, 99)] {
        assert!(
            damage.iter().any(|rect| {
                (rect.x..rect.x + rect.width).contains(&x)
                    && (rect.y..rect.y + rect.height).contains(&y)
            }),
            "{x},{y} is not repainted: {damage:?}"
        );
    }
}
