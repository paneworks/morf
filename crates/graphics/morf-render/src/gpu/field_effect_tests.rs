//! Effects a field's distance gives: an inner shadow, a glow and a rim
//! light, stacked with the drop shadow and stepped by a grid edge.

use morf_scene::Color;

use super::field_hard_tests::{SIZE, list};
use super::field_outline_tests::rgba;
use super::field_tests::{alpha_at, field_layer, read_frame};
use crate::*;
use crate::{EdgeMode, FieldLook, Glow, InnerShadow, Rim, SdfLayer, Shape};

const BLACK: Color = Color::rgba8(0, 0, 0, 255);
const WHITE: Color = Color::rgba8(255, 255, 255, 255);

fn looked(layers: Vec<SdfLayer>, edge: EdgeMode, look: FieldLook) -> DrawList {
    let mut drawn = list(layers, edge, (0.0, 0.0));
    if let DrawCommand::Field { look: slot, .. } = &mut drawn.commands[0] {
        *slot = Some(Box::new(look));
    }
    drawn
}

fn card() -> SdfLayer {
    field_layer(16.0, 16.0, 32.0, Shape::Box)
}

fn inner() -> InnerShadow {
    InnerShadow {
        color: BLACK,
        blur: 1.0,
        spread: 0.0,
        offset: [0.0, 4.0],
    }
}

fn glow() -> Glow {
    Glow {
        color: Color::rgba8(255, 0, 0, 255),
        radius: 10.0,
        falloff: 1.0,
    }
}

fn rim() -> Rim {
    Rim {
        color: WHITE,
        angle: 0.0,
        width: 3.0,
    }
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn an_inner_shadow_darkens_the_edge_it_is_cast_from() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let look = FieldLook {
        inner_shadow: inner(),
        ..FieldLook::default()
    };
    let pixels = read_frame(
        &mut backend,
        &looked(vec![card()], EdgeMode::Smooth, look),
        SIZE,
    );
    assert_eq!(rgba(&pixels, 32, 17), [0, 0, 0, 255], "under the top edge");
    assert_eq!(
        rgba(&pixels, 32, 46),
        [255, 255, 255, 255],
        "above the bottom edge"
    );
    assert_eq!(rgba(&pixels, 32, 32), [255, 255, 255, 255], "the middle");
    assert_eq!(alpha_at(&pixels, SIZE, 32, 12), 0, "nothing outside");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_glow_shines_past_the_edge_and_fades_over_its_radius() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let look = FieldLook {
        glow: glow(),
        ..FieldLook::default()
    };
    let pixels = read_frame(
        &mut backend,
        &looked(vec![card()], EdgeMode::Smooth, look),
        SIZE,
    );
    let near = alpha_at(&pixels, SIZE, 50, 32);
    let far = alpha_at(&pixels, SIZE, 55, 32);
    assert!(near > far && far > 0, "{near} then {far}");
    assert_eq!(alpha_at(&pixels, SIZE, 60, 32), 0, "past the radius");
    assert_eq!(
        rgba(&pixels, 32, 32),
        [255, 255, 255, 255],
        "under the surface"
    );
    let [red, green, ..] = rgba(&pixels, 52, 32);
    assert!(red > 0 && green == 0);
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_rim_lights_only_the_edge_facing_the_light() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let mut dark = card();
    dark.color = BLACK;
    let look = FieldLook {
        rim: rim(),
        ..FieldLook::default()
    };
    let pixels = read_frame(
        &mut backend,
        &looked(vec![dark.clone()], EdgeMode::Hard, look),
        SIZE,
    );
    assert_eq!(rgba(&pixels, 32, 17), [255, 255, 255, 255], "the lit top");
    assert_eq!(
        rgba(&pixels, 32, 46),
        [0, 0, 0, 255],
        "the bottom, turned away"
    );
    assert_eq!(rgba(&pixels, 32, 24), [0, 0, 0, 255], "deeper than the rim");
    let side = FieldLook {
        rim: Rim {
            angle: 90.0,
            ..rim()
        },
        ..FieldLook::default()
    };
    let pixels = read_frame(
        &mut backend,
        &looked(vec![dark], EdgeMode::Hard, side),
        SIZE,
    );
    assert_eq!(
        rgba(&pixels, 46, 32),
        [255, 255, 255, 255],
        "lit from the right"
    );
    assert_eq!(rgba(&pixels, 32, 17), [0, 0, 0, 255]);
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn effects_stack_with_the_drop_shadow() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let look = FieldLook {
        inner_shadow: inner(),
        glow: glow(),
        rim: Rim {
            angle: 180.0,
            ..rim()
        },
        ..FieldLook::default()
    };
    let mut drawn = looked(vec![card()], EdgeMode::Smooth, look);
    if let DrawCommand::Field {
        shadow_color,
        shadow_offset_x,
        ..
    } = &mut drawn.commands[0]
    {
        *shadow_color = Color::rgba8(0, 0, 255, 255);
        *shadow_offset_x = -8.0;
    }
    let pixels = read_frame(&mut backend, &drawn, SIZE);
    assert_eq!(rgba(&pixels, 32, 17), [0, 0, 0, 255], "inner shadow");
    assert_eq!(
        rgba(&pixels, 32, 46),
        [255, 255, 255, 255],
        "rim from below"
    );
    let [red, _, blue, _] = rgba(&pixels, 12, 32);
    assert!(blue > 200 && red < 60, "the drop shadow over the glow");
    let [red, _, blue, _] = rgba(&pixels, 51, 32);
    assert!(red > 0 && blue == 0, "the glow alone");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_grid_edge_steps_every_effect_cell_by_cell() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let look = FieldLook {
        inner_shadow: inner(),
        glow: glow(),
        rim: rim(),
        ..FieldLook::default()
    };
    let mut drawn = looked(vec![card()], EdgeMode::Grid(4.0), look);
    if let DrawCommand::Field {
        shadow_color,
        shadow_blur,
        shadow_offset_y,
        ..
    } = &mut drawn.commands[0]
    {
        *shadow_color = Color::rgba8(0, 0, 0, 128);
        *shadow_blur = 6.0;
        *shadow_offset_y = 6.0;
    }
    let pixels = read_frame(&mut backend, &drawn, SIZE);
    for y in 0..SIZE {
        for x in 0..SIZE {
            assert_eq!(
                rgba(&pixels, x, y),
                rgba(&pixels, x / 4 * 4, y / 4 * 4),
                "({x}, {y})"
            );
        }
    }
    let shades: std::collections::BTreeSet<[u8; 4]> = pixels
        .chunks(4)
        .map(|pixel| [pixel[0], pixel[1], pixel[2], pixel[3]])
        .collect();
    assert!(
        shades.len() > 6,
        "the effects still shade: {}",
        shades.len()
    );
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_fading_layer_fades_its_share_of_the_glow() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let look = FieldLook {
        glow: glow(),
        ..FieldLook::default()
    };
    let left = field_layer(4.0, 20.0, 20.0, Shape::Box);
    let mut right = field_layer(40.0, 20.0, 20.0, Shape::Circle);
    let whole = read_frame(
        &mut backend,
        &looked(
            vec![left.clone(), right.clone()],
            EdgeMode::Smooth,
            look.clone(),
        ),
        SIZE,
    );
    right.opacity = 0.5;
    let half = read_frame(
        &mut backend,
        &looked(vec![left, right], EdgeMode::Smooth, look),
        SIZE,
    );
    let (full, faded) = (
        alpha_at(&whole, SIZE, 50, 43),
        alpha_at(&half, SIZE, 50, 43),
    );
    assert!(faded > 0 && faded < full, "{faded} of {full}");
    assert_eq!(
        alpha_at(&whole, SIZE, 14, 43),
        alpha_at(&half, SIZE, 14, 43)
    );
}
