//! The reactive scheduler: the graph of signals and effects, the mirror of
//! signal values handlers read, the effects a configuration declared, and
//! the flush that re-runs whatever its writes made dirty.
//!
//! A flush is driven one effect at a time -- [`Reactive::begin_flush`],
//! then [`Reactive::next_effect`] and [`Reactive::complete_effect`] around
//! each effect's evaluation, then [`Reactive::finish_flush`] -- with the
//! graph left in place between the steps. An effect is a handler, and a
//! handler may create signals or effects of its own while it runs (the first
//! `require` of a module that holds state does), so the graph has to be
//! where the handler can reach it, and the caller owns the evaluation.

use std::collections::HashSet;

use morf_scene::reactive::{EffectCapture, EffectId, Flush, Graph, PendingEffect, SignalId};
use morf_scene::{FastMap, NodeHandle};
use morf_value::IpcValue;

use crate::Handler;

mod access;
pub use access::GRAPH_RUNNING;

/// What a flush step fails with when the graph is not where it belongs.
const GRAPH_AWAY: &str = "reactive graph left its place during a flush";

/// A node property an effect drives.
#[derive(Clone)]
pub struct PropertySink {
    pub node: NodeHandle,
    pub property: String,
}

/// What an effect's result goes to, when it is a binding.
#[derive(Clone)]
pub enum EffectSink {
    Property(PropertySink),
    State(NodeHandle),
    /// A `loop` binding: what it returns is the node's loops.
    Loop(NodeHandle),
    /// A claim's condition or one of its targets (`ui.claims`).
    Claim(ClaimSink),
    /// A memoized derived signal (`morf.computed`).
    Computed(SignalId),
}

/// The input of a claim on `node` an effect gives.
#[derive(Clone)]
pub struct ClaimSink {
    pub node: NodeHandle,
    pub claim: crate::animation::claims::ClaimId,
    pub input: ClaimInput,
}

/// A claim's condition, or its target for one property.
#[derive(Clone)]
pub enum ClaimInput {
    Condition,
    Target(String),
}

/// One effect a configuration declared: a binding or a free-standing
/// effect.
#[derive(Clone)]
pub struct Effect {
    pub handler: Handler,
    pub sink: Option<EffectSink>,
    /// The node whose removal ends an effect given an owner.
    pub owner: Option<NodeHandle>,
}

/// Returns the node owning or targeted by an effect, if any.
pub(crate) fn effect_node(effect: &Effect) -> Option<NodeHandle> {
    match &effect.sink {
        Some(EffectSink::Property(sink)) => Some(sink.node),
        Some(EffectSink::State(node) | EffectSink::Loop(node)) => Some(*node),
        Some(EffectSink::Claim(sink)) => Some(sink.node),
        Some(EffectSink::Computed(_)) | None => effect.owner,
    }
}

/// The reactive graph and effect registry.
#[derive(Default)]
pub struct Reactive {
    graph: Option<Graph<IpcValue>>,
    effect_ids: FastMap<u64, EffectId>,
    dead_effects: Vec<EffectId>,
    dead_signals: Vec<SignalId>,
    pending_effects: Vec<(u64, String)>,
    flushing: bool,
    batch_depth: u32,
    effects: FastMap<u64, Effect>,
    effects_by_node: FastMap<NodeHandle, Vec<u64>>,
    errors: crate::effect_errors::EffectErrors,
}

/// A flush under way.
pub struct FlushRun {
    flush: Flush<IpcValue>,
    /// Fuel left for this flush's effects, in whatever unit the evaluator
    /// counts.
    pub remaining: u64,
}

impl Reactive {
    /// A scheduler over a fresh graph.
    pub fn new(graph: Graph<IpcValue>) -> Self {
        Self {
            graph: Some(graph),
            ..Self::default()
        }
    }

    /// Hands the graph what removed nodes left behind, when it is here to
    /// take them; while a flush runs they wait for the next call.
    pub fn collect_garbage(&mut self) {
        if self.flushing || !self.has_garbage() {
            return;
        }
        let Some(graph) = self.graph.as_mut() else {
            return;
        };
        for effect in self.dead_effects.drain(..) {
            graph.remove_effect(effect);
        }
        for signal in self.dead_signals.drain(..) {
            graph.remove_signal(signal);
        }
    }

    /// Hands effect `token` to the graph, or, while a flush holds it,
    /// queues it for [`Self::register_pending_effects`]. Either way the
    /// effect runs on the next flush.
    pub fn register_external_effect(&mut self, token: u64, name: String) {
        match self.graph.as_mut() {
            Some(graph) => {
                let id = graph.external_effect(name, token);
                self.effect_ids.insert(token, id);
            }
            None => self.pending_effects.push((token, name)),
        }
    }

    /// Registers the effects queued while a flush held the graph, skipping
    /// any whose owner was removed in the meantime. Returns how many were
    /// registered; nothing happens while the graph is still away.
    pub fn register_pending_effects(&mut self) -> usize {
        if self.graph.is_none() || self.pending_effects.is_empty() {
            return 0;
        }
        let pending = std::mem::take(&mut self.pending_effects);
        let mut registered = 0;
        for (token, name) in pending {
            if !self.effects.contains_key(&token) {
                continue;
            }
            self.register_external_effect(token, name);
            registered += 1;
        }
        registered
    }

    /// Starts a flush with `fuel` for its effects. Nothing to run (`None`)
    /// when one is already under way: whatever it would have run is dirty
    /// in the graph, and the flush under way drains it.
    pub fn begin_flush(&mut self, fuel: u64) -> Result<Option<FlushRun>, String> {
        if self.flushing {
            return Ok(None);
        }
        if self.graph.is_none() {
            return Err("reactive graph unavailable".to_owned());
        }
        self.flushing = true;
        Ok(Some(FlushRun {
            flush: Flush::default(),
            remaining: fuel,
        }))
    }

    /// The next effect the flush has to run, if any.
    pub fn next_effect(&mut self, run: &mut FlushRun) -> Result<Option<PendingEffect>, String> {
        self.graph
            .as_mut()
            .ok_or(GRAPH_AWAY)?
            .next_effect(&mut run.flush)
            .map_err(|error| error.to_string())
    }

    /// Records how an effect's run went.
    pub fn complete_effect(
        &mut self,
        run: &mut FlushRun,
        pending: PendingEffect,
        capture: EffectCapture<IpcValue>,
        outcome: Result<(), String>,
    ) -> Result<(), String> {
        self.graph.as_mut().ok_or(GRAPH_AWAY)?.complete_effect(
            &mut run.flush,
            pending,
            capture,
            outcome,
        );
        Ok(())
    }

    /// Finishes a flush and returns any per-effect errors collected.
    pub fn finish_flush(
        &mut self,
        run: FlushRun,
        stepped: Result<(), String>,
    ) -> Result<Vec<(String, String)>, String> {
        let result = stepped.map(|()| run.flush.finish());
        self.flushing = false;
        result.map(|report| {
            report
                .errors
                .into_iter()
                .map(|error| (error.effect, error.message))
                .collect()
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_flush_asked_for_inside_one_has_nothing_of_its_own_to_run() {
        let mut reactive = Reactive::new(Graph::default());
        let mut run = reactive
            .begin_flush(1_000)
            .unwrap()
            .expect("nothing under way");
        assert!(reactive.begin_flush(1_000).unwrap().is_none());
        assert!(reactive.next_effect(&mut run).unwrap().is_none());
        reactive.finish_flush(run, Ok(())).unwrap();
        assert!(!reactive.flushing);
        assert!(reactive.begin_flush(1_000).unwrap().is_some());
    }

    #[test]
    fn effects_queued_while_the_graph_was_away_register_only_if_still_wanted() {
        let mut reactive = Reactive::default();
        reactive.register_external_effect(1, "gone".into());
        reactive.register_external_effect(2, "kept".into());
        assert_eq!(
            reactive.register_pending_effects(),
            0,
            "the graph is still away"
        );
        reactive.graph = Some(Graph::default());
        reactive.effects.insert(
            2,
            Effect {
                handler: Handler::new(
                    crate::HandlerId(2),
                    std::rc::Rc::new(Nowhere) as std::rc::Rc<dyn crate::HandlerRegistry>,
                ),
                sink: None,
                owner: None,
            },
        );
        assert_eq!(reactive.register_pending_effects(), 1);
        assert!(reactive.effect_ids.contains_key(&2) && !reactive.effect_ids.contains_key(&1));
    }

    #[test]
    fn batch_depth_tracks_nesting_and_garbage_check_is_accurate() {
        let mut reactive = Reactive::new(Graph::default());
        assert!(!reactive.in_batch());
        assert!(!reactive.has_garbage());
        reactive.begin_batch();
        reactive.begin_batch();
        assert_eq!(reactive.batch_depth(), 2);
        assert!(reactive.in_batch());
        assert!(!reactive.end_batch());
        assert!(reactive.in_batch());
        assert!(reactive.end_batch());
        assert!(!reactive.in_batch());
        let id = reactive.signal("x", IpcValue::Integer(1)).unwrap();
        reactive.forget_signals([id].into_iter().collect());
        assert!(reactive.has_garbage());
        reactive.collect_garbage();
        assert!(!reactive.has_garbage());
    }

    struct Nowhere;

    impl crate::HandlerRegistry for Nowhere {
        fn release(&self, _: crate::HandlerId) {}
        fn as_any(&self) -> &dyn std::any::Any {
            self
        }
    }
}

/// Reported by the host runtime's `resource_stats` method.
#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct ResourceStats {
    pub nodes: usize,
    pub scene_signals: usize,
    pub graph_signals: usize,
    pub graph_effects: usize,
    pub bindings: usize,
    pub tracked_signals: usize,
    pub handlers: usize,
}

impl Reactive {
    /// Drops all bindings and owned effects associated with `removed` nodes in O(k).
    pub fn forget_effects_of(&mut self, removed: &HashSet<NodeHandle>) {
        for node in removed {
            if let Some(tokens) = self.effects_by_node.remove(node) {
                for token in tokens {
                    self.effects.remove(&token);
                    if let Some(id) = self.effect_ids.remove(&token) {
                        self.dead_effects.push(id);
                    }
                }
            }
        }
    }

    /// Queues removed signals for cleanup on the next garbage collection pass.
    pub fn forget_signals(&mut self, dead: HashSet<SignalId>) {
        if dead.is_empty() {
            return;
        }
        self.dead_signals.extend(dead);
    }
}

impl Reactive {
    /// Removes an effect by token and schedules graph cleanup.
    pub fn dispose_effect(&mut self, token: u64) -> bool {
        let Some(removed) = self.effects.remove(&token) else {
            return false;
        };
        if let Some(node) = effect_node(&removed)
            && let Some(tokens) = self.effects_by_node.get_mut(&node)
        {
            if let Some(pos) = tokens.iter().position(|&id| id == token) {
                tokens.swap_remove(pos);
            }
            if tokens.is_empty() {
                self.effects_by_node.remove(&node);
            }
        }
        if let Some(id) = self.effect_ids.remove(&token) {
            self.dead_effects.push(id);
        }
        true
    }
}
