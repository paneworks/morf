//! A field's look packed for the shader: layer outlines, the traced outline
//! dashes and trim measure along, effects, and the reach they all add.

use morf_value::region::{BlendProfile, Modifiers, Operation, Shape};

use super::*;

fn layer(x: f64, y: f64, size: f64, shape: Shape) -> SdfLayer {
    SdfLayer {
        glyph: None,
        glyph_morph_to: None,
        svg_source: None,
        svg_source_morph_to: None,
        font_family: None,
        font_family_morph_to: None,
        run: None,
        fit_canvas: false,
        bounds: Geometry {
            x,
            y,
            width: size,
            height: size,
        },
        color: Color::rgba8(255, 255, 255, 255),
        shape,
        morph_to: shape,
        morph: 0.0,
        operation: Operation::Union,
        blend: 0.0,
        opacity: 1.0,
        rotation: 0.0,
        matrix: [1.0, 0.0, 0.0, 1.0],
        blend_group: 0,
        profile: BlendProfile::Quadratic,
        blend_steps: 3.0,
        corners: Default::default(),
        modifiers: Modifiers::default(),
        scanlines: [0.0; 2],
        stroke_color: Color::rgba8(0, 0, 0, 0),
        stroke_width: -1.0,
        radii: [0.0; 4],
        points: 5.0,
        inner_radius: 0.5,
        thickness: 6.0,
        angle: 90.0,
        custom: [0.0; 4],
    }
}

fn command(layers: Vec<SdfLayer>, look: Option<FieldLook>) -> DrawCommand {
    DrawCommand::Field {
        node: Scene::new().create(Element::Sdf),
        bounds: Geometry {
            x: 0.0,
            y: 0.0,
            width: 64.0,
            height: 64.0,
        },
        transform: Transform2D::IDENTITY,
        clip: None,
        fill_color: Color::rgba8(255, 255, 255, 255),
        stroke_color: Color::rgba8(255, 0, 0, 255),
        stroke_width: 2.0,
        stroke_alignment: BorderAlignment::Centred,
        softness: 0.0,
        edge: EdgeMode::Smooth,
        gradient: None,
        color_overlay: Color::rgba8(0, 0, 0, 0),
        shadow_color: Color::rgba8(0, 0, 0, 0),
        shadow_blur: 0.0,
        shadow_spread: 0.0,
        shadow_offset_x: 0.0,
        shadow_offset_y: 0.0,
        shadow_inner: false,
        shader: None,
        layers,
        look: look.map(Box::new),
    }
}

struct Packed {
    layers: Vec<SdfFieldLayer>,
    material: SdfFieldMaterial,
    outlines: Vec<[f32; 2]>,
}

/// The command packed on a doubled surface.
fn pack(command: &DrawCommand) -> Packed {
    let (mut layers, mut materials, mut outlines) = (Vec::new(), Vec::new(), Vec::new());
    SdfFieldInstance::from_command(
        command,
        240,
        &mut layers,
        &mut materials,
        &mut outlines,
        &mut morf_text::TextSystem::new(),
        &mut morf_vector::svg::SvgOutlines::new(),
    )
    .unwrap();
    Packed {
        layers,
        material: materials[0],
        outlines,
    }
}

fn trimmed(end: f32) -> FieldLook {
    FieldLook {
        trim: [0.0, end],
        ..FieldLook::default()
    }
}

/// Each traced loop's points, split where a loop closes.
fn loops(packed: &Packed) -> Vec<Vec<[f32; 2]>> {
    let mut all = vec![Vec::new()];
    for record in packed.outlines.chunks(2) {
        all.last_mut().unwrap().push(record[0]);
        if record[1][1] < 0.0 {
            all.push(Vec::new());
        }
    }
    all.pop();
    all
}

/// Twice the signed area: positive for a loop clockwise on screen.
fn turning(points: &[[f32; 2]]) -> f32 {
    points
        .windows(2)
        .map(|pair| pair[0][0] * pair[1][1] - pair[1][0] * pair[0][1])
        .sum()
}

#[test]
fn a_plain_field_packs_no_look_and_takes_the_field_s_outline() {
    let packed = pack(&command(vec![layer(10.0, 10.0, 40.0, Shape::Box)], None));
    let material = packed.material;
    assert_eq!(material.trace, [0.0; 4]);
    assert_eq!(material.stroke_gradient, Default::default());
    assert_eq!(material.glow_color[3], 0.0);
    assert_eq!(
        packed.layers[0].stroke,
        color_array(Color::rgba8(255, 0, 0, 255))
    );
    assert_eq!(
        packed.layers[0].pattern[3], 4.0,
        "the field's width, doubled"
    );
    assert!(packed.outlines.is_empty());
}

#[test]
fn a_layer_s_own_outline_is_packed_and_flagged() {
    let mut own = layer(30.0, 10.0, 20.0, Shape::Circle);
    own.stroke_color = Color::rgba8(0, 0, 255, 255);
    own.stroke_width = 5.0;
    let mut noisy = layer(0.0, 0.0, 20.0, Shape::Box);
    noisy.modifiers.noise_amplitude = 1.5;
    noisy.modifiers.repeat_gap = 2.0;
    noisy.scanlines = [3.0, 0.25];
    let packed = pack(&command(vec![noisy, own], None));
    assert_eq!(packed.material.trace[3], 1.0);
    assert_eq!(
        packed.layers[1].stroke,
        color_array(Color::rgba8(0, 0, 255, 255))
    );
    assert_eq!(packed.layers[1].pattern[3], 10.0);
    assert_eq!(packed.layers[0].modifiers[0], 3.0, "noise is a length");
    assert_eq!(packed.layers[0].pattern[..3], [4.0, 6.0, 0.25]);
}

#[test]
fn a_traced_circle_runs_clockwise_from_its_top_once_round() {
    let packed = pack(&command(
        vec![layer(10.0, 10.0, 40.0, Shape::Circle)],
        Some(trimmed(0.5)),
    ));
    let [first, points, total, _] = packed.material.trace;
    assert_eq!(first, 0.0);
    assert_eq!(points as usize * 2, packed.outlines.len());
    let round = std::f32::consts::TAU * 40.0;
    assert!(
        (total - round).abs() < round * 0.02,
        "{total} against {round}"
    );
    let traced = loops(&packed);
    assert_eq!(traced.len(), 1);
    let start = traced[0][0];
    assert!(
        (start[0] - 60.0).abs() < 0.01 && (start[1] - 20.0).abs() < 1.0,
        "{start:?}"
    );
    assert!(traced[0][1][0] > start[0], "clockwise");
    assert!(turning(&traced[0]) > 0.0);
    assert_eq!(packed.material.stroke_style, [0.0, 0.0, 0.0, 0.5]);
}

#[test]
fn a_ring_traces_its_outside_then_its_hole_the_other_way_round() {
    let look = FieldLook {
        dash: vec![3.0],
        dash_offset: 1.0,
        ..FieldLook::default()
    };
    let packed = pack(&command(
        vec![layer(10.0, 10.0, 40.0, Shape::Ring)],
        Some(look),
    ));
    let traced = loops(&packed);
    assert_eq!(traced.len(), 2);
    assert!(
        traced[0][0][1] < traced[1][0][1],
        "the outside starts higher"
    );
    assert!(turning(&traced[0]) > 0.0 && turning(&traced[1]) < 0.0);
    // An odd list is repeated once, and every length doubles.
    assert_eq!(packed.material.dashes[0], [6.0, 6.0, 0.0, 0.0]);
    assert_eq!(packed.material.stroke_style[..2], [2.0, 2.0]);
}

#[test]
fn the_same_layers_trace_the_same_outline() {
    let field = command(
        vec![layer(10.0, 10.0, 40.0, Shape::Hexagon)],
        Some(trimmed(0.3)),
    );
    let once = pack(&field);
    let again = pack(&field);
    assert_eq!(once.outlines, again.outlines);
    assert_eq!(once.material.trace, again.material.trace);
}

#[test]
fn glow_and_an_outside_outline_widen_the_field() {
    let plain = command(vec![layer(10.0, 10.0, 40.0, Shape::Box)], None).bounds();
    let glowing = FieldLook {
        glow: Glow {
            color: Color::rgba8(255, 0, 0, 255),
            radius: 10.0,
            falloff: 1.0,
        },
        ..FieldLook::default()
    };
    let lit = command(vec![layer(10.0, 10.0, 40.0, Shape::Box)], Some(glowing)).bounds();
    assert_eq!(lit.x, plain.x - 10.0);
    assert_eq!(lit.width, plain.width + 20.0);
    let mut outside = command(vec![layer(10.0, 10.0, 40.0, Shape::Box)], None);
    if let DrawCommand::Field {
        stroke_alignment, ..
    } = &mut outside
    {
        *stroke_alignment = BorderAlignment::Outside;
    }
    assert_eq!(outside.bounds().x, 8.0, "the whole width outside");
}

#[test]
fn moving_a_layer_under_dashes_damages_the_whole_field() {
    let moved = |look: Option<FieldLook>| {
        let before = command(
            vec![
                layer(0.0, 0.0, 20.0, Shape::Box),
                layer(40.0, 40.0, 10.0, Shape::Circle),
            ],
            look.clone(),
        );
        let after = command(
            vec![
                layer(0.0, 0.0, 20.0, Shape::Box),
                layer(42.0, 40.0, 10.0, Shape::Circle),
            ],
            look,
        );
        after.field_layers_changed(&before)
    };
    assert!(moved(None).is_some());
    let inner = FieldLook {
        inner_shadow: InnerShadow {
            color: Color::rgba8(0, 0, 0, 255),
            blur: 2.0,
            spread: 0.0,
            offset: [0.0, 6.0],
        },
        ..FieldLook::default()
    };
    let shadowed = moved(Some(inner)).unwrap();
    let plain = moved(None).unwrap();
    assert!(
        shadowed[0].width > plain[0].width,
        "an inner shadow reaches further in"
    );
    assert!(moved(Some(trimmed(0.5))).is_none());
}

#[test]
fn a_scene_names_the_look_and_the_layer_modifiers_it_draws() {
    let (mut scene, root, _) = super::fields::field_scene(&[(
        Element::SdfShape,
        &[
            ("width", Value::Number(40.0)),
            ("height", Value::Number(40.0)),
            ("noise_amplitude", Value::Number(2.0)),
            ("noise_speed", Value::Number(3.0)),
            ("jitter_amplitude", Value::Number(4.0)),
            ("jitter_rate", Value::Number(10.0)),
            ("stroke_width", Value::Number(5.0)),
            ("repeat_cell", Value::Number(6.0)),
            ("scanline_period", Value::Number(3.0)),
        ],
    )]);
    let size = morf_layout::Size {
        width: 200.0,
        height: 200.0,
    };
    let field = |scene: &Scene| {
        let layout = Layout::compute(scene, root, size, &mut NoText).unwrap();
        let list = DrawList::from_scene(scene, &layout).unwrap();
        let command = list
            .commands
            .into_iter()
            .find(|command| matches!(command, DrawCommand::Field { .. }))
            .unwrap();
        let shape = scene.children(root).unwrap()[0];
        (command, layout.geometry(shape).unwrap())
    };
    let (plain, _) = field(&scene);
    assert!(matches!(plain, DrawCommand::Field { look: None, .. }));
    scene.assign(root, "glow_color", "#ff0000ff").unwrap();
    scene.assign(root, "glow_radius", 6.0).unwrap();
    scene.assign(root, "stroke_trim_end", 0.5).unwrap();
    scene
        .tick_animations(std::time::Duration::from_millis(500))
        .unwrap();
    let (command, placed) = field(&scene);
    let DrawCommand::Field { look, layers, .. } = command else {
        unreachable!()
    };
    let look = look.expect("a look");
    assert_eq!((look.glow.radius, look.trim), (6.0, [0.0, 0.5]));
    let layer = &layers[0];
    assert_eq!(
        layer.modifiers.noise_phase,
        morf_value::region::noise_phase(scene.clock(), 3.0)
    );
    assert_eq!(
        (layer.modifiers.repeat_cell, layer.scanlines[0]),
        (6.0, 3.0)
    );
    assert_eq!(layer.stroke_width, 5.0);
    let moved = [layer.bounds.x - placed.x, layer.bounds.y - placed.y];
    assert!(moved.iter().all(|offset| offset.abs() <= 4.0), "{moved:?}");
    assert!(moved != [0.0, 0.0], "the jitter moved it");
}
