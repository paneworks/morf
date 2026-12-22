//! Corner kinds, seams and edges read off the scene and packed for the shader.

use morf_value::region::{BlendProfile, Corner, Corners, EdgeMode};

use super::fields::field_scene;
use super::*;

fn text(value: &str) -> Value {
    Value::String(value.into())
}

#[test]
fn layers_read_their_corners_and_seams_and_the_field_its_edge() {
    let (mut scene, root, _) = field_scene(&[
        (
            Element::Rect,
            &[
                ("width", Value::Number(40.0)),
                ("height", Value::Number(40.0)),
                ("corner", text("chamfer")),
            ],
        ),
        (
            Element::SdfShape,
            &[
                ("shape", text("box")),
                ("x", Value::Number(60.0)),
                ("width", Value::Number(80.0)),
                ("height", Value::Number(60.0)),
                ("operation", text("smooth_union")),
                ("blend", Value::Number(8.0)),
                (
                    "radius",
                    Value::List(vec![
                        Value::Number(8.0),
                        Value::Number(0.0),
                        Value::Number(6.0),
                        Value::Number(0.0),
                    ]),
                ),
                (
                    "corner",
                    Value::List(vec![
                        text("notch"),
                        text("round"),
                        text("steps"),
                        text("square"),
                    ]),
                ),
                ("corner_steps", Value::Number(2.5)),
                ("corner_mix", Value::Number(0.5)),
                ("blend_profile", text("groove")),
            ],
        ),
        (
            Element::SdfShape,
            &[
                ("shape", text("box")),
                ("width", Value::Number(30.0)),
                ("height", Value::Number(30.0)),
                ("operation", text("smooth_union")),
                ("blend", Value::Number(8.0)),
            ],
        ),
    ]);
    scene.assign(root, "blend_profile", text("stairs")).unwrap();
    scene.assign(root, "blend_steps", 4.0).unwrap();
    scene.assign(root, "edge", text("grid")).unwrap();
    scene.assign(root, "edge_grid", 3.0).unwrap();
    let layout = Layout::compute(
        &scene,
        root,
        Size {
            width: 200.0,
            height: 200.0,
        },
        &mut NoText,
    )
    .unwrap();
    let list = DrawList::from_scene(&scene, &layout).unwrap();
    let command = list
        .commands
        .iter()
        .find(|command| matches!(command, DrawCommand::Field { .. }))
        .unwrap();
    let DrawCommand::Field { edge, layers, .. } = command else {
        unreachable!()
    };
    assert_eq!(*edge, EdgeMode::Grid(3.0));
    assert_eq!(layers[0].corners.kinds, [Corner::Chamfer; 4]);
    assert_eq!(layers[0].profile, BlendProfile::Stairs);
    assert_eq!(
        layers[1].corners,
        Corners {
            kinds: [Corner::Notch, Corner::Round, Corner::Steps, Corner::Square],
            steps: 2.5,
            mix: 0.5,
        }
    );
    assert_eq!(layers[1].radii, [8.0, 0.0, 6.0, 0.0]);
    assert_eq!(
        (layers[1].profile, layers[1].blend_steps),
        (BlendProfile::Groove, 4.0)
    );
    assert_eq!(layers[2].corners, Corners::default());
    assert_eq!(layers[2].profile, BlendProfile::Stairs);

    let mut packed = Vec::new();
    let mut materials = Vec::new();
    SdfFieldInstance::from_command(
        command,
        240,
        &mut packed,
        &mut materials,
        &mut Vec::new(),
        &mut morf_text::TextSystem::new(),
        &mut morf_vector::svg::SvgOutlines::new(),
    )
    .unwrap();
    assert_eq!(
        packed[1].corners,
        [(2 | 4 << 6 | 3 << 9) as f32, 2.5, 0.5, 4.0]
    );
    assert_eq!(packed[2].corners, [0.0, 3.0, 1.0, 4.0]);
    // Not antialiased, and the grid in physical pixels.
    assert_eq!(materials[0].border[1], 0.0);
    assert_eq!(materials[0].border[3], 6.0);
}

#[test]
fn a_field_left_alone_packs_as_it_always_did() {
    let (scene, _, layout) = field_scene(&[(Element::SdfShape, &[("shape", text("box"))])]);
    let list = DrawList::from_scene(&scene, &layout).unwrap();
    let mut packed = Vec::new();
    let mut materials = Vec::new();
    SdfFieldInstance::from_command(
        &list.commands[0],
        120,
        &mut packed,
        &mut materials,
        &mut Vec::new(),
        &mut morf_text::TextSystem::new(),
        &mut morf_vector::svg::SvgOutlines::new(),
    )
    .unwrap();
    assert_eq!(packed[0].corners, [0.0, 3.0, 1.0, 3.0]);
    assert_eq!(materials[0].border[1], 1.0);
    assert_eq!(materials[0].border[3], 0.0);
}

#[test]
fn a_pixel_edge_cuts_steps_no_deeper_than_a_quarter_of_the_side() {
    let cut = |corner: &str, side: f64| {
        let (mut scene, root, _) = field_scene(&[(
            Element::SdfShape,
            &[
                ("shape", text("box")),
                ("width", Value::Number(60.0)),
                ("height", Value::Number(side)),
                ("radius", Value::Number(9.0)),
                ("corner", text(corner)),
            ],
        )]);
        scene.assign(root, "edge", text("pixel")).unwrap();
        scene.assign(root, "edge_grid", 2.0).unwrap();
        let size = Size {
            width: 200.0,
            height: 200.0,
        };
        let layout = Layout::compute(&scene, root, size, &mut NoText).unwrap();
        let list = DrawList::from_scene(&scene, &layout).unwrap();
        list.commands
            .iter()
            .find_map(|command| match command {
                DrawCommand::Field { layers, .. } => Some(layers[0].radii[0]),
                _ => None,
            })
            .unwrap()
    };
    assert_eq!(cut("steps", 60.0), 10.0);
    assert_eq!(cut("steps", 33.0), 8.0);
    assert_eq!(cut("steps", 10.0), 2.0);
    assert_eq!(cut("steps", 6.0), 0.0);
    assert_eq!(cut("round", 10.0), 10.0);
}
