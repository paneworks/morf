//! Noise, repetition and scanlines on a layer, drawn and held against their
//! CPU twins: a displaced or repeated layer is clickable where it is drawn.

use super::field_hard_tests::{SIZE, agrees, list};
use super::field_pass::FieldVariant;
use super::field_tests::{alpha_at, field_command, field_layer, read_frame};
use crate::*;
use crate::{EdgeMode, Modifiers, SdfLayer, Shape};

fn noisy(phase: f32) -> SdfLayer {
    let mut layer = field_layer(10.0, 10.0, 44.0, Shape::Circle);
    layer.modifiers = Modifiers {
        noise_amplitude: 4.0,
        noise_scale: 9.0,
        noise_phase: phase,
        ..Modifiers::default()
    };
    layer
}

fn blocks() -> SdfLayer {
    let mut layer = field_layer(7.0, 8.0, 50.0, Shape::Box);
    layer.bounds.height = 46.0;
    layer.radii = [1.5; 4];
    layer.modifiers = Modifiers {
        repeat_cell: 6.0,
        repeat_gap: 2.0,
        ..Modifiers::default()
    };
    layer
}

/// The same layers once more beside a polygon of no opacity, which sends
/// the field to the general pipeline.
fn general(layers: &[SdfLayer]) -> DrawList {
    let mut all = layers.to_vec();
    let mut absent = layers[0].clone();
    absent.shape = Shape::Polygon;
    absent.opacity = 0.0;
    all.push(absent);
    list(all, EdgeMode::Smooth, (0.0, 0.0))
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_noisy_layer_paints_where_its_cpu_twin_says() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    for phase in [0.0, 3.3, 255.5] {
        let layers = vec![noisy(phase)];
        let drawn = list(layers.clone(), EdgeMode::Smooth, (0.0, 0.0));
        assert_eq!(
            FieldVariant::for_command(&drawn.commands[0]),
            FieldVariant::AnalyticOpaque
        );
        let pixels = read_frame(&mut backend, &drawn, SIZE);
        agrees(&pixels, 2.0, &format!("noise at {phase}"), |point| {
            morf_paint::field::composed_distance(&layers, point)
        });
        assert_eq!(pixels, read_frame(&mut backend, &general(&layers), SIZE));
    }
    let still = read_frame(
        &mut backend,
        &list(vec![noisy(1.0)], EdgeMode::Smooth, (0.0, 0.0)),
        SIZE,
    );
    let moved = read_frame(
        &mut backend,
        &list(vec![noisy(1.5)], EdgeMode::Smooth, (0.0, 0.0)),
        SIZE,
    );
    assert_ne!(still, moved, "a new phase moves the edge");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_repeated_layer_paints_every_copy_where_it_is_clickable() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let mut noisy_blocks = blocks();
    noisy_blocks.modifiers.noise_amplitude = 1.0;
    noisy_blocks.modifiers.noise_scale = 5.0;
    for layer in [blocks(), noisy_blocks] {
        let layers = vec![layer];
        let drawn = list(layers.clone(), EdgeMode::Smooth, (0.0, 0.0));
        let pixels = read_frame(&mut backend, &drawn, SIZE);
        agrees(&pixels, 1.5, "repeat", |point| {
            morf_paint::field::composed_distance(&layers, point)
        });
        assert_eq!(pixels, read_frame(&mut backend, &general(&layers), SIZE));
    }
    // Six copies across, each a solid block with a clear gap after it.
    let pixels = read_frame(
        &mut backend,
        &list(vec![blocks()], EdgeMode::Hard, (0.0, 0.0)),
        SIZE,
    );
    let row: Vec<bool> = (0..SIZE)
        .map(|x| alpha_at(&pixels, SIZE, x, 11) > 0)
        .collect();
    let starts = row.windows(2).filter(|pair| !pair[0] && pair[1]).count();
    assert_eq!(starts, 6, "{row:?}");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn scanlines_take_coverage_from_every_other_band_of_rows() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let mut layer = field_layer(0.0, 0.0, 64.0, Shape::Box);
    layer.scanlines = [4.0, 1.0];
    let pixels = read_frame(
        &mut backend,
        &list(vec![layer.clone()], EdgeMode::Smooth, (0.0, 0.0)),
        SIZE,
    );
    for y in 4..60 {
        let dark = ((y as f32 + 0.5) / 4.0).fract() >= 0.5;
        assert_eq!(
            alpha_at(&pixels, SIZE, 32, y),
            if dark { 0 } else { 255 },
            "row {y}"
        );
    }
    layer.scanlines = [4.0, 0.5];
    let half = read_frame(
        &mut backend,
        &list(vec![layer], EdgeMode::Smooth, (0.0, 0.0)),
        SIZE,
    );
    let alpha = alpha_at(&half, SIZE, 32, 2);
    assert!((126..=129).contains(&alpha), "half strength left {alpha}");
}

#[test]
#[ignore = "requires a GPU adapter"]
pub(crate) fn a_grid_edge_steps_a_noisy_layer_cell_by_cell() {
    require_gpu!();
    let mut backend = pollster::block_on(WgpuBackend::new(SIZE, SIZE)).unwrap();
    let edge = EdgeMode::Grid(4.0);
    let layers = vec![noisy(7.0)];
    let pixels = read_frame(&mut backend, &list(layers.clone(), edge, (0.0, 0.0)), SIZE);
    for y in 0..SIZE {
        for x in 0..SIZE {
            let cell = alpha_at(&pixels, SIZE, x / 4 * 4, y / 4 * 4);
            assert_eq!(alpha_at(&pixels, SIZE, x, y), cell, "({x}, {y})");
        }
    }
    agrees(&pixels, 0.05, "grid noise", |point| {
        morf_paint::field::composed_distance(&layers, edge.snap(point, [0.0, 0.0]))
    });
}

#[test]
fn modified_layers_route_away_from_the_box_pipelines() {
    let mut scene = morf_scene::Scene::new();
    let node = scene.create(morf_scene::Element::Sdf);
    let variant = |layers: Vec<SdfLayer>| FieldVariant::for_command(&field_command(node, layers));
    let mut layer = field_layer(0.0, 0.0, 40.0, Shape::Box);
    assert_eq!(variant(vec![layer.clone()]), FieldVariant::OneBox);
    layer.scanlines = [2.0, 0.5];
    assert_eq!(variant(vec![layer.clone()]), FieldVariant::AnalyticOpaque);
    layer.scanlines = [0.0; 2];
    layer.modifiers.repeat_cell = 4.0;
    assert_eq!(variant(vec![layer.clone()]), FieldVariant::AnalyticOpaque);
    layer.opacity = 0.5;
    assert_eq!(variant(vec![layer.clone()]), FieldVariant::Analytic);
    layer.modifiers.repeat_cell = 0.0;
    layer.modifiers.noise_amplitude = 2.0;
    let plain = field_layer(20.0, 0.0, 40.0, Shape::Box);
    assert_eq!(variant(vec![plain, layer]), FieldVariant::Analytic);
}
