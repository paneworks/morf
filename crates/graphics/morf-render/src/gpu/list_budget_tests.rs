//! A list of 200 rows, each one field of a plate, a state layer and a focus
//! ring: how many draws and pipeline changes it takes, and how long a frame of
//! it takes on the GPU.

use std::time::{Duration, Instant};

use morf_layout::Geometry;
use morf_scene::Color;

use super::field_tests::{field_command, field_layer};
use crate::{DamageRect, DrawCommand, DrawList, RenderBackend, Shape};

const ROWS: usize = 200;
const COLUMNS: usize = 5;
const ROW_WIDTH: f64 = 200.0;
const ROW_HEIGHT: f64 = 44.0;
const PITCH: f64 = 48.0;
const WIDTH: u32 = 1000;
const HEIGHT: u32 = 1920;

/// The most draws the list may take: the clear, one per pipeline its rows
/// and avatars need, and one more for each run an overlap splits.
const DRAW_LIMIT: u32 = 8;
/// The longest a whole frame of the list may take on a GPU, its work
/// included. On a renderer that draws on the processor the time is only
/// reported.
const FRAME_BUDGET: Duration = Duration::from_millis(16);

/// One row: a plate, a hover or press layer at `state`, and a focus ring at
/// `focus`.
fn row(scene: &mut morf_scene::Scene, index: usize, state: f32, focus: f32) -> DrawCommand {
    let node = scene.create(morf_scene::Element::Sdf);
    let x = (index % COLUMNS) as f64 * ROW_WIDTH + 4.0;
    let y = (index / COLUMNS) as f64 * PITCH + 4.0;
    let (width, height) = (ROW_WIDTH - 8.0, ROW_HEIGHT);
    let placed = |inset: f64, shape| {
        let mut layer = field_layer(x + inset, y + inset, 0.0, shape);
        layer.bounds.width = width - 2.0 * inset;
        layer.bounds.height = height - 2.0 * inset;
        layer.radii = [8.0 - inset as f32; 4];
        layer
    };
    let mut plate = placed(0.0, Shape::Box);
    plate.color = Color::rgba8(36, 36, 44, 255);
    let mut tint = placed(0.0, Shape::Box);
    tint.color = Color::rgba8(255, 255, 255, 24);
    tint.opacity = state;
    let mut ring = placed(-3.0, Shape::Box);
    ring.color = Color::rgba8(0, 0, 0, 0);
    ring.stroke_color = Color::rgba8(120, 170, 255, 255);
    ring.stroke_width = 2.0;
    ring.opacity = focus;
    let mut command = field_command(node, vec![plate, tint, ring]);
    if let DrawCommand::Field { bounds, .. } = &mut command {
        *bounds = Geometry {
            x,
            y,
            width,
            height,
        };
    }
    command
}

/// A rounded avatar at the start of row `index`, a field of its own drawn
/// by another pipeline than the row's.
fn avatar(scene: &mut morf_scene::Scene, index: usize) -> DrawCommand {
    let node = scene.create(morf_scene::Element::Sdf);
    let x = (index % COLUMNS) as f64 * ROW_WIDTH + 12.0;
    let y = (index / COLUMNS) as f64 * PITCH + 10.0;
    let mut face = field_layer(x, y, 32.0, Shape::Box);
    face.radii = [12.0; 4];
    face.color = Color::rgba8(200, 120, 90, 255);
    let mut command = field_command(node, vec![face]);
    if let DrawCommand::Field { bounds, .. } = &mut command {
        *bounds = Geometry {
            x,
            y,
            width: 32.0,
            height: 32.0,
        };
    }
    command
}

/// The list, with one row hovered, one pressed and one focused; with
/// `avatars`, each row also has an avatar drawn over its plate.
fn list(avatars: bool) -> DrawList {
    let mut scene = morf_scene::Scene::new();
    let mut commands = Vec::new();
    for index in 0..ROWS {
        commands.push(match index {
            7 => row(&mut scene, index, 0.6, 0.0),
            12 => row(&mut scene, index, 0.0, 1.0),
            101 => row(&mut scene, index, 1.0, 0.0),
            _ => row(&mut scene, index, 0.0, 0.0),
        });
        if avatars {
            commands.push(avatar(&mut scene, index));
        }
    }
    DrawList {
        commands,
        layers: Vec::new(),
    }
}

fn whole() -> [DamageRect; 1] {
    [DamageRect {
        x: 0,
        y: 0,
        width: WIDTH,
        height: HEIGHT,
    }]
}

#[test]
#[ignore = "requires a GPU adapter"]
fn a_list_of_200_rows_draws_in_a_handful_of_calls() {
    require_gpu!();
    let mut backend = pollster::block_on(super::WgpuBackend::new(WIDTH, HEIGHT)).unwrap();
    for avatars in [false, true] {
        let list = list(avatars);
        // The second frame, once buffers have grown to the list.
        for _ in 0..2 {
            backend.render(&list, &whole(), 120).unwrap();
        }
        let stats = backend.draw_stats();
        eprintln!(
            "{ROWS} rows, avatars {avatars}: {} draws, {} pipeline changes",
            stats.draws, stats.pipelines
        );
        assert!(
            stats.draws <= DRAW_LIMIT,
            "{ROWS} rows (avatars {avatars}) took {} draws, over {DRAW_LIMIT}",
            stats.draws
        );
    }
}

#[test]
#[ignore = "measures time on a GPU adapter"]
fn a_frame_of_200_rows_fits_its_budget() {
    require_gpu!();
    let mut backend = pollster::block_on(super::WgpuBackend::new(WIDTH, HEIGHT)).unwrap();
    let list = list(true);
    let mut frame = || {
        let started = Instant::now();
        backend.render(&list, &whole(), 120).unwrap();
        let encoded = started.elapsed();
        backend.wait_idle();
        (started.elapsed(), started.elapsed() - encoded)
    };
    for _ in 0..5 {
        frame();
    }
    let mut times: Vec<(Duration, Duration)> = (0..30).map(|_| frame()).collect();
    times.sort();
    let (median, gpu) = times[times.len() / 2];
    eprintln!(
        "{ROWS} rows: median frame {:.2} ms ({:.2} ms waiting on the GPU), fastest {:.2} ms, slowest {:.2} ms",
        median.as_secs_f64() * 1e3,
        gpu.as_secs_f64() * 1e3,
        times[0].0.as_secs_f64() * 1e3,
        times[times.len() - 1].0.as_secs_f64() * 1e3,
    );
    assert!(
        backend.info().software || median <= FRAME_BUDGET,
        "a frame of {ROWS} rows took {median:?}, over {FRAME_BUDGET:?}"
    );
}
