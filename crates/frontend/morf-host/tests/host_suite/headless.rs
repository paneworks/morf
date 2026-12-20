// The headless runners: `morf check`, `morf render` and `morf test` drive a
// configuration with no compositor, on a virtual clock.

use std::path::PathBuf;
use std::time::{Duration, Instant};

use morf_app::{PRIMARY_LAYER, WindowId};
use morf_value::IpcValue;

use morf_host::headless::input::{button, keysym, modifiers};
use morf_host::headless::{Headless, LoadOptions};

fn load(source: &str) -> Headless {
    let mut options = LoadOptions::new(PathBuf::from("headless-test.lua"));
    options.source = Some(source.as_bytes().to_vec());
    options.size = (800, 600);
    Headless::load(&options).unwrap_or_else(|failure| panic!("{}", failure.error))
}

fn ask(headless: &mut Headless, verb: &str) -> IpcValue {
    headless.runtime.call_ipc(verb, &[]).unwrap()[0].clone()
}

const COUNTER: &str = r#"
    local ui = require("morf.ui")
    morf.surface.anchors = {}
    morf.surface.width = 200
    morf.surface.height = 100
    local clicks, ticks, typed = 0, 0, ""
    morf.ipc.clicks = function() return clicks end
    morf.ipc.ticks = function() return ticks end
    morf.ipc.typed = function() return typed end
    morf.time.timer(250, function() ticks = ticks + 1 end)
    ui.Item {
        anchors = { fill = true },
        ui.MouseArea {
            id = "button", x = 10, y = 10, width = 50, height = 20,
            on_clicked = function() clicks = clicks + 1 end,
            on_key_pressed = function(_, text) typed = typed .. (text or "") end,
        },
    }
"#;

#[test]
fn a_surface_is_sized_from_its_settings_on_the_screen() {
    let headless = load(COUNTER);
    let primary = &headless.surfaces[0];
    assert_eq!(primary.kind, "primary");
    assert_eq!(primary.size, (200, 100));
    // No anchors: centred, as a compositor places it.
    assert_eq!(primary.position, (300, 250));
    // The default is a bar along the top, the screen's width.
    let bar = load("morf.ui.Item {}");
    assert_eq!(bar.surfaces[0].size, (800, 32));
    assert_eq!(bar.surfaces[0].position, (0, 0));
}

#[test]
fn a_click_reaches_the_area_under_it_and_nothing_beside_it() {
    let mut headless = load(COUNTER);
    let surface = WindowId::Layer(PRIMARY_LAYER);
    headless
        .click(surface, (20.0, 20.0), 0x110, Default::default())
        .unwrap();
    headless
        .click(surface, (150.0, 80.0), 0x110, Default::default())
        .unwrap();
    assert_eq!(ask(&mut headless, "clicks"), IpcValue::Integer(1));
}

#[test]
fn keys_go_to_the_focused_node() {
    let mut headless = load(COUNTER);
    let surface = WindowId::Layer(PRIMARY_LAYER);
    for name in ["h", "i"] {
        let (code, text) = keysym(name).unwrap();
        headless
            .key(surface, code, text.as_deref(), Default::default())
            .unwrap();
    }
    assert_eq!(ask(&mut headless, "typed"), IpcValue::String("hi".into()));
}

#[test]
fn timers_run_on_the_virtual_clock_without_waiting_for_it() {
    let mut headless = load(COUNTER);
    let started = Instant::now();
    headless.advance(Duration::from_millis(249), Duration::ZERO);
    assert_eq!(ask(&mut headless, "ticks"), IpcValue::Integer(0));
    headless.advance(Duration::from_millis(1), Duration::ZERO);
    assert_eq!(ask(&mut headless, "ticks"), IpcValue::Integer(1));
    // Ten seconds of the configuration's time: forty ticks, each at its own
    // deadline rather than coalesced into frames.
    headless.advance(Duration::from_secs(10), Duration::ZERO);
    assert_eq!(ask(&mut headless, "ticks"), IpcValue::Integer(41));
    assert_eq!(headless.now(), Duration::from_millis(10_250));
    assert!(started.elapsed() < Duration::from_secs(10));
}

#[test]
fn a_node_is_found_where_it_was_laid_out() {
    let headless = load(COUNTER);
    let layout = headless.layout_of(&headless.surfaces[0]).unwrap();
    let scene = headless.runtime.scene();
    let root = headless.surfaces[0].root;
    let button = scene.children(root).unwrap()[0];
    assert_eq!(scene.string_value(button, "id").unwrap(), "button");
    let rect = layout.surface_rect(&scene, button).unwrap();
    assert_eq!(
        (rect.x, rect.y, rect.width, rect.height),
        (10.0, 10.0, 50.0, 20.0)
    );
}

#[test]
fn a_configuration_that_fails_says_where() {
    let mut options = LoadOptions::new(PathBuf::from("broken.lua"));
    options.source = Some(b"local x = nil\nreturn x.y".to_vec());
    let failure = Headless::load(&options).err().expect("a failure");
    assert!(failure.error.contains("broken.lua:2"), "{}", failure.error);
}

#[test]
fn window_surfaces_are_listed_with_their_sizes() {
    let headless = load(
        r#"
        local ui = require("morf.ui")
        local window = require("morf.window")
        ui.Item {}
        window.toplevel { root = ui.Item {}, width = 300, height = 200, title = "Settings",
                          visible = true }
        window.layer { root = ui.Item {}, namespace = "dock", anchors = { bottom = true },
                       width = 400, height = 50, visible = false }
        "#,
    );
    let labels = headless
        .surfaces
        .iter()
        .map(|surface| (surface.label(), surface.size, surface.visible))
        .collect::<Vec<_>>();
    assert!(
        labels.contains(&("toplevel:Settings".to_owned(), (300, 200), true)),
        "{labels:?}"
    );
    assert!(labels.contains(&("layer:dock".to_owned(), (400, 50), false)));
    assert_eq!(headless.surface_index(Some("dock")).unwrap(), 2);
    assert!(headless.surface_index(Some("nothing")).is_err());
}

#[test]
fn keys_and_buttons_are_named_as_x_names_them() {
    assert_eq!(keysym("Return").unwrap().0, 0xff0d);
    assert_eq!(keysym("Escape").unwrap(), (0xff1b, None));
    assert_eq!(keysym("F5").unwrap().0, 0xffc2);
    assert_eq!(keysym("a").unwrap(), (0x61, Some("a".to_owned())));
    assert_eq!(keysym("é").unwrap().0, 0xe9);
    assert_eq!(keysym("ж").unwrap().0, 0x0100_0000 + 0x436);
    assert!(keysym("NoSuchKey").is_none());
    let held = modifiers(&["ctrl".to_owned(), "Shift".to_owned()]).unwrap();
    assert!(held.ctrl && held.shift && !held.alt);
    assert!(modifiers(&["hyper".to_owned()]).is_err());
    assert_eq!(button("right").unwrap(), 0x111);
    assert!(button("toe").is_err());
}

#[test]
fn each_spec_file_starts_from_an_empty_home() {
    let base = std::env::temp_dir().join(format!("morf-empty-home-{}", std::process::id()));
    for folder in ["config", "data", "state", "cache"] {
        let path = base.join(folder).join("app");
        std::fs::create_dir_all(&path).unwrap();
        std::fs::write(path.join("settings.json"), "{\"left\":\"over\"}").unwrap();
    }
    std::fs::create_dir_all(base.join("bus")).unwrap();
    morf_host::headless::env::empty_home(&base);
    for folder in ["config", "data", "state", "cache"] {
        let path = base.join(folder);
        assert!(path.is_dir(), "{folder} is still there to write into");
        assert_eq!(
            std::fs::read_dir(&path).unwrap().count(),
            0,
            "{folder} is empty"
        );
    }
    assert!(base.join("bus").is_dir(), "the private bus is left alone");
    let _ = std::fs::remove_dir_all(&base);
}

// `--screens 0`, `test.load(path, { screens = 0 })`: the shell once every
// output is gone. Only a configuration that asked runs; it maps nothing and
// its timers and IPC go on.
#[test]
fn with_no_screen_only_a_configuration_that_asked_runs_and_maps_nothing() {
    let mut options = LoadOptions::new(PathBuf::from("headless-test.lua"));
    options.screens = 0;
    options.source = Some(COUNTER.as_bytes().to_vec());
    let refused = Headless::load(&options)
        .err()
        .expect("a drawing-only file is refused");
    assert!(refused.error.contains("morf.surface.outputless"));

    let source = format!(
        "morf.surface.outputless = true\n{COUNTER}\n\
         morf.ipc.screens = function() return #morf.screens end"
    );
    options.source = Some(source.into_bytes());
    let mut headless =
        Headless::load(&options).unwrap_or_else(|failure| panic!("{}", failure.error));
    assert!(headless.surfaces.is_empty());
    assert_eq!(ask(&mut headless, "screens"), IpcValue::Integer(0));
    headless.advance(Duration::from_millis(600), Duration::ZERO);
    assert_eq!(ask(&mut headless, "ticks"), IpcValue::Integer(2));
    assert!(headless.surfaces.is_empty());
}
