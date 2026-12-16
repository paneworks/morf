use morf_layout::{Layout, Size};
use morf_lua::*;
use morf_scene::NodeHandle;

const SIZE: Size = Size {
    width: 100.0,
    height: 100.0,
};

/// A surface's layout as the host keeps it: reused while its tree's
/// revision stands, brought up to date when it moves, observed every frame.
struct Surface {
    root: NodeHandle,
    layout: Layout,
    laid: Option<u64>,
}

impl Surface {
    fn new(root: NodeHandle) -> Self {
        Self {
            root,
            layout: Layout::default(),
            laid: None,
        }
    }

    fn frame(&mut self, runtime: &mut Runtime) -> &Layout {
        let revision = runtime.scene().layout_revision_of(self.root);
        let fresh = self.laid != Some(revision);
        if fresh {
            runtime
                .update_layout(&mut self.layout, self.root, SIZE, &mut super::NoText)
                .unwrap();
            self.laid = Some(revision);
        }
        runtime.observe_layout_with(&self.layout, fresh);
        &self.layout
    }

    fn height_of(&mut self, runtime: &mut Runtime, node: NodeHandle) -> f64 {
        self.frame(runtime).implicit_size(node).unwrap().height
    }
}

#[test]
fn a_layout_function_hears_a_property_it_read_change() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "layout-reads.lua",
            br#"
                local morf = require("morf")
                local ui = require("morf.ui")
                local gauge = ui.Rect { width = 30, height = 10 }
                local box = ui.Layout {
                    measure = function() return 100, gauge.width end,
                    place = function() return {} end,
                }
                ui.Item { width = 100, height = 100, gauge, box }
                morf.ipc.widen = function() gauge.width = 60 end
            "#,
        )
        .unwrap();
    let root = runtime.scene().roots()[0];
    let box_ = runtime.scene().children(root).unwrap()[1];
    let mut surface = Surface::new(root);
    assert_eq!(surface.height_of(&mut runtime, box_), 30.0);

    runtime.call_ipc("widen", &[]).unwrap();

    assert_eq!(surface.height_of(&mut runtime, box_), 60.0);
}

#[test]
fn a_read_the_last_run_did_not_make_is_not_followed() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "layout-stale.lua",
            br#"
                local morf = require("morf")
                local ui = require("morf.ui")
                local pick = ui.Item { width = 1 }
                local first = ui.Item { width = 30 }
                ui.Layout {
                    width = 100,
                    measure = function()
                        if pick.width == 1 then return 100, first.width end
                        return 100, 10
                    end,
                    place = function() return {} end,
                }
                morf.ipc.switch = function() pick.width = 2 end
                morf.ipc.widen = function() first.width = 60 end
            "#,
        )
        .unwrap();
    let root = runtime.scene().roots()[2];
    let mut surface = Surface::new(root);
    assert_eq!(surface.height_of(&mut runtime, root), 30.0);

    runtime.call_ipc("switch", &[]).unwrap();
    assert_eq!(surface.height_of(&mut runtime, root), 10.0);

    let laid = runtime.scene().layout_revision_of(root);
    runtime.call_ipc("widen", &[]).unwrap();
    assert_eq!(runtime.scene().layout_revision_of(root), laid);
}

#[test]
fn a_layout_function_hears_the_pointer_without_another_write() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "layout-hover.lua",
            br#"
                local ui = require("morf.ui")
                local box = ui.Rect { width = 10, height = 10 }
                ui.Layout {
                    width = 100,
                    measure = function() return 100, box.contains_pointer and 50 or 10 end,
                    place = function() return {} end,
                    box,
                }
            "#,
        )
        .unwrap();
    let root = *runtime.scene().roots().last().unwrap();
    let box_ = runtime.scene().children(root).unwrap()[0];
    let mut surface = Surface::new(root);
    assert_eq!(surface.height_of(&mut runtime, root), 10.0);
    assert_eq!(runtime.take_fresh_pointer_watchers(), vec![box_]);

    assert!(runtime.set_contains_pointer(&[(box_, true)]));
    runtime.flush_after_event();
    assert_eq!(surface.height_of(&mut runtime, root), 50.0);

    assert!(runtime.set_contains_pointer(&[(box_, false)]));
    runtime.flush_after_event();
    assert_eq!(surface.height_of(&mut runtime, root), 10.0);
}

#[test]
fn a_layout_function_hears_a_frame_move_a_node_it_read() {
    let mut runtime = Runtime::default();
    runtime
        .execute(
            "layout-geometry.lua",
            br#"
                local morf = require("morf")
                local ui = require("morf.ui")
                local other = ui.Item { width = 30, height = 10 }
                ui.Item { width = 100, height = 100, other }
                ui.Layout {
                    width = 100,
                    measure = function() return 100, other.layout_width or 5 end,
                    place = function() return {} end,
                }
                morf.ipc.widen = function() other.width = 60 end
            "#,
        )
        .unwrap();
    let (beside, root) = {
        let scene = runtime.scene();
        (scene.roots()[0], scene.roots()[1])
    };
    let mut beside = Surface::new(beside);
    let mut surface = Surface::new(root);
    assert_eq!(surface.height_of(&mut runtime, root), 5.0);

    beside.frame(&mut runtime);
    assert_eq!(surface.height_of(&mut runtime, root), 30.0);

    runtime.call_ipc("widen", &[]).unwrap();
    beside.frame(&mut runtime);
    assert_eq!(surface.height_of(&mut runtime, root), 60.0);
}
