//! The gallery and chillpill examples, loaded headlessly the way their Rust
//! programs load them.

use std::path::PathBuf;
use std::sync::Mutex;

use morf::testing::{TestOptions, check_file, check_skin};
use morf::{App, Shell, Value};

static SERIAL: Mutex<()> = Mutex::new(());

fn example(rel: &str) -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../../examples")
        .join(rel)
        .canonicalize()
        .expect(rel)
}

#[test]
fn the_gallery_runs_in_the_skin_it_is_given() {
    let _serial = SERIAL.lock().unwrap_or_else(|error| error.into_inner());
    let gallery = example("apps/adwaita/app.lua");
    for skin in ["adwaita", "pixel", "tsugumori", "material"] {
        let options = TestOptions::default()
            .app_mode(true)
            .skin(skin)
            .size(1280, 900);
        let report = check_file(&gallery, options);
        assert!(
            report.is_ok(),
            "the gallery in {skin}:\n{}",
            report.errors.join("\n")
        );
        let mut app = App::new()
            .ui_file(gallery.clone())
            .skin(skin)
            .run_headless(1280, 900)
            .expect("the gallery loads");
        app.settle(1200);
        assert_eq!(
            app.call_ipc("gallery-skin", &[]).expect("gallery-skin"),
            vec![Value::String(skin.to_owned())]
        );
    }
}

#[test]
fn chillpill_runs_as_a_shell() {
    let _serial = SERIAL.lock().unwrap_or_else(|error| error.into_inner());
    let init = example("shells/chillpill/shell/init.lua");
    let report = check_file(&init, TestOptions::default());
    assert!(report.is_ok(), "chillpill:\n{}", report.errors.join("\n"));
    assert!(!report.surfaces.is_empty(), "chillpill declared no surface");
    let mut shell = Shell::new()
        .namespace("chillpill")
        .ui_file(init)
        .run_headless(1920, 1080)
        .expect("chillpill loads");
    shell.settle(500);
    assert_eq!(
        shell.call_ipc("control", &[]).expect("control"),
        vec![Value::String("control".to_owned())]
    );
}

#[test]
fn the_chillpill_skin_passes_the_skin_checks() {
    let _serial = SERIAL.lock().unwrap_or_else(|error| error.into_inner());
    let skin = example("shells/chillpill/shell/skins/chillpill");
    let report = check_skin(skin.to_str().expect("a UTF-8 path"));
    assert!(
        report.is_ok(),
        "the chillpill skin:\n{}",
        report.errors.join("\n")
    );
    assert!(
        report
            .notes
            .iter()
            .any(|note| note.ends_with("chain chillpill > pixel > base")),
        "the chillpill skin extends pixel: {:?}",
        report.notes
    );
}
