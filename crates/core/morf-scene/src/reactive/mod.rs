//! Reactive signal graph for morf.

use std::borrow::Cow;
use std::collections::{BTreeMap, VecDeque};
use std::error::Error as StdError;
use std::fmt;

use slotmap::{Key, SlotMap, new_key_type};

use crate::hashing::{FastMap, FastSet};

mod flush;

pub use flush::{Flush, PendingEffect};

new_key_type! {
    /// Generational handle to a signal slot.
    pub struct SignalId;
    /// Generational handle to a reactive effect.
    pub struct EffectId;
}

/// Compact inline storage for an effect's signal dependencies.
#[derive(Clone, Debug, Default)]
pub(crate) enum DepList {
    #[default]
    Empty,
    Inline {
        len: u8,
        items: [SignalId; 4],
    },
    Heap(Vec<SignalId>),
}

impl DepList {
    pub(crate) fn is_empty(&self) -> bool {
        match self {
            Self::Empty => true,
            Self::Inline { len, .. } => *len == 0,
            Self::Heap(items) => items.is_empty(),
        }
    }

    pub(crate) fn as_slice(&self) -> &[SignalId] {
        match self {
            Self::Empty => &[],
            Self::Inline { len, items } => &items[..usize::from(*len)],
            Self::Heap(items) => items.as_slice(),
        }
    }

    pub(crate) fn insert(&mut self, signal: SignalId) {
        if self.as_slice().contains(&signal) {
            return;
        }
        match self {
            Self::Empty => {
                let mut items = [SignalId::null(); 4];
                items[0] = signal;
                *self = Self::Inline { len: 1, items };
            }
            Self::Inline { len, items } => {
                let count = usize::from(*len);
                if count < items.len() {
                    items[count] = signal;
                    *len += 1;
                } else {
                    let mut heap = Vec::with_capacity(8);
                    heap.extend_from_slice(items);
                    heap.push(signal);
                    *self = Self::Heap(heap);
                }
            }
            Self::Heap(items) => items.push(signal),
        }
    }

    pub(crate) fn remove(&mut self, signal: SignalId) {
        match self {
            Self::Empty => {}
            Self::Inline { len, items } => {
                let count = usize::from(*len);
                if let Some(pos) = items[..count].iter().position(|id| *id == signal) {
                    items.copy_within(pos + 1..count, pos);
                    *len -= 1;
                    if *len == 0 {
                        *self = Self::Empty;
                    }
                }
            }
            Self::Heap(items) => {
                if let Some(pos) = items.iter().position(|id| *id == signal) {
                    items.remove(pos);
                }
            }
        }
    }

    pub(crate) fn sort_and_retain(&mut self, keep: impl Fn(SignalId) -> bool) {
        match self {
            Self::Empty => {}
            Self::Inline { len, items } => {
                let mut out = 0usize;
                for idx in 0..usize::from(*len) {
                    let id = items[idx];
                    if keep(id) {
                        items[out] = id;
                        out += 1;
                    }
                }
                if out == 0 {
                    *self = Self::Empty;
                } else {
                    items[..out].sort_unstable();
                    *len = out as u8;
                }
            }
            Self::Heap(items) => {
                items.retain(|id| keep(*id));
                items.sort_unstable();
                items.dedup();
            }
        }
    }
}

struct Signal<T> {
    name: Cow<'static, str>,
    value: T,
    revision: u64,
    subscribers: FastSet<EffectId>,
    producer: Option<EffectId>,
}

struct Effect {
    name: String,
    callback: EffectCallback,
    dependencies: DepList,
    depth: usize,
    dirty: bool,
}

/// How one effect is evaluated.
///
/// Only one way, now. There was a second — a boxed closure owned by the graph —
/// registered by a `Graph::effect` that nothing in the workspace ever called,
/// so the variant was never constructed and the whole branch through the
/// evaluator was unreachable. It also forced a `'static` bound on `Graph<T>`
/// that only the box needed.
enum EffectCallback {
    External(u64),
}

/// Non-fatal failures reported while draining a batch.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct EffectError {
    /// Name assigned when the effect was registered.
    pub effect: String,
    /// Error returned by the effect callback.
    pub message: String,
}

/// Statistics and recoverable errors from one recompute pass.
#[derive(Clone, Debug, Default, Eq, PartialEq)]
pub struct FlushReport {
    /// Number of effect evaluations performed.
    pub runs: usize,
    /// Effect failures whose staged writes were discarded.
    pub errors: Vec<EffectError>,
}

/// One effect and its currently captured signal dependencies.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct DependencyEntry {
    pub effect: String,
    pub signals: Vec<String>,
    pub depth: usize,
}

/// A graph operation that cannot be recovered within the current batch.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum GraphError {
    /// A stale or foreign signal handle was used.
    InvalidSignal,
    /// A stale or foreign effect handle was used.
    InvalidEffect,
    /// Effects repeatedly invalidated one another within a single batch.
    Loop { chain: Vec<String> },
}

impl fmt::Display for GraphError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidSignal => f.write_str("invalid reactive signal handle"),
            Self::InvalidEffect => f.write_str("invalid reactive effect handle"),
            Self::Loop { chain } => write!(f, "reactive loop: {}", chain.join(" -> ")),
        }
    }
}

impl StdError for GraphError {}

/// What one effect evaluation read and staged, collected apart from the graph.
///
/// Kept separate from any borrow of the graph so a host can evaluate an
/// effect while the graph stays reachable: the effect may allocate signals,
/// register further effects, or write signals it does not read, and every one
/// of those needs the graph while the evaluation is still going on.
#[derive(Debug)]
pub struct EffectCapture<T> {
    dependencies: DepList,
    writes: Vec<(SignalId, T)>,
}

impl<T> Default for EffectCapture<T> {
    fn default() -> Self {
        Self {
            dependencies: DepList::Empty,
            writes: Vec::new(),
        }
    }
}

impl<T: Clone + PartialEq + 'static> EffectCapture<T> {
    /// Reads a value and captures the dependency edge.
    pub fn get(&mut self, graph: &Graph<T>, signal: SignalId) -> Result<T, GraphError> {
        if let Some((_, value)) = self.writes.iter().rev().find(|(id, _)| *id == signal) {
            self.dependencies.insert(signal);
            return Ok(value.clone());
        }
        let slot = graph.signals.get(signal).ok_or(GraphError::InvalidSignal)?;
        self.dependencies.insert(signal);
        Ok(slot.value.clone())
    }

    /// Stages a signal write which is committed only if the effect succeeds.
    pub fn set(&mut self, graph: &Graph<T>, signal: SignalId, value: T) -> Result<(), GraphError> {
        if !graph.signals.contains_key(signal) {
            return Err(GraphError::InvalidSignal);
        }
        self.writes.push((signal, value));
        Ok(())
    }
}

/// Dependency-capturing access available while an effect evaluates.
pub struct EffectContext<'a, T> {
    graph: &'a mut Graph<T>,
    capture: EffectCapture<T>,
}

impl<T: Clone + PartialEq + 'static> EffectContext<'_, T> {
    /// Allocates a signal while an external effect captures dependencies.
    pub fn signal(&mut self, name: impl Into<Cow<'static, str>>, value: T) -> SignalId {
        self.graph.signal(name, value)
    }

    /// Reads a value and captures the dependency edge.
    pub fn get(&mut self, signal: SignalId) -> Result<T, GraphError> {
        self.capture.get(self.graph, signal)
    }

    /// Stages a signal write which is committed only if the effect succeeds.
    pub fn set(&mut self, signal: SignalId, value: T) -> Result<(), GraphError> {
        self.capture.set(self.graph, signal, value)
    }
}

/// A generational signal arena with dynamic dependency capture.
pub struct Graph<T> {
    signals: SlotMap<SignalId, Signal<T>>,
    effects: SlotMap<EffectId, Effect>,
    dirty: BTreeMap<(usize, u64), EffectId>,
    evaluating: Option<EffectId>,
    recompute_budget: usize,
}

impl<T: Clone + PartialEq + 'static> Default for Graph<T> {
    fn default() -> Self {
        Self::new(64)
    }
}

impl<T: Clone + PartialEq + 'static> Graph<T> {
    /// Creates a graph with a per-effect recompute budget for each batch.
    pub fn new(recompute_budget: usize) -> Self {
        Self {
            signals: SlotMap::with_key(),
            effects: SlotMap::with_key(),
            dirty: BTreeMap::new(),
            evaluating: None,
            recompute_budget: recompute_budget.max(1),
        }
    }

    /// Allocates a named signal and returns its generational handle.
    pub fn signal(&mut self, name: impl Into<Cow<'static, str>>, value: T) -> SignalId {
        self.signals.insert(Signal {
            name: name.into(),
            value,
            revision: 0,
            subscribers: FastSet::default(),
            producer: None,
        })
    }

    /// Registers an externally evaluated effect identified by an opaque token.
    pub fn external_effect(&mut self, name: impl Into<String>, token: u64) -> EffectId {
        let id = self.effects.insert(Effect {
            name: name.into(),
            callback: EffectCallback::External(token),
            dependencies: DepList::Empty,
            depth: 0,
            dirty: true,
        });
        self.dirty.insert((0, id.data().as_ffi()), id);
        id
    }

    /// Returns the diagnostic name of a live effect.
    pub fn effect_name(&self, effect: EffectId) -> Option<&str> {
        self.effects.get(effect).map(|slot| slot.name.as_str())
    }

    /// Removes an effect and unsubscribes it from its current dependencies.
    pub fn remove_effect(&mut self, effect: EffectId) -> bool {
        let Some(removed) = self.effects.remove(effect) else {
            return false;
        };
        if self.evaluating == Some(effect) {
            self.evaluating = None;
        }
        self.dirty.remove(&(removed.depth, effect.data().as_ffi()));
        for &signal in removed.dependencies.as_slice() {
            if let Some(slot) = self.signals.get_mut(signal) {
                slot.subscribers.remove(&effect);
            }
        }
        true
    }

    /// Removes a signal and detaches it from subscribing effects.
    pub fn remove_signal(&mut self, signal: SignalId) -> bool {
        let Some(removed) = self.signals.remove(signal) else {
            return false;
        };
        for effect in removed.subscribers {
            if let Some(slot) = self.effects.get_mut(effect) {
                slot.dependencies.remove(signal);
            }
        }
        true
    }

    /// How many signals the graph holds.
    pub fn signal_count(&self) -> usize {
        self.signals.len()
    }

    /// How many effects the graph holds.
    pub fn effect_count(&self) -> usize {
        self.effects.len()
    }

    /// Whether a signal handle is still live.
    pub fn contains_signal(&self, signal: SignalId) -> bool {
        self.signals.contains_key(signal)
    }

    /// Whether any effect currently depends on a signal: whether writing it
    /// could change anything at all. A clock nobody reads need not tick.
    pub fn has_subscribers(&self, signal: SignalId) -> bool {
        self.signals
            .get(signal)
            .is_some_and(|slot| !slot.subscribers.is_empty())
    }

    /// Reads a signal without capturing a dependency.
    pub fn read(&self, signal: SignalId) -> Result<&T, GraphError> {
        self.signals
            .get(signal)
            .map(|slot| &slot.value)
            .ok_or(GraphError::InvalidSignal)
    }

    /// Returns the monotonic write revision of a signal without cloning its value.
    pub fn revision(&self, signal: SignalId) -> Result<u64, GraphError> {
        self.signals
            .get(signal)
            .map(|slot| slot.revision)
            .ok_or(GraphError::InvalidSignal)
    }

    /// Returns a deterministic snapshot of the current dependency graph.
    pub fn dependencies(&self) -> Vec<DependencyEntry> {
        let mut entries = self
            .effects
            .values()
            .map(|effect| {
                let mut signals = effect
                    .dependencies
                    .as_slice()
                    .iter()
                    .filter_map(|signal| self.signals.get(*signal))
                    .map(|signal| signal.name.to_string())
                    .collect::<Vec<_>>();
                signals.sort();
                DependencyEntry {
                    effect: effect.name.clone(),
                    signals,
                    depth: effect.depth,
                }
            })
            .collect::<Vec<_>>();
        entries.sort_by(|left, right| {
            (left.depth, left.effect.as_str()).cmp(&(right.depth, right.effect.as_str()))
        });
        entries
    }

    /// Writes a signal and queues only effects that currently depend on it.
    pub fn write(&mut self, signal: SignalId, value: T) -> Result<bool, GraphError> {
        self.write_from(signal, value, None)
    }

    fn write_from(
        &mut self,
        signal: SignalId,
        value: T,
        producer: Option<EffectId>,
    ) -> Result<bool, GraphError> {
        let signals = &mut self.signals;
        let effects = &mut self.effects;
        let dirty = &mut self.dirty;
        let evaluating = self.evaluating;
        let slot = signals.get_mut(signal).ok_or(GraphError::InvalidSignal)?;
        if slot.value == value {
            if producer.is_some() {
                slot.producer = producer;
            }
            return Ok(false);
        }
        slot.value = value;
        slot.revision = slot.revision.wrapping_add(1);
        slot.producer = producer;
        for &id in &slot.subscribers {
            if Some(id) == evaluating {
                continue;
            }
            if let Some(effect) = effects.get_mut(id)
                && !effect.dirty
            {
                effect.dirty = true;
                dirty.insert((effect.depth, id.data().as_ffi()), id);
            }
        }
        Ok(true)
    }
}

#[cfg(test)]
mod tests;
