//! Integration tests for embedding Morf as a Rust library (`morf::App`).

use std::sync::{Arc, Mutex};
use std::time::Duration;

use morf::{App, FromValue, IntoValue, Json, Value};
use serde::{Deserialize, Serialize};

// Serialize tests that touch process-global MORF_SKIN / shared signals.
static TEST_LOCK: Mutex<()> = Mutex::new(());

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
struct Record {
    id: i64,
    label: String,
    active: bool,
}

#[test]
fn lua_calls_rust_native_module_and_serde_structs() {
    let _guard = TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let records = Arc::new(Mutex::new(vec![Record {
        id: 1,
        label: "Initial".to_owned(),
        active: true,
    }]));
    let add_ref = Arc::clone(&records);
    let list_ref = Arc::clone(&records);

    let ui = r#"
        local morf = require("morf")
        local ui = require("morf.ui")
        local api = require("backend")
        local fmt = require("helpers.fmt")

        local root = ui.Item { width = 400, height = 300 }
        morf.ipc.add_record = function(label)
            return api.add(label)
        end
        morf.ipc.count = function()
            return #api.list()
        end
        morf.ipc.greet = function(name)
            return fmt.banner(api.greet(name))
        end
        morf.ipc.bad = function()
            local ok, err = pcall(api.fail_if_empty, "")
            return ok and "ok" or tostring(err)
        end
        return root
    "#;

    let mut app = App::new()
        .ui_source(ui)
        .lua_module(
            "helpers.fmt",
            "return { banner = function(s) return '[' .. s .. ']' end }",
        )
        .module("backend", |m| {
            m.fn1("greet", |name: String| format!("hello {name}"));
            m.fn0("list", move || Json(list_ref.lock().unwrap().clone()));
            m.fn1("add", move |label: String| {
                let mut guard = add_ref.lock().unwrap();
                let id = (guard.len() as i64) + 1;
                guard.push(Record {
                    id,
                    label,
                    active: true,
                });
                id
            });
            m.try_fn1("fail_if_empty", |s: String| -> Result<String, &str> {
                if s.is_empty() {
                    Err("value cannot be empty")
                } else {
                    Ok(s)
                }
            });
        })
        .run_headless(400, 300)
        .expect("headless app failed to load");

    let added = app
        .call_ipc("add_record", &["From Lua".into_value()])
        .expect("add_record failed");
    assert_eq!(i64::from_value(&added[0]).unwrap(), 2);

    let count = app.call_ipc("count", &[]).expect("count failed");
    assert_eq!(i64::from_value(&count[0]).unwrap(), 2);

    let greet = app
        .call_ipc("greet", &["Rust".into_value()])
        .expect("greet failed");
    assert_eq!(String::from_value(&greet[0]).unwrap(), "[hello Rust]");

    let err_msg = app.call_ipc("bad", &[]).expect("bad ipc failed");
    assert!(
        String::from_value(&err_msg[0])
            .unwrap()
            .contains("value cannot be empty")
    );
    assert!(app.errors().is_empty(), "errors: {:?}", app.errors());
}

#[test]
fn background_rust_thread_pushes_shared_signals_and_ipc_to_lua() {
    let _guard = TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());

    let ui = r#"
        local morf = require("morf")
        local ui = require("morf.ui")
        local status = morf.shared("embed.test.status", "boot")
        local seen = {}

        local root = ui.Item { width = 320, height = 200 }
        morf.effect("watch.status", function()
            seen[#seen + 1] = status:get()
        end, { owner = root })

        morf.ipc.ping = function(msg)
            seen[#seen + 1] = "ipc:" .. tostring(msg)
            return true
        end
        morf.ipc.log = function()
            return table.concat(seen, ",")
        end
        return root
    "#;

    let mut app = App::new()
        .ui_source(ui)
        .signal("embed.test.status", "seeded")
        .on_start(|handle| {
            std::thread::spawn(move || {
                std::thread::sleep(Duration::from_millis(10));
                handle.set("embed.test.status", "synced");
                handle.call_ipc("ping", vec![Value::from("from-thread")]);
            });
        })
        .run_headless(320, 200)
        .expect("headless app failed to load");

    std::thread::sleep(Duration::from_millis(40));
    app.settle(100);

    let log = app.call_ipc("log", &[]).expect("log ipc failed");
    let log_str = String::from_value(&log[0]).unwrap();
    assert!(
        log_str.contains("seeded")
            && log_str.contains("synced")
            && log_str.contains("ipc:from-thread"),
        "unexpected log: {log_str}"
    );
    assert_eq!(
        app.shared::<String>("embed.test.status").as_deref(),
        Some("synced")
    );

    app.handle().quit();
    app.settle(50);
    assert!(
        app.quit_requested(),
        "AppHandle::quit did not trigger shutdown"
    );
    assert!(app.errors().is_empty(), "errors: {:?}", app.errors());
}

#[test]
fn embedded_library_renders_adwaita_kit_widgets_and_task_studio() {
    let _guard = TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());

    let store = Arc::new(Mutex::new(vec![
        Record {
            id: 1,
            label: "Embed Morf as a Rust crate".to_owned(),
            active: true,
        },
        Record {
            id: 2,
            label: "Call Rust store directly from Lua UI".to_owned(),
            active: true,
        },
        Record {
            id: 3,
            label: "Switch skins live in the header bar".to_owned(),
            active: false,
        },
    ]));
    let s_list = Arc::clone(&store);
    let s_add = Arc::clone(&store);
    let s_toggle = Arc::clone(&store);
    let s_remove = Arc::clone(&store);
    let s_stats = Arc::clone(&store);

    let mut app = App::new()
        .skin("adwaita")
        .variant("dark")
        .ui_source(include_str!("../examples/task_studio.lua"))
        .signal("uptime", "5s")
        .signal("store.rev", 0_i64)
        .module("store", |m| {
            m.fn0("list", move || {
                let items: Vec<serde_json::Value> = s_list
                    .lock()
                    .unwrap()
                    .iter()
                    .map(|r| serde_json::json!({ "id": r.id, "title": r.label, "done": r.active }))
                    .collect();
                Json(items)
            });
            m.fn0("stats", move || {
                let guard = s_stats.lock().unwrap();
                let done = guard.iter().filter(|r| r.active).count();
                Json(serde_json::json!({ "total": guard.len(), "done": done }))
            });
            m.fn1("add", move |title: String| {
                let mut guard = s_add.lock().unwrap();
                let id = (guard.len() as i64) + 1;
                guard.push(Record {
                    id,
                    label: title,
                    active: false,
                });
                id
            });
            m.fn1("toggle", move |id: i64| {
                if let Some(r) = s_toggle.lock().unwrap().iter_mut().find(|r| r.id == id) {
                    r.active = !r.active;
                }
            });
            m.fn1("remove", move |id: i64| {
                s_remove.lock().unwrap().retain(|r| r.id != id);
            });
        })
        .run_headless(760, 560)
        .expect("task_studio headless load failed");

    app.settle(200);
    if let Ok(path) = std::env::var("MORF_EMBED_SNAPSHOT") {
        app.render_png(None, path).expect("render task_studio PNG");
    }
    assert!(app.errors().is_empty(), "errors: {:?}", app.errors());
}

#[test]
fn shell_builder_and_custom_skin_extension_via_lua_dir() {
    let _guard = TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());

    let dir = std::env::temp_dir().join(format!("morf-shell-ext-{}", std::process::id()));
    let skin_dir = dir.join("skins").join("neon_ext");
    std::fs::create_dir_all(&skin_dir).unwrap();
    std::fs::write(
        skin_dir.join("skin.lua"),
        r##"return {
            id = "neon_ext",
            label = "Neon Extension",
            extends = "adwaita",
            variants = {
                dark = { accent = "#ff55aa" },
            },
        }"##,
    )
    .unwrap();

    let mut shell = morf::Shell::new()
        .namespace("morf-test-shell")
        .lua_dir(&dir)
        .skin("neon_ext")
        .variant("dark")
        .ui_source(include_str!("../examples/shell_demo.lua"))
        .signal("shell.clock", "12:34:56 UTC")
        .module("shell_sys", |m| {
            m.fn0("hostname", || "virtual-host".to_owned());
        })
        .run_headless(1280, 720)
        .expect("shell headless load failed");

    shell.settle(120);
    assert!(
        shell.surface_labels().iter().any(|l| l == "primary"),
        "expected primary shell surface, got {:?}",
        shell.surface_labels()
    );

    let ws = shell
        .call_ipc("workspace", &[3_i64.into_value()])
        .expect("workspace ipc failed");
    assert_eq!(i64::from_value(&ws[0]).unwrap(), 3);

    let png_path = dir.join("screen.png");
    shell
        .render_png(Some("screen"), &png_path)
        .expect("screen PNG render failed");
    let bytes = std::fs::read(&png_path).unwrap();
    assert!(bytes.starts_with(b"\x89PNG\r\n\x1a\n"));
    assert!(shell.errors().is_empty(), "errors: {:?}", shell.errors());

    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn testing_check_source_and_ipc_client_namespace() {
    let _guard = TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());

    let ok_report = morf::testing::check_source(
        r#"local ui = require("morf.ui"); return ui.Rect { width = 100, height = 50 }"#,
        morf::testing::TestOptions::default(),
    );
    assert!(
        ok_report.is_ok(),
        "unexpected errors: {:?}",
        ok_report.errors
    );

    let client = morf::IpcClient::for_namespace("morf-nonexistent-ns");
    assert!(client.list(false).unwrap_or_default().is_empty());
    assert!(client.verbs().is_err());
}

#[test]
fn engine_fixes_signal_revision_multi_repeater_layer_output_and_image_save() {
    let _guard = TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let out_png = std::env::temp_dir().join(format!("morf-img-save-{}.png", std::process::id()));
    let _ = std::fs::remove_file(&out_png);

    let ui = r#"
        local morf = require("morf")
        local ui = require("morf.ui")

        local sig = morf.signal("rev.test", { a = 1 })
        local seen_revs = {}
        local root = ui.Item { width = 200, height = 200 }

        morf.effect("rev.watch", function()
            seen_revs[#seen_revs + 1] = sig:revision()
        end, { owner = root })

        local model = morf.list_model {
            { id = "k1", label = "one" },
            { id = "k2", label = "two" },
        }
        local seen_a, seen_b = {}, {}
        local rep_a = ui.Repeater {
            model = model,
            delegate = function(item)
                local txt = ui.Text { text = item.label }
                seen_a[item.id] = item.label
                return txt, function(next_item)
                    txt.text = next_item.label
                    seen_a[next_item.id] = next_item.label
                end
            end,
        }
        local rep_b = ui.Repeater {
            model = model,
            delegate = function(item)
                local txt = ui.Text { text = item.label }
                seen_b[item.id] = item.label
                return txt, function(next_item)
                    txt.text = next_item.label
                    seen_b[next_item.id] = next_item.label
                end
            end,
        }
        ui.reparent(rep_a, root)
        ui.reparent(rep_b, root)

        local layer = morf.window.layer {
            namespace = "out-test",
            output = "DP-2",
            layer = "top",
            width = 100,
            height = 40,
            root = ui.Item { width = 100, height = 40 },
        }

        morf.ipc.bump = function()
            sig:set({ a = 1 })
            sig:set({ a = 2 })
            model:replace({
                { id = "k1", label = "one-updated" },
                { id = "k2", label = "two" },
            }, "id")
            return sig:revision()
        end

        morf.ipc.check = function(png_path)
            local mem = morf.image.from_dbus({
                width = 2, height = 2, rowstride = 8,
                has_alpha = true, bits_per_sample = 8, channels = 4,
                data = string.rep("\255\0\128\255", 4),
            })
            local ok, err = morf.image.save(mem, png_path)
            return {
                revs = #seen_revs,
                a = seen_a.k1,
                b = seen_b.k1,
                output = layer.output,
                saved = ok == true,
                err = err or "",
            }
        end

        return root
    "#;

    let mut app = App::new()
        .ui_source(ui)
        .run_headless(200, 200)
        .expect("engine fix test load failed");
    let rev = app.call_ipc("bump", &[]).expect("bump ipc failed");
    assert_eq!(i64::from_value(&rev[0]).unwrap(), 1);
    app.settle(50);

    let check = app
        .call_ipc(
            "check",
            &[out_png.to_string_lossy().into_owned().into_value()],
        )
        .expect("check ipc failed");
    let json = serde_json::to_value(
        morf::Json::<serde_json::Value>::from_value(&check[0])
            .unwrap()
            .0,
    )
    .unwrap();
    assert_eq!(json["revs"], 2, "expected 2 revision runs: {json}");
    assert_eq!(json["a"], "one-updated", "repeater A missed update: {json}");
    assert_eq!(json["b"], "one-updated", "repeater B missed update: {json}");
    assert_eq!(json["output"], "DP-2", "layer.output mismatch: {json}");
    assert_eq!(json["saved"], true, "morf.image.save failed: {json}");

    let bytes = std::fs::read(&out_png).expect("saved PNG missing");
    assert!(bytes.starts_with(b"\x89PNG\r\n\x1a\n"));
    let _ = std::fs::remove_file(&out_png);
    assert!(app.errors().is_empty(), "errors: {:?}", app.errors());
}
