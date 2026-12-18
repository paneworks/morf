//! Per-node event handler table and pointer watch state.

use std::collections::HashSet;

use morf_scene::{FastMap, NodeHandle};

use super::{PointerWatch, UiEvent};
use crate::Handler;

#[derive(Default)]
pub struct Events {
    handlers: FastMap<NodeHandle, Vec<(UiEvent, Handler)>>,
    count: usize,
    pub pointer_watch: PointerWatch,
}

impl Events {
    /// Sets `node`'s handler for `event`, or clears it with `None`.
    pub fn set(&mut self, node: NodeHandle, event: UiEvent, handler: Option<Handler>) {
        match handler {
            Some(handler) => {
                let entries = self.handlers.entry(node).or_default();
                if let Some(existing) = entries.iter_mut().find(|(kind, _)| *kind == event) {
                    existing.1 = handler;
                } else {
                    entries.push((event, handler));
                    self.count += 1;
                }
            }
            None => {
                if let Some(entries) = self.handlers.get_mut(&node) {
                    if let Some(pos) = entries.iter().position(|(kind, _)| *kind == event) {
                        entries.swap_remove(pos);
                        self.count -= 1;
                    }
                    if entries.is_empty() {
                        self.handlers.remove(&node);
                    }
                }
            }
        }
    }

    pub fn handler(&self, node: NodeHandle, event: UiEvent) -> Option<Handler> {
        self.handlers
            .get(&node)?
            .iter()
            .find_map(|(kind, h)| (*kind == event).then(|| h.clone()))
    }

    pub fn has(&self, node: NodeHandle, event: UiEvent) -> bool {
        self.handlers
            .get(&node)
            .is_some_and(|entries| entries.iter().any(|(kind, _)| *kind == event))
    }

    /// Whether `node` has a handler for key presses or releases.
    pub fn handles_keys(&self, node: NodeHandle) -> bool {
        self.handlers.get(&node).is_some_and(|entries| {
            entries
                .iter()
                .any(|(kind, _)| matches!(kind, UiEvent::KeyPressed | UiEvent::KeyReleased))
        })
    }

    /// Total number of registered event handlers.
    pub fn len(&self) -> usize {
        self.count
    }

    pub fn is_empty(&self) -> bool {
        self.count == 0
    }

    /// Drops handlers and pointer watches for `removed` nodes in O(k_removed).
    pub fn forget(&mut self, removed: &HashSet<NodeHandle>) {
        for node in removed {
            if let Some(entries) = self.handlers.remove(node) {
                self.count -= entries.len();
            }
            self.pointer_watch.forget(*node);
        }
    }
}
