use morf_lua::*;
use std::time::Duration;

// Corner kinds, seam profiles and edge modes as a configuration writes them.

#[test]
fn corners_seams_and_edges_are_written_read_back_and_refused() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "looks.lua",
            br#"
                local ui = require("morf.ui")
                local shape = ui.SdfShape {
                    shape = "box", radius = { 8, 0, 6, 0 },
                    corner = { "chamfer", "round", "steps", "notch" }, corner_steps = 3,
                    blend_profile = "groove", blend_steps = 2,
                }
                local field = ui.Sdf {
                    edge = "grid", edge_grid = 3, blend_profile = "stairs", shape,
                    ui.Rect { corner = "chamfer", corner_mix = 0.5 },
                }
                assert(shape.top_left_radius == 8 and shape.bottom_right_radius == 6,
                    "a radius list sets the corners")
                assert(shape.corner[3] == "steps", "a corner list reads back")
                assert(field.edge == "grid" and field.edge_grid == 3, "the edge reads back")
                assert(not pcall(function() shape.corner = "bevel" end), "an unknown corner")
                assert(not pcall(function() shape.corner = { "round", "notch" } end), "two corners")
                assert(not pcall(function() shape.radius = { 1, 2, 3 } end), "three radii")
                assert(not pcall(function() field.edge = "blurry" end), "an unknown edge")
                assert(not pcall(function() field.blend_profile = "" end), "a field names its seam")
                shape.blend_profile = ""
                shape.radius = { 1, 2, 3, 4 }
                assert(shape.bottom_left_radius == 4, "a second radius list")
            "#,
        )
        .unwrap();
}

#[test]
fn every_new_number_animates_under_a_behavior() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "animate.lua",
            br#"
                local ui = require("morf.ui")
                local shape = ui.SdfShape {
                    shape = "box", corner = "notch", corner_mix = 0,
                    behavior = {
                        corner_mix = { duration = 100 },
                        corner_steps = { duration = 100 },
                        top_left_radius = { duration = 100 },
                        blend_steps = { duration = 100 },
                    },
                }
                local field = ui.Sdf {
                    edge = "grid", blend = 4,
                    behavior = { edge_grid = { duration = 100 }, blend_steps = { duration = 100 } },
                    shape,
                }
                morf.ipc.go = function()
                    shape.corner_mix = 1
                    shape.corner_steps = 6
                    shape.radius = { 20, 0, 0, 0 }
                    shape.blend_steps = 5
                    field.edge_grid = 6
                    field.blend_steps = 7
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
        (shape, "corner_mix", 0.0, 1.0),
        (shape, "corner_steps", 3.0, 6.0),
        (shape, "top_left_radius", -1.0, 20.0),
        (shape, "blend_steps", -1.0, 5.0),
        (field, "edge_grid", 2.0, 6.0),
        (field, "blend_steps", 3.0, 7.0),
    ] {
        let now = scene.number(node, property).unwrap();
        assert!(now > start && now < end, "{property} is {now} on its way");
    }
}
