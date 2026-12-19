//! Views that follow their models, once a frame.

use crate::{runtime::views::*, vm::types::*};

impl Runtime {
    /// Reconciles every view whose model changed since the last frame.
    ///
    /// Returns whether any did, which is a reason to repaint.
    pub(crate) fn sync_pending_views(&mut self) -> bool {
        let mut changed = false;
        // Views follow their models. A model that changed since the last frame
        // reconciles its delegates here, keyed by item identity, so a
        // `Repeater` whose model was replaced adds, drops and moves rows
        // rather than showing the list it was built from. Scrolling views
        // keep their current offset; `morf.sync_view` remains the way to
        // move it.
        let pending_views = self
            .reactive
            .borrow()
            .views()
            .iter()
            .filter(|(_, view)| view.needs_sync())
            .map(|(node, _)| *node)
            .collect::<Vec<_>>();
        let mut touched_models = Vec::new();
        for node in pending_views {
            let Some(mut view) = self.reactive.borrow_mut().views_mut().remove(&node) else {
                continue;
            };
            let offset = view.view.offset();
            let model = std::rc::Rc::clone(&view.model);
            let result = self.lua.enter(|ctx| {
                reconcile_lua_view_shared(&self.reactive, ctx, self.limits, node, offset, &mut view)
            });
            self.reactive.borrow_mut().views_mut().insert(node, view);
            touched_models.push(model);
            match result {
                Ok(_) => changed = true,
                Err(error) => self
                    .reactive
                    .borrow_mut()
                    .log(LogLevel::Warn, format!("view: {error}")),
            }
        }
        for model in touched_models {
            model.borrow_mut().clear_changes();
        }
        // The rows that went, and whatever was inside them.
        self.lua.enter(|ctx| {
            crate::api::ui::bindings::run_destroyed_hooks(&self.reactive, ctx, self.limits)
        });
        changed
    }
}
