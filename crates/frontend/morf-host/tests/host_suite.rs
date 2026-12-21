//! Integration test suite for `morf-host` (supervision, input, lock, paint,
//! reload, plugins, and headless execution).

#[path = "host_suite/headless.rs"]
mod headless;
#[path = "host_suite/held_touch.rs"]
mod held_touch;
#[path = "host_suite/hit_shape.rs"]
mod hit_shape;
#[path = "host_suite/input_region.rs"]
mod input_region;
#[path = "host_suite/layout_cache.rs"]
mod layout_cache;
#[path = "host_suite/lock_input.rs"]
mod lock_input;
#[path = "host_suite/lock_ipc.rs"]
mod lock_ipc;
#[path = "host_suite/lock_trees.rs"]
mod lock_trees;
#[path = "host_suite/long_press_touch.rs"]
mod long_press_touch;
#[path = "host_suite/motion_turn.rs"]
mod motion_turn;
#[path = "host_suite/operations.rs"]
mod operations;
#[path = "host_suite/pan_second_finger.rs"]
mod pan_second_finger;
#[path = "host_suite/plugins.rs"]
mod plugins;
#[path = "host_suite/reload.rs"]
mod reload;
#[path = "host_suite/shell_manifest.rs"]
mod shell_manifest;
#[path = "host_suite/supervision/mod.rs"]
mod supervision;
#[path = "host_suite/wake_plan.rs"]
mod wake_plan;
#[path = "host_suite/wheel.rs"]
mod wheel;
#[path = "host_suite/window_surfaces.rs"]
mod window_surfaces;
