//! Flushing the graph: batches of writes, and dirty effects drained in
//! dependency depth order.

use super::*;

#[derive(Clone, Copy, Debug)]
enum TraceEntry {
    Effect(EffectId),
    Signal(SignalId),
}

/// A flush under way, driven one effect at a time.
#[derive(Debug)]
pub struct Flush<T> {
    report: FlushReport,
    runs: FastMap<EffectId, usize>,
    trace: VecDeque<TraceEntry>,
    originals: FastMap<SignalId, (T, Option<EffectId>)>,
}

impl<T> Default for Flush<T> {
    fn default() -> Self {
        Self {
            report: FlushReport::default(),
            runs: FastMap::default(),
            trace: VecDeque::new(),
            originals: FastMap::default(),
        }
    }
}

impl<T> Flush<T> {
    /// Returns the accumulated runs and recoverable errors for this flush.
    pub fn finish(self) -> FlushReport {
        self.report
    }
}

/// One effect handed out by [`Graph::next_effect`], to be evaluated and
/// returned through [`Graph::complete_effect`].
#[derive(Clone, Copy, Debug)]
pub struct PendingEffect {
    effect: EffectId,
    token: u64,
}

impl PendingEffect {
    /// The graph handle for this effect.
    pub fn effect(&self) -> EffectId {
        self.effect
    }

    /// The opaque token the effect was registered with.
    pub fn token(&self) -> u64 {
        self.token
    }
}

impl<T: Clone + PartialEq + 'static> Graph<T> {
    /// Applies one event's writes and drains them in a single recompute pass.
    pub fn batch(
        &mut self,
        update: impl FnOnce(&mut Self) -> Result<(), GraphError>,
    ) -> Result<FlushReport, GraphError> {
        self.batch_external(
            |token, _| Err(format!("no evaluator for external effect {token}")),
            update,
        )
    }

    /// Applies several writes as one and then drains, delegating evaluation.
    pub fn batch_external<F>(
        &mut self,
        evaluate: F,
        update: impl FnOnce(&mut Self) -> Result<(), GraphError>,
    ) -> Result<FlushReport, GraphError>
    where
        F: for<'a> FnMut(u64, &mut EffectContext<'a, T>) -> Result<(), String>,
    {
        update(self)?;
        self.flush_external(evaluate)
    }

    /// Drains all dirty effects in dependency depth order.
    pub fn flush(&mut self) -> Result<FlushReport, GraphError> {
        self.flush_external(|token, _| Err(format!("no evaluator for external effect {token}")))
    }

    /// Drains dirty effects while delegating externally registered evaluations.
    pub fn flush_external<F>(&mut self, mut evaluate: F) -> Result<FlushReport, GraphError>
    where
        F: for<'a> FnMut(u64, &mut EffectContext<'a, T>) -> Result<(), String>,
    {
        let mut flush = Flush::default();
        while let Some(pending) = self.next_effect(&mut flush)? {
            let mut context = EffectContext {
                graph: self,
                capture: EffectCapture::default(),
            };
            let result = evaluate(pending.token, &mut context);
            let capture = context.capture;
            self.complete_effect(&mut flush, pending, capture, result);
        }
        Ok(flush.finish())
    }

    /// Takes the next dirty effect off the flush in dependency depth order.
    pub fn next_effect(
        &mut self,
        flush: &mut Flush<T>,
    ) -> Result<Option<PendingEffect>, GraphError> {
        let Some(effect) = self.next_dirty() else {
            return Ok(None);
        };
        let count = flush.runs.entry(effect).or_default();
        *count += 1;
        if *count > self.recompute_budget {
            self.evaluating = None;
            for (signal, (value, producer)) in std::mem::take(&mut flush.originals) {
                if let Some(slot) = self.signals.get_mut(signal) {
                    slot.value = value;
                    slot.producer = producer;
                }
            }
            for (_, pending) in &mut self.effects {
                pending.dirty = false;
            }
            self.dirty.clear();
            let chain = std::mem::take(&mut flush.trace)
                .into_iter()
                .filter_map(|entry| match entry {
                    TraceEntry::Effect(id) => self.effects.get(id).map(|e| e.name.clone()),
                    TraceEntry::Signal(id) => self.signals.get(id).map(|s| s.name.to_string()),
                })
                .collect();
            return Err(GraphError::Loop { chain });
        }

        flush.trace.push_back(TraceEntry::Effect(effect));
        let max_trace = self.max_trace();
        if flush.trace.len() > max_trace {
            flush.trace.pop_front();
        }
        flush.report.runs += 1;

        let slot = &mut self.effects[effect];
        slot.dirty = false;
        let EffectCallback::External(token) = slot.callback;
        self.dirty.remove(&(slot.depth, effect.data().as_ffi()));
        self.evaluating = Some(effect);
        Ok(Some(PendingEffect { effect, token }))
    }

    /// Applies an effect's captured dependencies and staged writes.
    pub fn complete_effect(
        &mut self,
        flush: &mut Flush<T>,
        pending: PendingEffect,
        capture: EffectCapture<T>,
        result: Result<(), String>,
    ) {
        self.evaluating = None;
        let effect = pending.effect;
        if let Err(message) = self.settle_effect(flush, effect, capture, result) {
            let name = self
                .effects
                .get(effect)
                .map(|slot| slot.name.clone())
                .unwrap_or_default();
            flush.report.errors.push(EffectError {
                effect: name,
                message,
            });
        }
        let max_trace = self.max_trace();
        while flush.trace.len() > max_trace {
            flush.trace.pop_front();
        }
    }

    fn max_trace(&self) -> usize {
        self.recompute_budget.saturating_mul(2).max(4)
    }

    fn next_dirty(&self) -> Option<EffectId> {
        self.dirty.first_key_value().map(|(_, id)| *id)
    }

    fn settle_effect(
        &mut self,
        flush: &mut Flush<T>,
        effect: EffectId,
        capture: EffectCapture<T>,
        result: Result<(), String>,
    ) -> Result<(), String> {
        if !self.effects.contains_key(effect) {
            return result;
        }
        let EffectCapture {
            mut dependencies,
            writes,
        } = capture;
        if result.is_ok() || !dependencies.is_empty() {
            dependencies.sort_and_retain(|signal| self.signals.contains_key(signal));
            if dependencies.as_slice() != self.effects[effect].dependencies.as_slice() {
                let old = std::mem::replace(&mut self.effects[effect].dependencies, dependencies);
                sync_subscribers(
                    &mut self.signals,
                    effect,
                    old.as_slice(),
                    self.effects[effect].dependencies.as_slice(),
                );
            }
        }
        let depth = self.effects[effect]
            .dependencies
            .as_slice()
            .iter()
            .filter_map(|signal| self.signals.get(*signal)?.producer)
            .filter_map(|producer| self.effects.get(producer))
            .map(|producer| producer.depth.saturating_add(1))
            .max()
            .unwrap_or(0);
        let slot = &mut self.effects[effect];
        if slot.dirty && slot.depth != depth {
            self.dirty.remove(&(slot.depth, effect.data().as_ffi()));
            self.dirty.insert((depth, effect.data().as_ffi()), effect);
        }
        slot.depth = depth;

        result?;
        for (signal, value) in writes {
            if let Some(slot) = self.signals.get(signal) {
                flush
                    .originals
                    .entry(signal)
                    .or_insert_with(|| (slot.value.clone(), slot.producer));
                flush.trace.push_back(TraceEntry::Signal(signal));
            }
            self.write_from(signal, value, Some(effect))
                .map_err(|error| error.to_string())?;
        }
        Ok(())
    }
}

/// Updates signal subscriber sets by diffing two sorted dependency slices.
fn sync_subscribers<T>(
    signals: &mut SlotMap<SignalId, Signal<T>>,
    effect: EffectId,
    old: &[SignalId],
    new: &[SignalId],
) {
    let (mut i, mut j) = (0, 0);
    while i < old.len() && j < new.len() {
        match old[i].cmp(&new[j]) {
            std::cmp::Ordering::Equal => {
                i += 1;
                j += 1;
            }
            std::cmp::Ordering::Less => {
                if let Some(slot) = signals.get_mut(old[i]) {
                    slot.subscribers.remove(&effect);
                }
                i += 1;
            }
            std::cmp::Ordering::Greater => {
                if let Some(slot) = signals.get_mut(new[j]) {
                    slot.subscribers.insert(effect);
                }
                j += 1;
            }
        }
    }
    for &signal in &old[i..] {
        if let Some(slot) = signals.get_mut(signal) {
            slot.subscribers.remove(&effect);
        }
    }
    for &signal in &new[j..] {
        if let Some(slot) = signals.get_mut(signal) {
            slot.subscribers.insert(effect);
        }
    }
}
