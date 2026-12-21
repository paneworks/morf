// An area hit by its field: a press off the field goes on to what is
// beneath, and the surface's input region takes the field's shape.

use std::path::PathBuf;
use std::time::Duration;

use morf_app::{KeyModifiers, PRIMARY_LAYER, WindowId};
use morf_host::headless::{Headless, LoadOptions};
use morf_value::IpcValue;

const BUTTON: &str = r##"
    local ui = require("morf.ui")
    morf.surface.anchors = {}
    morf.surface.width = 200
    morf.surface.height = 100
    local log = {}
    morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
    local plate = ui.SdfShape { shape = "box", anchors = { fill = true }, radius = 10, corner = "chamfer" }
    local area = ui.MouseArea { x = 10, y = 10, width = 60, height = 40,
        on_clicked = function() log[#log + 1] = "plate" end,
        ui.Sdf { anchors = { fill = true }, fill_color = "#336699", plate } }
    area.hit_shape = plate
    morf.ipc.set = function(node, key, value)
        local target = node == "area" and area or plate
        target[key] = tonumber(value) or value
        return true
    end
    ui.Item { anchors = { fill = true },
        UNDER
        area }
"##;

fn load(under: bool) -> Headless {
    let under = if under {
        r#"ui.MouseArea { width = 200, height = 100, on_clicked = function() log[#log + 1] = "under" end },"#
    } else {
        ""
    };
    let mut options = LoadOptions::new(PathBuf::from("hit-shape-test.lua"));
    options.source = Some(BUTTON.replace("UNDER", under).into_bytes());
    options.size = (800, 600);
    let mut headless =
        Headless::load(&options).unwrap_or_else(|failure| panic!("{}", failure.error));
    headless.advance(Duration::from_millis(100), Duration::ZERO);
    headless
}

fn call(headless: &mut Headless, name: &str, arguments: &[&str]) -> Vec<IpcValue> {
    let arguments: Vec<IpcValue> = arguments
        .iter()
        .map(|argument| IpcValue::String((*argument).into()))
        .collect();
    let answer = headless.runtime.call_ipc(name, &arguments).unwrap();
    headless.advance(Duration::from_millis(100), Duration::ZERO);
    answer
}

fn clicked(headless: &mut Headless, x: f64, y: f64) -> String {
    let surface = WindowId::Layer(PRIMARY_LAYER);
    headless
        .click(surface, (x, y), 0x110, KeyModifiers::default())
        .unwrap();
    match call(headless, "log", &[]).first() {
        Some(IpcValue::String(log)) => log.clone(),
        other => panic!("no log: {other:?}"),
    }
}

fn covered(headless: &Headless, x: i32, y: i32) -> bool {
    headless
        .input_region(WindowId::Layer(PRIMARY_LAYER))
        .expect("the surface has an input region")
        .iter()
        .any(|rect| {
            x >= rect.x && x < rect.x + rect.width && y >= rect.y && y < rect.y + rect.height
        })
}

#[test]
fn a_press_off_the_field_goes_on_to_the_area_beneath() {
    let mut headless = load(true);
    assert_eq!(
        clicked(&mut headless, 11.0, 11.0),
        "under",
        "the cut corner"
    );
    assert_eq!(
        clicked(&mut headless, 68.0, 48.0),
        "under",
        "the far corner"
    );
    assert_eq!(clicked(&mut headless, 40.0, 30.0), "plate");
    assert_eq!(clicked(&mut headless, 21.0, 11.0), "plate", "past the cut");
    call(&mut headless, "set", &["area", "hit", "box"]);
    assert_eq!(clicked(&mut headless, 11.0, 11.0), "plate", "its box");
}

#[test]
fn the_input_region_takes_the_field_s_shape_and_follows_it() {
    let mut headless = load(false);
    assert!(!covered(&headless, 10, 10), "the cut corner");
    assert!(!covered(&headless, 69, 49), "the far corner");
    assert!(covered(&headless, 40, 30));
    assert!(covered(&headless, 20, 10), "past the cut");
    assert!(!covered(&headless, 75, 30), "off the area");
    call(&mut headless, "set", &["plate", "radius", "0"]);
    assert!(covered(&headless, 10, 10), "a square corner");
    call(&mut headless, "set", &["plate", "radius", "20"]);
    assert!(!covered(&headless, 20, 10), "a deeper cut");
    call(&mut headless, "set", &["area", "hit", "box"]);
    assert!(covered(&headless, 10, 10), "its box");
}
