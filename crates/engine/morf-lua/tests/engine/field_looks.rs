use morf_lua::*;
use std::time::Duration;

// Field outlines, effects and layer modifiers as a configuration writes them.

#[test]
fn outlines_effects_and_modifiers_are_written_read_back_and_refused() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "field_looks.lua",
            br##"
                local ui = require("morf.ui")
                local shape = ui.SdfShape {
                    shape = "box", stroke_color = "#ff0000", stroke_width = 3,
                    noise_amplitude = 2, noise_scale = 8, repeat_cell = 6, repeat_gap = 2,
                    scanline_period = 4, scanline_strength = 0.3,
                }
                local field = ui.Sdf {
                    stroke_width = 2, stroke_alignment = "outside",
                    stroke_dash = { 6, 3 }, stroke_trim_end = 0.5,
                    stroke_gradient = { stops = { "#ff0000", "#0000ff" } },
                    glow_color = "#00ff00", glow_radius = 8, rim_color = "#ffffff",
                    inner_shadow_color = "#000000", inner_shadow_offset_y = 3,
                    shape,
                }
                assert(field.stroke_dash[2] == 3, "a dash list reads back")
                assert(field.stroke_trim_end == 0.5 and field.glow_radius == 8)
                assert(shape.stroke_width == 3 and shape.repeat_cell == 6)
                assert(ui.SdfShape {}.stroke_width == -1, "a layer takes the field's outline")
                assert(not pcall(function() field.stroke_dash = { 1, "two" } end), "a word")
                assert(not pcall(function() field.stroke_dash = { 1, 2, 3, 4, 5 } end),
                    "five lengths, read twice, are ten")
                field.stroke_dash = { 1, 2, 3, 4, 5, 6, 7, 8 }
                assert(not pcall(function() field.stroke_gradient = 4 end), "not a gradient")
            "##,
        )
        .unwrap();
}

#[test]
fn every_new_number_animates_through_behaviors_enter_and_groups() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "field_motion.lua",
            br#"
                local morf = require("morf")
                local ui = require("morf.ui")
                local shape = ui.SdfShape {
                    shape = "box", repeat_cell = 4,
                    enter = { repeat_cell = 12 },
                    behavior = {
                        repeat_cell = { duration = 100 },
                        noise_amplitude = { duration = 100 },
                        scanline_strength = { duration = 100 },
                    },
                }
                local field = ui.Sdf {
                    stroke_width = 2,
                    behavior = {
                        stroke_trim_end = { duration = 100 },
                        glow_radius = { duration = 100 },
                        rim_angle = { duration = 100 },
                    },
                    shape,
                }
                morf.ipc.go = function()
                    shape.noise_amplitude = 4
                    shape.scanline_strength = 1
                    field.stroke_trim_end = 0
                    field.glow_radius = 10
                    field.rim_angle = 90
                    morf.animation.play {
                        { node = field, property = "stroke_dash_offset", to = 20, duration = 100 },
                    }
                end
            "#,
        )
        .unwrap();
    runtime.call_ipc("go", &[]).unwrap();
    for _ in 0..3 {
        runtime.tick_animations(Duration::from_millis(16)).unwrap();
    }
    let scene = runtime.scene();
    let field = scene.roots()[0];
    let shape = scene.children(field).unwrap()[0];
    for (node, property, start, end) in [
        (shape, "repeat_cell", 4.0, 12.0),
        (shape, "noise_amplitude", 0.0, 4.0),
        (shape, "scanline_strength", 0.5, 1.0),
        (field, "stroke_trim_end", 0.0, 1.0),
        (field, "glow_radius", 0.0, 10.0),
        (field, "rim_angle", 0.0, 90.0),
        (field, "stroke_dash_offset", 0.0, 20.0),
    ] {
        let now = scene.number(node, property).unwrap();
        assert!(now > start && now < end, "{property} is {now} on its way");
    }
}

#[test]
fn drifting_noise_and_jitter_keep_their_field_repainting_on_the_clock() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "field_clock.lua",
            br#"
                local ui = require("morf.ui")
                ui.Sdf { ui.SdfShape { shape = "circle", noise_amplitude = 2 } }
                ui.Sdf { ui.SdfShape { shape = "box", jitter_amplitude = 3 } }
            "#,
        )
        .unwrap();
    let roots = runtime.scene().roots();
    let noisy = runtime.scene().children(roots[0]).unwrap()[0];
    let shaky = runtime.scene().children(roots[1]).unwrap()[0];
    assert!(
        !runtime.scene().has_motion(),
        "still noise and no jitter rate"
    );
    runtime
        .scene_mut()
        .assign(noisy, "noise_speed", 2.0)
        .unwrap();
    assert!(runtime.scene().has_motion());
    let before = runtime.scene().paint_stamp(roots[0]).unwrap();
    let clock = runtime.scene().clock();
    let frame = runtime.tick_animations(Duration::from_millis(16)).unwrap();
    assert!(frame.active, "the drift asks for the next frame");
    assert!(runtime.scene().paint_stamp(roots[0]).unwrap() > before);
    assert!(runtime.scene().clock() > clock);
    let other = runtime.scene().paint_stamp(roots[1]).unwrap();
    runtime.scene_mut().assign(noisy, "visible", false).unwrap();
    assert!(!runtime.scene().has_motion(), "hidden noise is not motion");
    runtime
        .scene_mut()
        .assign(shaky, "jitter_rate", 12.0)
        .unwrap();
    assert!(runtime.scene().has_motion());
    runtime.tick_animations(Duration::from_millis(16)).unwrap();
    assert!(runtime.scene().paint_stamp(roots[1]).unwrap() > other);
    runtime.scene_mut().set_motion_scale(0.0);
    assert!(
        !runtime.scene().has_motion(),
        "reduced motion holds the clock"
    );
}
