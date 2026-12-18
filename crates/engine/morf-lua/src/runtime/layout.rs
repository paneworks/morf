//! What a frame's layout tells the configuration.
//!
//! Split from the service loop at the line gate. Once a surface is laid
//! out, the resolved geometry feeds transform watchers, popup anchors, and
//! the bindings that read `layout_x` and its kin.

use morf_layout::{Layout, Size, TextMeasurer};
use morf_scene::NodeHandle;

use crate::{api::ui::bindings::*, api::ui::scene::*, vm::types::*};

pub use morf_runtime::layout::SettledLayout;

impl Runtime {
    /// Lays `root` out until the bindings that read the layout agree with it.
    ///
    /// A binding on `layout_width` and its kin hears about a frame only after
    /// the frame: the first layout moves a node, [`Runtime::observe_layout`]
    /// flushes the bindings that read it, and those may move something else.
    /// A running shell converges over successive frames; a one-shot render
    /// (a benchmark, a picture) has to do the same passes up front or it
    /// draws the first, misplaced one. Stops once a pass leaves the scene's
    /// layout revision where it was, or after `max_passes` (at least one).
    pub fn settle_layout(
        &mut self,
        root: NodeHandle,
        available: Size,
        text: &mut impl TextMeasurer,
        max_passes: usize,
    ) -> Result<SettledLayout, String> {
        let max_passes = max_passes.max(1);
        let mut passes = 0;
        loop {
            let layout = self.compute_layout(root, available, text)?;
            passes += 1;
            let before = self.scene().layout_revision_of(root);
            self.observe_layout(&layout);
            let stable = self.scene().layout_revision_of(root) == before;
            if stable || passes >= max_passes {
                return Ok(SettledLayout {
                    layout,
                    passes,
                    stable,
                });
            }
        }
    }

    /// Tells every stretching node in a frame's layout where it is, so its
    /// spring steps before the frame is painted.
    ///
    /// Between layout and paint, on every frame — not only a fresh layout's:
    /// a node sliding on `translate_x` moves without its layout changing.
    /// Free when nothing in the scene stretches.
    pub fn observe_stretch(&mut self, layout: &Layout) {
        self.reactive.borrow_mut().observe_stretch(layout);
    }

    /// Updates native transform watchers from one rendered surface layout.
    ///
    /// Also where a binding on `layout_width` and its kin hears that the
    /// frame moved its node: every node such a binding read is checked
    /// against the geometry it had, and the changed ones are flushed here,
    /// since nothing else would until the next event. A `ui.Layout` whose
    /// functions read one is laid out again on the next frame.
    pub fn observe_layout(&mut self, layout: &Layout) -> bool {
        self.observe_layout_with(layout, true)
    }

    /// Observes a rendered layout, reusing its geometry when the host reused
    /// the layout unchanged. Transform watchers still observe the scene on
    /// every frame: translation, rotation and stretch do not require layout.
    pub fn observe_layout_with(&mut self, layout: &Layout, geometry_changed: bool) -> bool {
        let moved = if geometry_changed {
            let state = self.reactive.borrow();
            let watched = state.tracking().layout_watched();
            if watched.is_empty() && state.layout_hooks().read_properties().next().is_none() {
                Vec::new()
            } else {
                let mut moved = morf_runtime::layout::moved_nodes(
                    watched
                        .iter()
                        .map(|&(node, is_size)| {
                            (
                                node,
                                if is_size {
                                    LAYOUT_SIZE
                                } else {
                                    LAYOUT_POSITION
                                },
                            )
                        })
                        .chain(state.layout_hooks().read_properties()),
                    layout,
                    state.transform_tracker(),
                );
                if moved.len() > 1 {
                    let mut seen = morf_scene::FastSet::default();
                    moved.retain(|entry| seen.insert(*entry));
                }
                moved
            }
        } else {
            Vec::new()
        };
        let mut state = self.reactive.borrow_mut();
        if geometry_changed {
            state.transform_tracker_mut().update(layout);
        }
        for (node, which) in &moved {
            let _ = bump_property_signal(&mut state, *node, which, false);
        }
        drop(state);
        if !moved.is_empty()
            && let Err(message) = self
                .lua
                .enter(|ctx| flush_reactive(&self.reactive, ctx, self.limits))
        {
            self.reactive
                .borrow_mut()
                .log(LogLevel::Warn, format!("layout binding: {message}"));
        }
        self.place_overlays(layout);
        let mut state = self.reactive.borrow_mut();
        state.place_popup_anchors();
        let (watchers, engine) = state.transform_watchers_and_engine();
        let (changed, errors) = watchers.observe(engine.scene(), engine.transform_tracker());
        for error in errors {
            state.log(LogLevel::Warn, error);
        }
        changed
    }
}
