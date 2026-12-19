//! Thread-safe handle for pushing live state updates and IPC calls from Rust
//! background threads into a running Morf Lua UI.

use std::collections::{HashMap, VecDeque};
use std::sync::{Arc, Mutex};

use morf_lua::Runtime;
use morf_value::IpcValue;

use crate::value::{FromValue, IntoValue};

const MAX_BUFFERED_ACTIONS: usize = 256;

#[derive(Clone)]
pub(crate) enum HostAction {
    CallIpc { verb: String, args: Vec<IpcValue> },
    Quit,
}

#[derive(Default)]
struct QueueState {
    next_seq: u64,
    entries: VecDeque<(u64, HostAction)>,
    cursors: HashMap<usize, u64>,
}

#[derive(Default)]
pub(crate) struct ActionQueue {
    state: Mutex<QueueState>,
}

impl ActionQueue {
    fn push(&self, action: HostAction) {
        let mut guard = self
            .state
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        guard.next_seq = guard.next_seq.wrapping_add(1);
        let seq = guard.next_seq;
        guard.entries.push_back((seq, action));
        while guard.entries.len() > MAX_BUFFERED_ACTIONS {
            guard.entries.pop_front();
        }
        drop(guard);
        morf_io::waker().wake();
    }

    pub(crate) fn drain(&self, runtime: &mut Runtime) -> bool {
        let runtime_id = (runtime as *const Runtime) as usize;
        let pending: Vec<HostAction> = {
            let mut guard = self
                .state
                .lock()
                .unwrap_or_else(|poisoned| poisoned.into_inner());
            let cursor = *guard.cursors.get(&runtime_id).unwrap_or(&0);
            let mut out = Vec::new();
            let mut latest = cursor;
            for (seq, action) in &guard.entries {
                if *seq > cursor {
                    out.push(action.clone());
                    latest = *seq;
                }
            }
            guard.cursors.insert(runtime_id, latest);
            out
        };
        if pending.is_empty() {
            return false;
        }
        let mut changed = false;
        for action in pending {
            match action {
                HostAction::CallIpc { verb, args } => {
                    let (_, repaint) = runtime.call_ipc_with_repaint(&verb, &args);
                    changed |= repaint;
                }
                HostAction::Quit => {
                    runtime.request_quit();
                    changed = true;
                }
            }
        }
        changed
    }
}

/// Cloneable, thread-safe handle to a running Morf application or shell.
///
/// Any Rust thread may call [`AppHandle::set`] to update a Lua `morf.shared(name, ...)`
/// signal reactively, [`AppHandle::call_ipc`] to broadcast a Lua `morf.ipc[verb]`
/// call to every active output runtime, or [`AppHandle::quit`] to stop cleanly.
#[derive(Clone)]
pub struct AppHandle {
    queue: Arc<ActionQueue>,
}

impl AppHandle {
    pub(crate) fn new(queue: Arc<ActionQueue>) -> Self {
        Self { queue }
    }

    /// Writes `value` to the shared signal `name` (`morf.shared(name, ...)` in
    /// Lua) and wakes the UI event loop immediately.
    pub fn set(&self, name: &str, value: impl IntoValue) {
        morf_lua::set_shared(name, value.into_value());
    }

    /// Reads the current value of shared signal `name`, if present and convertible.
    pub fn get<T: FromValue>(&self, name: &str) -> Option<T> {
        let raw = morf_lua::get_shared(name)?;
        T::from_value(&raw).ok()
    }

    /// Broadcasts a call to `morf.ipc[verb](...)` across all active UI runtimes
    /// and wakes the event loop.
    pub fn call_ipc(&self, verb: impl Into<String>, args: Vec<IpcValue>) {
        self.queue.push(HostAction::CallIpc {
            verb: verb.into(),
            args,
        });
    }

    /// Requests the running Morf application or shell to exit cleanly.
    pub fn quit(&self) {
        self.queue.push(HostAction::Quit);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use morf_lua::Limits;

    #[test]
    fn broadcast_queue_delivers_actions_to_every_runtime() {
        let queue = Arc::new(ActionQueue::default());
        let handle = AppHandle::new(Arc::clone(&queue));
        let mut rt_a = Runtime::new(Limits::default());
        let mut rt_b = Runtime::new(Limits::default());
        rt_a.execute(
            "a.lua",
            b"local m=require('morf'); _G.seen=0; m.ipc.hit=function() _G.seen=_G.seen+1 end",
        )
        .unwrap();
        rt_b.execute(
            "b.lua",
            b"local m=require('morf'); _G.seen=0; m.ipc.hit=function() _G.seen=_G.seen+1 end",
        )
        .unwrap();

        handle.call_ipc("hit", Vec::new());
        handle.quit();

        assert!(queue.drain(&mut rt_a));
        assert!(queue.drain(&mut rt_b));
        assert!(rt_a.quit_requested());
        assert!(rt_b.quit_requested());
        assert!(!queue.drain(&mut rt_a));
        assert!(!queue.drain(&mut rt_b));
    }
}
