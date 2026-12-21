// A second finger cancels a pan in progress wherever it lands, over an area
// or over none.

use std::path::PathBuf;

use morf_app::{Event, PRIMARY_LAYER, WindowId};
use morf_host::headless::{Headless, LoadOptions};
use morf_value::IpcValue;

const PANEL: &str = r#"
    local ui = require("morf.ui")
    morf.surface.width, morf.surface.height = 400, 600
    local log = {}
    morf.ipc.log = function() return table.concat(log, ",") end
    ui.Item { width = 400, height = 600,
        on_panned = function(phase) log[#log + 1] = phase end,
        ui.MouseArea { width = 400, height = 200, on_clicked = function() log[#log + 1] = "click" end },
    }
"#;

fn load() -> Headless {
    let mut options = LoadOptions::new(PathBuf::from("pan-second-finger-test.lua"));
    options.source = Some(PANEL.as_bytes().to_vec());
    options.size = (400, 600);
    Headless::load(&options).unwrap_or_else(|failure| panic!("{}", failure.error))
}

fn log(headless: &mut Headless) -> String {
    match headless.runtime.call_ipc("log", &[]).unwrap().remove(0) {
        IpcValue::String(text) => text,
        other => panic!("log answered {other:?}"),
    }
}

fn touch(kind: &str, id: i32, x: f64, y: f64) -> Event {
    let surface = WindowId::Layer(PRIMARY_LAYER);
    match kind {
        "down" => Event::TouchDown {
            surface,
            id,
            x,
            y,
            time_ms: None,
        },
        "move" => Event::TouchMotion {
            surface,
            id,
            x,
            y,
            time_ms: None,
        },
        _ => Event::TouchUp {
            surface,
            id,
            x,
            y,
            time_ms: None,
        },
    }
}

fn pan_then_second_finger_at(y: f64) -> String {
    let mut headless = load();
    headless.pointer(touch("down", 0, 20.0, 100.0)).unwrap();
    headless.pointer(touch("move", 0, 220.0, 100.0)).unwrap();
    headless.pointer(touch("down", 1, 200.0, y)).unwrap();
    headless.pointer(touch("up", 0, 220.0, 100.0)).unwrap();
    headless.pointer(touch("up", 1, 200.0, y)).unwrap();
    log(&mut headless)
}

#[test]
fn a_second_finger_over_an_area_cancels_the_pan() {
    let log = pan_then_second_finger_at(150.0);
    assert!(log.ends_with("cancel"), "{log}");
    assert!(!log.contains("end") && !log.contains("click"), "{log}");
}

#[test]
fn a_second_finger_over_no_area_cancels_the_pan() {
    let log = pan_then_second_finger_at(500.0);
    assert!(log.ends_with("cancel"), "{log}");
    assert!(!log.contains("end") && !log.contains("click"), "{log}");
}
