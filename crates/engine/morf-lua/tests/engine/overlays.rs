//! The overlay layer from one turn to the next: what opens is hidden until
//! it has been placed, and what opens again in the turn it closed, to play
//! its exit, is shown all along.

use morf_lua::*;

/// How opaque the wrapper holding the node `card` is.
fn shown(runtime: &Runtime) -> f64 {
    let scene = runtime.scene();
    let mut nodes = scene.roots().to_vec();
    while let Some(node) = nodes.pop() {
        if scene.string_value(node, "id") == Ok("card") {
            let wrapper = scene.parent(node).unwrap().unwrap();
            assert!(scene.bool_value(wrapper, "visible").unwrap());
            return scene.number(wrapper, "opacity").unwrap();
        }
        nodes.extend_from_slice(scene.children(node).unwrap());
    }
    panic!("no card");
}

/// Lays the surface out and lets the overlays see it, as a frame does.
fn frame(runtime: &mut Runtime) {
    let root = runtime.scene().roots()[0];
    let size = morf_layout::Size {
        width: 200.0,
        height: 100.0,
    };
    let layout = runtime
        .compute_layout(root, size, &mut super::NoText)
        .unwrap();
    runtime.observe_layout(&layout);
}

#[test]
fn an_overlay_playing_its_exit_is_shown_in_every_frame() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "overlay.lua",
            br#"
                local morf = require("morf")
                local ui = require("morf.ui")
                local card = ui.Rect { id = "card", width = 40, height = 20 }
                local root
                morf.ipc.open = function() morf.overlay.open(card, { root = root }) end
                morf.ipc.leave = function(shown)
                    morf.overlay.close(card)
                    morf.overlay.open(card, { root = root, focus = false, shown = shown })
                end
                root = ui.Item { width = 200, height = 100 }
            "#,
        )
        .unwrap();

    runtime.call_ipc("open", &[]).unwrap();
    runtime.poll_services();
    assert_eq!(shown(&runtime), 0.0, "hidden until it is placed");
    frame(&mut runtime);
    assert_eq!(shown(&runtime), 1.0);

    for (kept, opacity) in [(true, 1.0), (false, 0.0)] {
        runtime
            .call_ipc("leave", &[IpcValue::Boolean(kept)])
            .unwrap();
        runtime.poll_services();
        assert_eq!(shown(&runtime), opacity, "shown = {kept}");
        frame(&mut runtime);
        assert_eq!(shown(&runtime), 1.0);
    }
}
