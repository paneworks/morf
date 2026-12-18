//! Handler nesting, deferred flushes, active effect capture, and node property
//! signal tracking.

use std::collections::HashSet;

use morf_scene::reactive::SignalId;
use morf_scene::{FastMap, FastSet, NodeHandle};

use crate::layout::{LAYOUT_POSITION, LAYOUT_SIZE};
use crate::states::Capture;

/// A node property read by a binding: `(node, property, is_target)`.
pub type PropertyKey = (NodeHandle, String, bool);

/// Tracked entry stored per node in the reverse index.
struct TrackedProperty {
    property: String,
    target: bool,
    signal: SignalId,
    graph_name: Option<String>,
}

/// The reads of an effect when an untracked span began.
pub struct UntrackMark {
    reads: HashSet<SignalId>,
    property_reads: HashSet<PropertyKey>,
    model_reads: usize,
}

#[derive(Default)]
pub struct Tracking {
    handler_depth: u32,
    flush_pending: bool,
    capture: Option<Capture>,
    untracked: Vec<Option<UntrackMark>>,
    effect_runs: u64,
    next_effect: u64,
    /// Tracked property signals indexed by owning node for O(1) gating and O(k) disposal.
    by_node: FastMap<NodeHandle, Vec<TrackedProperty>>,
    /// Nodes whose `layout_*` properties are watched: `(node, is_size)`.
    layout_watched: FastSet<(NodeHandle, bool)>,
    /// Current-value property signals indexed by graph name.
    property_names: FastMap<String, (NodeHandle, String)>,
}

impl Tracking {
    /// Marks a handler frame as entered.
    pub fn enter_handler(&mut self) {
        self.handler_depth += 1;
    }

    /// Leaves a handler frame, returning whether a deferred flush is due.
    pub fn leave_handler(&mut self) -> bool {
        self.handler_depth = self.handler_depth.saturating_sub(1);
        self.take_flush()
    }

    /// Whether a handler is currently on the stack.
    pub fn in_handler(&self) -> bool {
        self.handler_depth > 0
    }

    /// Number of active handler frames on the stack.
    pub fn handler_depth(&self) -> u32 {
        self.handler_depth
    }

    /// Records that a reactive flush is needed once handlers return.
    pub fn defer_flush(&mut self) {
        self.flush_pending = true;
    }

    /// Whether a flush is deferred.
    pub fn flush_pending(&self) -> bool {
        self.flush_pending
    }

    /// Clears a pending deferred flush.
    pub fn cancel_flush(&mut self) {
        self.flush_pending = false;
    }

    /// Consumes the deferred flush flag if no handler is active.
    pub fn take_flush(&mut self) -> bool {
        self.handler_depth == 0 && std::mem::take(&mut self.flush_pending)
    }

    /// Returns the active effect capture, if any.
    pub fn capture(&mut self) -> Option<&mut Capture> {
        self.capture.as_mut()
    }

    /// Starts an untracked span within the active capture.
    pub fn begin_untrack(&mut self) {
        let mark = self.capture.as_ref().map(|c| UntrackMark {
            reads: c.reads.clone(),
            property_reads: c.property_reads.clone(),
            model_reads: c.model_reads.len(),
        });
        self.untracked.push(mark);
    }

    /// Ends the most recent untracked span, restoring reads from its start.
    pub fn end_untrack(&mut self) -> bool {
        let Some(mark) = self.untracked.pop() else {
            return false;
        };
        if let (Some(mark), Some(capture)) = (mark, self.capture.as_mut()) {
            capture.reads = mark.reads;
            capture.property_reads = mark.property_reads;
            capture.model_reads.truncate(mark.model_reads);
        }
        true
    }

    /// Whether an effect capture is currently active.
    pub fn capturing(&self) -> bool {
        self.capture.is_some()
    }

    /// Begins capturing reads and writes for an effect evaluation.
    pub fn begin_capture(&mut self) {
        self.capture = Some(Capture::default());
        self.effect_runs = self.effect_runs.saturating_add(1);
    }

    /// Finishes the active capture and returns what was recorded.
    pub fn end_capture(&mut self) -> Capture {
        self.untracked.clear();
        self.capture.take().unwrap_or_default()
    }

    /// Total number of effect evaluations started.
    pub fn effect_runs(&self) -> u64 {
        self.effect_runs
    }

    /// Allocates the next unique effect token.
    pub fn next_effect_token(&mut self) -> u64 {
        let token = self.next_effect;
        self.next_effect = self.next_effect.wrapping_add(1);
        token
    }

    /// Looks up a tracked property signal by key.
    pub fn property_signal(&self, key: &PropertyKey) -> Option<SignalId> {
        self.property_signal_for(key.0, &key.1, key.2)
    }

    /// Looks up a tracked property signal without allocating a `String` key.
    pub fn property_signal_for(
        &self,
        node: NodeHandle,
        property: &str,
        target: bool,
    ) -> Option<SignalId> {
        self.by_node.get(&node)?.iter().find_map(|entry| {
            (entry.target == target && entry.property == property).then_some(entry.signal)
        })
    }

    /// Records the signal created for a node property.
    pub fn track_property(&mut self, key: PropertyKey, signal: SignalId, name: String) {
        let (node, property, target) = key;
        let graph_name = if !target {
            self.property_names
                .insert(name.clone(), (node, property.clone()));
            Some(name)
        } else {
            None
        };
        if property == LAYOUT_SIZE {
            self.layout_watched.insert((node, true));
        } else if property == LAYOUT_POSITION {
            self.layout_watched.insert((node, false));
        }
        let entries = self.by_node.entry(node).or_default();
        if let Some(existing) = entries
            .iter_mut()
            .find(|entry| entry.target == target && entry.property == property)
        {
            existing.signal = signal;
            existing.graph_name = graph_name;
        } else {
            entries.push(TrackedProperty {
                property,
                target,
                signal,
                graph_name,
            });
        }
    }

    /// Iterates over all tracked `(node, property)` pairs.
    pub fn tracked_properties(&self) -> impl Iterator<Item = (NodeHandle, &str)> {
        self.by_node.iter().flat_map(|(node, entries)| {
            entries
                .iter()
                .map(move |entry| (*node, entry.property.as_str()))
        })
    }

    /// Iterates over nodes with tracked layout properties as `(node, is_size)`.
    pub fn layout_watched(&self) -> &FastSet<(NodeHandle, bool)> {
        &self.layout_watched
    }

    /// Looks up the `(node, property)` associated with a current-value signal name.
    pub fn property_named(&self, name: &str) -> Option<&(NodeHandle, String)> {
        self.property_names.get(name)
    }

    /// Drops tracked property signals for `removed` nodes in O(k_removed).
    pub fn forget_nodes(&mut self, removed: &HashSet<NodeHandle>) -> HashSet<SignalId> {
        let mut dead = HashSet::new();
        for node in removed {
            self.layout_watched.remove(&(*node, false));
            self.layout_watched.remove(&(*node, true));
            if let Some(entries) = self.by_node.remove(node) {
                for entry in entries {
                    dead.insert(entry.signal);
                    if let Some(name) = entry.graph_name {
                        self.property_names.remove(&name);
                    }
                }
            }
        }
        dead
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_flush_waits_for_the_outermost_handler() {
        let mut tracking = Tracking::default();
        tracking.enter_handler();
        tracking.enter_handler();
        tracking.defer_flush();
        assert!(!tracking.leave_handler());
        assert!(tracking.leave_handler());
        assert!(!tracking.take_flush());
    }

    #[test]
    fn a_capture_counts_its_run() {
        let mut tracking = Tracking::default();
        tracking.begin_capture();
        assert!(tracking.capturing());
        tracking.end_capture();
        assert!(!tracking.capturing());
        assert_eq!(tracking.effect_runs(), 1);
        assert_eq!(tracking.next_effect_token(), 0);
        assert_eq!(tracking.next_effect_token(), 1);
    }
}
