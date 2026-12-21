//! The gallery, editor, settings, skins and chillpill examples, loaded
//! headlessly the way their Rust programs load them.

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

/// Checks `apps/<name>/app.lua` in `skin` and runs it headless, settled.
fn run_app(name: &str, skin: &str) -> morf::HeadlessApp {
    let app = example(&format!("apps/{name}/app.lua"));
    let options = TestOptions::default()
        .app_mode(true)
        .skin(skin)
        .size(1280, 900);
    let report = check_file(&app, options);
    assert!(
        report.is_ok(),
        "{name} in {skin}:\n{}",
        report.errors.join("\n")
    );
    let mut running = App::new()
        .ui_file(app)
        .skin(skin)
        .run_headless(1280, 900)
        .expect(name);
    running.settle(800);
    running
}

#[test]
fn the_editor_settings_and_skins_apps_run_as_their_programs_load_them() {
    let _serial = SERIAL.lock().unwrap_or_else(|error| error.into_inner());
    for skin in ["adwaita", "material"] {
        let mut editor = run_app("editor", skin);
        assert_eq!(
            editor.call_ipc("editor-tool", &[Value::String("pen".to_owned())]),
            Ok(vec![Value::Boolean(true)])
        );
        let layout = editor
            .call_ipc("editor-layout", &[])
            .expect("editor-layout");
        assert!(
            matches!(layout.as_slice(), [Value::String(shown)] if shown.contains('[')),
            "the editor's dock in {skin}: {layout:?}"
        );
        let mut settings = run_app("settings", skin);
        assert_eq!(
            settings.call_ipc("settings-collapsed", &[]),
            Ok(vec![Value::Boolean(false)]),
            "the settings sidebar stands beside its pages in {skin}"
        );
        let mut skins = run_app("skins", skin);
        assert_eq!(
            skins.call_ipc("skins-set", &[Value::String("pixel".to_owned())]),
            Ok(vec![Value::String("pixel".to_owned())])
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
