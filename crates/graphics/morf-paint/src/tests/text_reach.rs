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
    for (x, y) in [(139, 79), (100, 50), (49, 39), (10, 10)] {
        assert!(
            damage.iter().any(|rect| {
                (rect.x..rect.x + rect.width).contains(&x)
                    && (rect.y..rect.y + rect.height).contains(&y)
            }),
            "{x},{y} is not repainted: {damage:?}"
        );
    }
}
