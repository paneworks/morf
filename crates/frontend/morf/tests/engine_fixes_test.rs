//! Integration tests for engine fixes exposed through the `morf` library:
//! `signal:revision()`, multi-Repeater `ListModel`, `window.layer.output`,
//! `morf.image.save()`, `morf.computed`, and deferred `win:destroy()`.

use std::sync::Mutex;

use morf::{App, FromValue, IntoValue};

static TEST_LOCK: Mutex<()> = Mutex::new(());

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

#[test]
fn computed_memoization_and_deferred_window_destroy_inside_handler() {
    let _guard = TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());

    let ui = r#"
        local morf = require("morf")
        local ui = require("morf.ui")

        local count = morf.signal("comp.count", 2)
        local calc_runs = 0
        local downstream_runs = 0
        local root = ui.Item { width = 200, height = 200 }

        local is_even = morf.computed("comp.even", function()
            calc_runs = calc_runs + 1
            return (count:get() % 2) == 0
        end, { owner = root })

        morf.effect("comp.watch", function()
            local _ = is_even:get()
            downstream_runs = downstream_runs + 1
        end, { owner = root })

        local destroyed_count = 0
        local layer_root = ui.Item {
            width = 100,
            height = 40,
            on_destroyed = function()
                destroyed_count = destroyed_count + 1
            end,
        }
        local win = morf.window.layer {
            namespace = "defer-test",
            visible = true,
            width = 100,
            height = 40,
            root = layer_root,
        }

        morf.ipc.set_even = function()
            count:set(4)
            return true
        end

        morf.ipc.set_odd_and_destroy = function()
            count:set(5)
            local ok_ro = pcall(function() is_even:set(true) end)
            win:destroy()
            return {
                ro_refused = not ok_ro,
                mid = destroyed_count,
            }
        end

        morf.ipc.after = function()
            return {
                val = is_even:get(),
                rev = is_even:revision(),
                calc = calc_runs,
                down = downstream_runs,
                destroyed = destroyed_count,
            }
        end

        return root
    "#;

    let mut app = App::new()
        .ui_source(ui)
        .run_headless(200, 200)
        .expect("computed/destroy test load failed");
    app.call_ipc("set_even", &[]).expect("set_even ipc failed");
    let mid_after = app.call_ipc("after", &[]).expect("after ipc failed");
    let mid_json = serde_json::to_value(
        morf::Json::<serde_json::Value>::from_value(&mid_after[0])
            .unwrap()
            .0,
    )
    .unwrap();
    assert_eq!(mid_json["val"], true, "expected true for 4: {mid_json}");
    assert_eq!(
        mid_json["down"], 1,
        "memoized computed must not re-trigger downstream when value unchanged: {mid_json}"
    );

    let step = app
        .call_ipc("set_odd_and_destroy", &[])
        .expect("set_odd_and_destroy ipc failed");
    let step_json = serde_json::to_value(
        morf::Json::<serde_json::Value>::from_value(&step[0])
            .unwrap()
            .0,
    )
    .unwrap();
    assert_eq!(step_json["ro_refused"], true, "computed must be read-only");
    assert_eq!(
        step_json["mid"], 0,
        "destroy must defer until handler returns"
    );

    app.settle(50);
    let after = app.call_ipc("after", &[]).expect("after ipc failed");
    let json = serde_json::to_value(
        morf::Json::<serde_json::Value>::from_value(&after[0])
            .unwrap()
            .0,
    )
    .unwrap();
    assert_eq!(json["val"], false, "expected false for 5: {json}");
    assert_eq!(
        json["down"], 2,
        "downstream should run once on change: {json}"
    );
    assert_eq!(
        json["destroyed"], 1,
        "deferred destroy should have run: {json}"
    );
    assert!(app.errors().is_empty(), "errors: {:?}", app.errors());
}
