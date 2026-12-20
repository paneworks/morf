//! Outlines of a composed field: each layer's own, a gradient along them,
//! and dashes and trim measured along the traced outline.

use morf_scene::{Color, ColorSpace, Gradient, GradientKind, GradientStop};

use super::field_hard_tests::{SIZE, list};
use super::field_pass::FieldVariant;
use super::field_tests::{alpha_at, field_layer, read_frame};
use crate::*;
use crate::{EdgeMode, FieldLook, SdfLayer, Shape};

const RED: Color = Color::rgba8(255, 0, 0, 255);
const BLUE: Color = Color::rgba8(0, 0, 255, 255);

/// The layers outlined by `width` logical pixels of red, centred on the edge,
/// with no fill and the look given.
pub(super) fn outlined(
    layers: Vec<SdfLayer>,
    width: f64,
    edge: EdgeMode,
    look: Option<FieldLook>,
) -> DrawList {
    let clear = layers
        .into_iter()
        .map(|layer| SdfLayer {
            color: Color::rgba8(0, 0, 0, 0),
            ..layer
        })
        .collect();
    let mut drawn = list(clear, edge, (0.0, 0.0));
    if let DrawCommand::Field {
        stroke_color,
        stroke_width,
        fill_color,
        look: slot,
        ..
    } = &mut drawn.commands[0]
    {
        *stroke_color = RED;
        *stroke_width = width;
        *fill_color = Color::rgba8(0, 0, 0, 0);
        *slot = look.map(Box::new);
    }
    drawn
}

pub(super) fn rgba(pixels: &[u8], x: u32, y: u32) -> [u8; 4] {
    let index = ((y * SIZE + x) * 4) as usize;
    [
        pixels[index],
        pixels[index + 1],
        pixels[index + 2],
        pixels[index + 3],
    ]
}

fn ring() -> SdfLayer {
    let mut layer = field_layer(8.0, 8.0, 48.0, Shape::Circle);
    layer.color = Color::rgba8(0, 0, 0, 0);
    layer
}

fn square() -> SdfLayer {
    field_layer(12.0, 12.0, 40.0, Shape::Box)
}

fn trimmed(start: f32, end: f32) -> FieldLook {
    FieldLook {
        trim: [start, end],
        ..FieldLook::default()
    }
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_plain_look_and_a_layer_outline_like_the_fields_change_nothing() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let layers = vec![square(), ring()];
    let plain = read_frame(
        &mut backend,
        &outlined(layers.clone(), 4.0, EdgeMode::Smooth, None),
        SIZE,
    );
    let defaulted = outlined(
        layers.clone(),
        4.0,
        EdgeMode::Smooth,
        Some(FieldLook::default()),
    );
    assert_eq!(plain, read_frame(&mut backend, &defaulted, SIZE));
    let mut same = layers;
    for layer in &mut same {
        layer.stroke_color = RED;
        layer.stroke_width = 4.0;
    }
    let echoed = read_frame(
        &mut backend,
        &outlined(same, 4.0, EdgeMode::Smooth, None),
        SIZE,
    );
    let off = plain
        .iter()
        .zip(&echoed)
        .map(|(a, b)| a.abs_diff(*b))
        .max()
        .unwrap();
    assert!(
        off <= 1,
        "an outline like the field's moved a pixel by {off}"
    );
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_layer_outline_overrides_the_field_s_where_it_is_the_surface() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let left = field_layer(4.0, 16.0, 24.0, Shape::Box);
    let mut right = field_layer(36.0, 16.0, 24.0, Shape::Box);
    right.stroke_color = BLUE;
    right.stroke_width = 8.0;
    let drawn = outlined(vec![left, right], 2.0, EdgeMode::Hard, None);
    assert_eq!(
        FieldVariant::for_command(&drawn.commands[0]),
        FieldVariant::AnalyticOpaque
    );
    let pixels = read_frame(&mut backend, &drawn, SIZE);
    assert_eq!(
        rgba(&pixels, 16, 16),
        [255, 0, 0, 255],
        "the field's outline"
    );
    assert_eq!(rgba(&pixels, 48, 16), [0, 0, 255, 255], "the layer's own");
    // Eight wide centred reaches four in; two wide reaches one.
    assert_eq!(alpha_at(&pixels, SIZE, 48, 19), 255);
    assert_eq!(alpha_at(&pixels, SIZE, 16, 19), 0);
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_stroke_gradient_paints_the_outline_and_not_the_fill() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let gradient = Gradient {
        kind: GradientKind::Linear,
        angle: 90.0,
        at: [0.5, 0.5],
        radius: None,
        stops: vec![
            GradientStop {
                color: RED,
                position: 0.0,
            },
            GradientStop {
                color: BLUE,
                position: 1.0,
            },
        ],
        space: ColorSpace::Srgb,
    };
    let look = FieldLook {
        stroke_gradient: Some(gradient),
        ..FieldLook::default()
    };
    let mut drawn = outlined(vec![square()], 4.0, EdgeMode::Hard, Some(look));
    if let DrawCommand::Field { layers, .. } = &mut drawn.commands[0] {
        layers[0].color = Color::rgba8(255, 255, 255, 255);
    }
    let pixels = read_frame(&mut backend, &drawn, SIZE);
    let [lr, _, lb, la] = rgba(&pixels, 12, 32);
    let [rr, _, rb, ra] = rgba(&pixels, 51, 32);
    assert_eq!((la, ra), (255, 255));
    assert!(lr > 200 && lb < 60, "left edge {lr} {lb}");
    assert!(rb > 200 && rr < 60, "right edge {rr} {rb}");
    assert_eq!(rgba(&pixels, 32, 32), [255, 255, 255, 255], "the fill");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn trim_draws_the_outline_in_clockwise_from_the_top() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let at = |pixels: &[u8], degrees: f32| {
        let (sin, cos) = degrees.to_radians().sin_cos();
        let (x, y) = (32.0 + 24.0 * sin, 32.0 - 24.0 * cos);
        alpha_at(pixels, SIZE, x as u32, y as u32)
    };
    let quarter = outlined(
        vec![ring()],
        4.0,
        EdgeMode::Smooth,
        Some(trimmed(0.0, 0.25)),
    );
    assert_eq!(
        FieldVariant::for_command(&quarter.commands[0]),
        FieldVariant::General
    );
    let pixels = read_frame(&mut backend, &quarter, SIZE);
    assert!(
        at(&pixels, 10.0) > 200 && at(&pixels, 80.0) > 200,
        "the first quarter"
    );
    for degrees in [110.0, 180.0, 270.0, 350.0] {
        assert_eq!(at(&pixels, degrees), 0, "trimmed away at {degrees}");
    }
    let rest = read_frame(
        &mut backend,
        &outlined(vec![ring()], 4.0, EdgeMode::Smooth, Some(trimmed(0.5, 1.0))),
        SIZE,
    );
    assert_eq!(at(&rest, 90.0), 0);
    assert!(at(&rest, 200.0) > 200 && at(&rest, 340.0) > 200);
    let whole = read_frame(
        &mut backend,
        &outlined(vec![ring()], 4.0, EdgeMode::Smooth, Some(trimmed(0.0, 1.0))),
        SIZE,
    );
    let none = read_frame(
        &mut backend,
        &outlined(vec![ring()], 4.0, EdgeMode::Smooth, None),
        SIZE,
    );
    assert_eq!(whole, none);
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn dashes_alternate_along_the_outline_from_its_start() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let dashed = |offset: f32, edge: EdgeMode| {
        let look = FieldLook {
            dash: vec![8.0, 8.0],
            dash_offset: offset,
            ..FieldLook::default()
        };
        outlined(vec![square()], 4.0, edge, Some(look))
    };
    // Along the top edge from its middle: a dash, a gap, a dash.
    let pixels = read_frame(&mut backend, &dashed(0.0, EdgeMode::Smooth), SIZE);
    assert!(alpha_at(&pixels, SIZE, 36, 12) > 240);
    assert_eq!(alpha_at(&pixels, SIZE, 44, 12), 0);
    assert!(alpha_at(&pixels, SIZE, 50, 12) > 240);
    let shifted = read_frame(&mut backend, &dashed(8.0, EdgeMode::Smooth), SIZE);
    assert_eq!(alpha_at(&shifted, SIZE, 36, 12), 0);
    assert!(alpha_at(&shifted, SIZE, 44, 12) > 240);
    // A hard edge ends each dash on a pixel boundary.
    let hard = read_frame(&mut backend, &dashed(0.0, EdgeMode::Hard), SIZE);
    assert!(hard.chunks(4).all(|pixel| pixel[3] == 0 || pixel[3] == 255));
    assert!(hard.chunks(4).filter(|pixel| pixel[3] == 255).count() > 200);
}

#[test]
fn looks_and_own_outlines_route_to_pipelines_that_draw_them() {
    let route = |layers: Vec<SdfLayer>, look: Option<FieldLook>| {
        FieldVariant::for_command(&outlined(layers, 2.0, EdgeMode::Smooth, look).commands[0])
    };
    assert_eq!(route(vec![square()], None), FieldVariant::OneBox);
    let mut own = square();
    own.stroke_width = 3.0;
    assert_eq!(route(vec![own], None), FieldVariant::AnalyticOpaque);
    assert_eq!(
        route(vec![square()], Some(trimmed(0.1, 1.0))),
        FieldVariant::General
    );
    let mut fading = square();
    fading.opacity = 0.5;
    let glowing = FieldLook {
        glow: crate::Glow {
            color: RED,
            radius: 4.0,
            falloff: 1.0,
        },
        ..FieldLook::default()
    };
    assert_eq!(
        route(vec![square(), fading.clone()], None),
        FieldVariant::BoxesUniform
    );
    assert_eq!(
        route(vec![square(), fading], Some(glowing)),
        FieldVariant::Boxes
    );
}
