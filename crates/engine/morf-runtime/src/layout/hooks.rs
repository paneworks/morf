//! What the layout calls into or writes beside the scene: each `ui.Layout`
//! container's functions, what they read, and the text nodes whose links it
//! places.

use std::cell::{Cell, RefCell};
use std::collections::{HashMap, HashSet};

use morf_scene::NodeHandle;

use crate::Handler;
use crate::tracking::PropertyKey;

/// A `ui.Layout` container's `measure` and `place` functions.
#[derive(Clone)]
pub struct CustomLayoutFns {
    pub measure: Handler,
    pub place: Handler,
}

/// One of a `ui.Layout` container's two functions.
#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
pub enum LayoutFn {
    Measure,
    Place,
}

/// A container's function, as it runs inside a layout pass.
pub type LayoutRun = (NodeHandle, LayoutFn);

#[derive(Default)]
pub struct LayoutHooks {
    custom: HashMap<NodeHandle, CustomLayoutFns>,
    /// Text nodes set in runs, whose links the layout places.
    linked_texts: HashSet<NodeHandle>,
    /// The node properties each function read in the last pass that ran it.
    reads: HashMap<LayoutRun, HashSet<PropertyKey>>,
    /// The containers whose functions read each property, from `reads`.
    readers: HashMap<PropertyKey, HashSet<NodeHandle>>,
    /// The function running now, inside a layout pass.
    running: Cell<Option<LayoutRun>>,
    /// What the functions run in the pass under way read.
    lent: RefCell<HashMap<LayoutRun, HashSet<PropertyKey>>>,
}

impl LayoutHooks {
    /// Lays `node` out with `fns`.
    pub fn set_custom(&mut self, node: NodeHandle, fns: CustomLayoutFns) {
        self.custom.insert(node, fns);
    }

    /// The functions laying `node` out, when it is a `ui.Layout`.
    pub fn custom(&self, node: NodeHandle) -> Option<&CustomLayoutFns> {
        self.custom.get(&node)
    }

    /// Marks `node` as text whose links the layout places.
    pub fn link_text(&mut self, node: NodeHandle) {
        self.linked_texts.insert(node);
    }

    /// Stops placing `node`'s links.
    pub fn unlink_text(&mut self, node: NodeHandle) {
        self.linked_texts.remove(&node);
    }

    /// Every text node whose links the layout places.
    pub fn linked_texts(&self) -> Vec<NodeHandle> {
        self.linked_texts.iter().copied().collect()
    }

    /// Forgets a removed node.
    pub fn forget(&mut self, node: &NodeHandle) {
        self.custom.remove(node);
        self.linked_texts.remove(node);
        let read = self.reads.len();
        self.reads.retain(|(container, _), _| container != node);
        if self.reads.len() != read {
            self.index_readers();
        }
    }

    /// Starts `function` of `container` inside a layout pass, through the
    /// shared borrow the pass holds. Returns what ran before, for
    /// [`LayoutHooks::end_run`].
    pub fn begin_run(&self, container: NodeHandle, function: LayoutFn) -> Option<LayoutRun> {
        let run = (container, function);
        self.lent.borrow_mut().entry(run).or_default();
        self.running.replace(Some(run))
    }

    /// Ends the function [`LayoutHooks::begin_run`] started.
    pub fn end_run(&self, previous: Option<LayoutRun>) {
        self.running.set(previous);
    }

    /// Notes that the function running now read `key`; nothing when none
    /// runs.
    pub fn note_read(&self, key: PropertyKey) {
        if let Some(run) = self.running.get() {
            self.lent.borrow_mut().entry(run).or_default().insert(key);
        }
    }

    /// Keeps what each function run in the pass just ended read, in place
    /// of what it read the pass before.
    pub fn commit_reads(&mut self) {
        let lent = std::mem::take(self.lent.get_mut());
        if lent.is_empty() {
            return;
        }
        self.reads.extend(lent);
        self.reads.retain(|_, keys| !keys.is_empty());
        self.index_readers();
    }

    fn index_readers(&mut self) {
        self.readers.clear();
        for ((container, _), keys) in &self.reads {
            for key in keys {
                self.readers
                    .entry(key.clone())
                    .or_default()
                    .insert(*container);
            }
        }
    }

    /// The containers whose functions read `property` of `node` (its
    /// target when `target`) in the pass that last ran them.
    pub fn readers_of(&self, node: NodeHandle, property: &str, target: bool) -> Vec<NodeHandle> {
        if self.readers.is_empty() {
            return Vec::new();
        }
        self.readers
            .get(&(node, property.to_owned(), target))
            .map(|containers| containers.iter().copied().collect())
            .unwrap_or_default()
    }

    /// Every node property some container's function read.
    pub fn read_properties(&self) -> impl Iterator<Item = (NodeHandle, &str)> {
        self.readers
            .keys()
            .map(|(node, property, _)| (*node, property.as_str()))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_pass_replaces_only_the_reads_of_the_functions_it_ran() {
        let mut scene = morf_scene::Scene::default();
        let container = scene.create(morf_scene::Element::Item);
        let (a, b) = (
            scene.create(morf_scene::Element::Item),
            scene.create(morf_scene::Element::Item),
        );
        let key = |node| (node, "width".to_owned(), false);
        let mut hooks = LayoutHooks::default();
        for (function, node) in [(LayoutFn::Measure, a), (LayoutFn::Place, b)] {
            let previous = hooks.begin_run(container, function);
            hooks.note_read(key(node));
            hooks.end_run(previous);
        }
        hooks.commit_reads();
        assert_eq!(hooks.readers_of(a, "width", false), vec![container]);
        assert_eq!(hooks.readers_of(b, "width", false), vec![container]);
        assert!(hooks.readers_of(a, "width", true).is_empty());

        let previous = hooks.begin_run(container, LayoutFn::Place);
        hooks.end_run(previous);
        hooks.commit_reads();
        assert_eq!(hooks.readers_of(a, "width", false), vec![container]);
        assert!(hooks.readers_of(b, "width", false).is_empty());

        hooks.note_read(key(b));
        hooks.commit_reads();
        assert!(hooks.readers_of(b, "width", false).is_empty());

        hooks.forget(&container);
        assert!(hooks.readers_of(a, "width", false).is_empty());
    }
}
