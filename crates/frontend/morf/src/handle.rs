//! Thread-safe handle for pushing live state updates and IPC calls from Rust
//! background threads into a running Morf Lua UI.

use std::collections::VecDeque;
use std::sync::{Arc, Mutex};

use morf_lua::Runtime;
use morf_value::IpcValue;

use crate::value::{FromValue, IntoValue};

pub(crate) enum HostAction {
    CallIpc { verb: String, args: Vec<IpcValue> },
    Quit,
}

#[derive(Default)]
pub(crate) struct ActionQueue {
    items: Mutex<VecDeque<HostAction>>,
}

impl ActionQueue {
    fn push(&self, action: HostAction) {
        self.items
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
            .push_back(action);
        morf_io::waker().wake();
    }

    pub(crate) fn drain(&self, runtime: &mut Runtime) -> bool {
        let pending: Vec<HostAction> = {
            let mut guard = self
                .items
                .lock()
                .unwrap_or_else(|poisoned| poisoned.into_inner());
            guard.drain(..).collect()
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

/// Cloneable, thread-safe handle to a running Morf application.
///
/// Any Rust thread may call [`AppHandle::set`] to update a Lua `morf.shared(name, ...)`
/// signal reactively, [`AppHandle::call_ipc`] to invoke a Lua `morf.ipc[verb]`
/// handler, or [`AppHandle::quit`] to stop the application.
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

    /// Schedules a call to `morf.ipc[verb](...)` on the UI thread and wakes the
    /// event loop.
    pub fn call_ipc(&self, verb: impl Into<String>, args: Vec<IpcValue>) {
        self.queue.push(HostAction::CallIpc {
            verb: verb.into(),
            args,
        });
    }

    /// Requests the running Morf application to exit cleanly.
    pub fn quit(&self) {
        self.queue.push(HostAction::Quit);
    }
}
