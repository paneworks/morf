//! Signal and effect accessors reading directly from the reactive graph.

use std::borrow::Cow;

use morf_scene::NodeHandle;
use morf_scene::reactive::{Graph, SignalId};
use morf_value::IpcValue;

use super::{Effect, EffectSink, Reactive, effect_node};
use crate::effect_errors::EffectErrors;

/// Error message when a write finds the graph unavailable.
pub const GRAPH_RUNNING: &str = "reactive graph is already running";

impl Reactive {
    /// Returns the reactive graph when available.
    pub fn graph(&self) -> Option<&Graph<IpcValue>> {
        self.graph.as_ref()
    }

    /// Allocates a signal in the graph holding `value`.
    pub fn signal(
        &mut self,
        name: impl Into<Cow<'static, str>>,
        value: IpcValue,
    ) -> Option<SignalId> {
        Some(self.graph.as_mut()?.signal(name, value))
    }

    /// Reads the current value of `signal` directly from the graph.
    pub fn value(&self, signal: SignalId) -> Option<&IpcValue> {
        if !self.dead_signals.is_empty() && self.dead_signals.contains(&signal) {
            return None;
        }
        self.graph.as_ref()?.read(signal).ok()
    }

    /// Reads the monotonic write revision of `signal` directly from the graph.
    pub fn revision(&self, signal: SignalId) -> Option<u64> {
        if !self.dead_signals.is_empty() && self.dead_signals.contains(&signal) {
            return None;
        }
        self.graph.as_ref()?.revision(signal).ok()
    }

    /// Writes `value` into `signal` through the graph.
    pub fn write(&mut self, signal: SignalId, value: IpcValue) -> Result<(), String> {
        self.graph
            .as_mut()
            .ok_or(GRAPH_RUNNING)?
            .write(signal, value)
            .map(|_| ())
            .map_err(|error| error.to_string())
    }

    /// Writes `value` into `signal` if the graph is available, returning whether it succeeded.
    pub fn try_write(&mut self, signal: SignalId, value: IpcValue) -> bool {
        self.graph
            .as_mut()
            .is_some_and(|graph| graph.write(signal, value).is_ok())
    }

    /// Writes `value` into `signal` if it differs from the current value, returning whether it changed.
    pub fn update(&mut self, signal: SignalId, value: IpcValue) -> bool {
        self.graph
            .as_mut()
            .is_some_and(|graph| graph.write(signal, value).unwrap_or(false))
    }

    /// Writes `value` into `signal` when the graph is available, ignoring a missing graph.
    pub fn force(&mut self, signal: SignalId, value: IpcValue) -> Result<(), String> {
        match self.graph.as_mut() {
            Some(graph) => graph
                .write(signal, value)
                .map(|_| ())
                .map_err(|error| error.to_string()),
            None => Ok(()),
        }
    }

    /// Signals queued for removal on the next garbage collection pass.
    #[cfg(test)]
    pub(crate) fn dead_signals(&self) -> &[SignalId] {
        &self.dead_signals
    }

    /// Number of live signals currently tracked by the graph.
    pub fn signal_count(&self) -> usize {
        self.graph
            .as_ref()
            .map_or(0, Graph::signal_count)
            .saturating_sub(self.dead_signals.len())
    }

    /// Whether a flush is currently in progress.
    pub fn is_flushing(&self) -> bool {
        self.flushing
    }

    /// Increments the active reactive batch nesting depth.
    pub fn begin_batch(&mut self) {
        self.batch_depth = self.batch_depth.saturating_add(1);
    }

    /// Decrements the batch nesting depth and reports whether the outermost batch exited.
    pub fn end_batch(&mut self) -> bool {
        self.batch_depth = self.batch_depth.saturating_sub(1);
        self.batch_depth == 0
    }

    /// Whether a reactive batch is currently active.
    pub fn in_batch(&self) -> bool {
        self.batch_depth > 0
    }

    /// Current reactive batch nesting depth.
    pub fn batch_depth(&self) -> u32 {
        self.batch_depth
    }

    /// Whether any dead effects or signals await graph garbage collection.
    pub fn has_garbage(&self) -> bool {
        !self.dead_effects.is_empty() || !self.dead_signals.is_empty()
    }

    /// Registers effect metadata for `token` and indexes it by node.
    pub fn add_effect(&mut self, token: u64, effect: Effect) {
        if let Some(node) = effect_node(&effect) {
            self.effects_by_node.entry(node).or_default().push(token);
        }
        self.effects.insert(token, effect);
    }

    /// Returns effect tokens driving `property` on `node` in O(k_node).
    pub fn property_effect_tokens(&self, node: NodeHandle, property: &str) -> Vec<u64> {
        let Some(tokens) = self.effects_by_node.get(&node) else {
            return Vec::new();
        };
        tokens
            .iter()
            .copied()
            .filter(|token| {
                matches!(
                    self.effects.get(token).and_then(|effect| effect.sink.as_ref()),
                    Some(EffectSink::Property(sink)) if sink.property == property
                )
            })
            .collect()
    }

    /// Returns effect metadata for `token`.
    pub fn effect(&self, token: u64) -> Option<&Effect> {
        self.effects.get(&token)
    }

    /// Iterates over all declared effects by token.
    pub fn effects(&self) -> impl Iterator<Item = (u64, &Effect)> {
        self.effects.iter().map(|(token, effect)| (*token, effect))
    }

    /// Number of declared effects.
    pub fn effect_count(&self) -> usize {
        self.effects.len()
    }

    /// Returns recorded effect errors.
    pub fn errors(&self) -> &EffectErrors {
        &self.errors
    }

    pub fn errors_mut(&mut self) -> &mut EffectErrors {
        &mut self.errors
    }
}
