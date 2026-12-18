//! Each surface's accessible tree, for a screen reader (the `a11y`
//! feature: AT-SPI through AccessKit, `morf_app::accesskit`).
//!
//! Every surface gets an adapter as it appears; none builds a tree until a
//! screen reader asks for one. While one is wanted, the loop's turn after
//! the paints rebuilds the tree when the scene has moved on (or the layout
//! under it, at most a few times a second) and sends what changed. A screen
//! reader's requests are carried out through `Runtime::accessible_action`,
//! as the node's own keys would.

#[cfg(not(feature = "a11y"))]
use {crate::host::surfaces::SurfaceEventState, morf_lua::Runtime, morf_scene::NodeHandle};

#[cfg(feature = "a11y")]
mod live {
    use std::collections::HashMap;
    use std::sync::{Arc, OnceLock};
    use std::time::{Duration, Instant};

    use morf_app::accesskit::{Accessibility, RequestKind};
    use morf_lua::Runtime;
    use morf_scene::NodeHandle;
    use morf_value::IpcValue;

    use crate::host::surfaces::SurfaceEventState;

    /// Minimum interval between layout-driven or motion-throttled tree rebuilds.
    const LAYOUT_STALE: Duration = Duration::from_millis(250);

    fn no_a11y() -> bool {
        static DISABLED: OnceLock<bool> = OnceLock::new();
        *DISABLED.get_or_init(|| morf_value::env::debug("no_a11y"))
    }

    struct Adapter {
        accessibility: Accessibility,
        built_revision: Option<u64>,
        built_at: Option<Instant>,
        focus_dirty: bool,
    }

    #[derive(Default)]
    pub struct A11ySurfaces {
        adapters: HashMap<NodeHandle, Adapter>,
        roots: Vec<NodeHandle>,
    }

    impl A11ySurfaces {
        pub fn window_focus(&mut self, root: NodeHandle, focused: bool) {
            if let Some(adapter) = self.adapters.get_mut(&root) {
                adapter.accessibility.set_window_focused(focused);
                adapter.focus_dirty = true;
            }
        }

        pub fn turn(
            &mut self,
            runtime: &mut Runtime,
            state: &SurfaceEventState,
            name: &str,
            painted: bool,
        ) -> bool {
            if no_a11y() {
                return false;
            }
            if self.adapters.is_empty() && !state.has_primary && state.windows.is_empty() {
                return false;
            }
            self.roots.clear();
            if state.has_primary {
                self.roots.push(state.primary_root);
            }
            self.roots.extend(state.windows.values().map(|s| s.root));
            self.adapters.retain(|root, _| self.roots.contains(root));
            let mut acted = false;
            for &root in &self.roots {
                let adapter = self.adapters.entry(root).or_insert_with(|| Adapter {
                    accessibility: Accessibility::new({
                        let waker = morf_io::waker();
                        Arc::new(move || waker.wake())
                    }),
                    built_revision: None,
                    built_at: None,
                    focus_dirty: false,
                });
                for request in adapter.accessibility.take_requests() {
                    let (action, value) = match request.kind {
                        RequestKind::Focus => ("focus", None),
                        RequestKind::Click => ("click", None),
                        RequestKind::Increment => ("increment", None),
                        RequestKind::Decrement => ("decrement", None),
                        RequestKind::Expand => ("expand", None),
                        RequestKind::Collapse => ("collapse", None),
                        RequestKind::ScrollIntoView => ("scroll_into_view", None),
                        RequestKind::SetNumber(n) => ("set_value", Some(IpcValue::Number(n))),
                        RequestKind::SetText(t) => ("set_value", Some(IpcValue::String(t))),
                    };
                    let node = morf_scene::NodeHandle::from_bits(request.node);
                    acted |= runtime.accessible_action(root, node, action, value);
                }
            }
            let moving = runtime.has_motion();
            for &root in &self.roots {
                let Some(adapter) = self.adapters.get_mut(&root) else {
                    continue;
                };
                if !adapter.accessibility.wants_tree() {
                    adapter.built_revision = None;
                    adapter.focus_dirty = false;
                    continue;
                }
                let revision = runtime.scene_revision();
                let fresh = adapter.accessibility.is_fresh()
                    || adapter.built_revision.is_none()
                    || adapter.focus_dirty;
                if moving
                    && !fresh
                    && adapter
                        .built_at
                        .is_some_and(|at| at.elapsed() < LAYOUT_STALE)
                {
                    continue;
                }
                let stale = painted
                    && adapter
                        .built_at
                        .is_none_or(|at| at.elapsed() >= LAYOUT_STALE);
                if !fresh && !stale && adapter.built_revision == Some(revision) {
                    continue;
                }
                let layout = if state.has_primary && root == state.primary_root {
                    Some(&*state.layout)
                } else {
                    state
                        .windows
                        .values()
                        .find(|s| s.root == root)
                        .and_then(|s| s.layout.as_deref())
                };
                let Some(layout) = layout else { continue };
                let nodes = {
                    let scene = runtime.scene();
                    scene.accessible_tree(root, "window", name, &|node| {
                        layout
                            .surface_rect(&scene, node)
                            .map(|g| (g.x, g.y, g.width, g.height))
                    })
                };
                adapter.accessibility.update(&nodes);
                adapter.built_revision = Some(revision);
                adapter.built_at = Some(Instant::now());
                adapter.focus_dirty = false;
            }
            acted
        }
    }
}

#[cfg(feature = "a11y")]
pub use live::A11ySurfaces;

/// With no `a11y` feature: nothing, at no cost.
#[cfg(not(feature = "a11y"))]
#[derive(Default)]
pub struct A11ySurfaces;

#[cfg(not(feature = "a11y"))]
impl A11ySurfaces {
    pub fn window_focus(&mut self, _root: NodeHandle, _focused: bool) {}

    pub fn turn(
        &mut self,
        _runtime: &mut Runtime,
        _state: &SurfaceEventState,
        _name: &str,
        _painted: bool,
    ) -> bool {
        false
    }
}
