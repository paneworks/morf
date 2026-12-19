//! Native modules a host adds without the engine knowing them.
//!
//! A crate that builds on the engine -- `morf-kit`, the widget archetypes --
//! registers once, before any runtime is made, with
//! [`register_extension`]. Every [`Runtime`] made afterwards calls it, and
//! it adds its modules with [`Runtime::add_native_module`]: tables of host
//! functions that a configuration reaches with `require(name)`. A
//! configuration that never requires one pays nothing for it beyond the
//! table. What it keeps per node it lets go of with
//! [`Runtime::on_nodes_removed`].

use crate::value::ipc::{IpcFromLua, IpcToLua};
use std::collections::HashSet;
use std::rc::Rc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};

use luna::{Callback, CallbackReturn, Table, Value as LuaValue, Variadic};
use morf_scene::NodeHandle;

use crate::api::ui::scene::HostError;
use crate::{HostFunction, IpcValue, Runtime};

/// What an extension does to each new runtime.
pub type Extension = fn(&mut Runtime);

/// Stateful extension callback invoked on every newly created runtime.
pub type DynamicExtension = Arc<dyn Fn(&mut Runtime) + Send + Sync>;

/// Host poller invoked on every [`Runtime::poll_services`] turn.
pub type Poller = Arc<dyn Fn(&mut Runtime) -> bool + Send + Sync>;

/// Told the nodes a removal took, as it happens.
pub type NodesRemoved = Rc<dyn Fn(&HashSet<NodeHandle>)>;

static EXTENSIONS: Mutex<Vec<Extension>> = Mutex::new(Vec::new());
static DYNAMIC_EXTENSIONS: Mutex<Vec<(u64, DynamicExtension)>> = Mutex::new(Vec::new());
static POLLERS: Mutex<Vec<(u64, Poller)>> = Mutex::new(Vec::new());
static NEXT_ID: AtomicU64 = AtomicU64::new(1);

/// Removes a registered dynamic extension when dropped.
pub struct ExtensionGuard(u64);

impl Drop for ExtensionGuard {
    fn drop(&mut self) {
        DYNAMIC_EXTENSIONS
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
            .retain(|(id, _)| *id != self.0);
    }
}

/// Removes a registered host poller when dropped.
pub struct PollerGuard(u64);

impl Drop for PollerGuard {
    fn drop(&mut self) {
        POLLERS
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
            .retain(|(id, _)| *id != self.0);
    }
}

/// Adds `extension` to every runtime made from now on. Registering the same
/// one twice adds it once.
pub fn register_extension(extension: Extension) {
    let mut extensions = EXTENSIONS
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    if !extensions
        .iter()
        .any(|known| std::ptr::fn_addr_eq(*known, extension))
    {
        extensions.push(extension);
    }
}

/// Registers a stateful extension removed when the returned guard drops.
pub fn register_dynamic_extension(extension: DynamicExtension) -> ExtensionGuard {
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    DYNAMIC_EXTENSIONS
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .push((id, extension));
    ExtensionGuard(id)
}

/// Registers a host poller called during [`Runtime::poll_services`].
pub fn register_poller(poller: Poller) -> PollerGuard {
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    POLLERS
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .push((id, poller));
    PollerGuard(id)
}

pub(crate) fn apply_extensions(runtime: &mut Runtime) {
    let extensions = EXTENSIONS
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .clone();
    for extension in extensions {
        extension(runtime);
    }
    let dynamic: Vec<DynamicExtension> = DYNAMIC_EXTENSIONS
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .iter()
        .map(|(_, ext)| Arc::clone(ext))
        .collect();
    for extension in dynamic {
        extension(runtime);
    }
}

pub(crate) fn run_pollers(runtime: &mut Runtime) -> bool {
    let pollers: Vec<Poller> = POLLERS
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .iter()
        .map(|(_, poller)| Arc::clone(poller))
        .collect();
    let mut changed = false;
    for poller in pollers {
        changed |= poller(runtime);
    }
    changed
}

impl Runtime {
    /// Tells `listener` the nodes each removal takes, while the removal
    /// happens. It must not reach back into the runtime.
    pub fn on_nodes_removed(&mut self, listener: NodesRemoved) {
        self.reactive
            .borrow_mut()
            .removal_listeners_mut()
            .push(listener);
    }

    /// Makes `require(name)` return a table of `functions`, each called with
    /// its arguments as values and returning values.
    pub fn add_native_module(&mut self, name: &str, functions: Vec<(&'static str, HostFunction)>) {
        let owned = functions
            .into_iter()
            .map(|(field, function)| (field.to_owned(), function))
            .collect();
        self.add_native_module_owned(name, owned);
    }

    /// Like [`Runtime::add_native_module`], accepting owned function names.
    pub fn add_native_module_owned(&mut self, name: &str, functions: Vec<(String, HostFunction)>) {
        self.lua.enter(|ctx| {
            let module = Table::new(&ctx);
            for (field, function) in functions {
                let callback = Callback::from_fn(&ctx, move |ctx, _, mut stack| {
                    let Variadic(arguments): Variadic<Vec<LuaValue>> = stack.consume(ctx)?;
                    let arguments = arguments
                        .into_iter()
                        .map(|value| IpcValue::from_lua_deep(ctx, value))
                        .collect::<Result<Vec<_>, _>>()
                        .map_err(HostError)?;
                    let results = function(arguments).map_err(HostError)?;
                    let results = results
                        .iter()
                        .map(|value| value.to_lua(ctx))
                        .collect::<Vec<_>>();
                    stack.replace(ctx, Variadic(results));
                    Ok(CallbackReturn::Return)
                });
                let key = ctx.intern(field.as_bytes());
                let _ = module.set(ctx, key, callback);
            }
            if let Ok(package) = ctx.get_global::<Table>("package")
                && let LuaValue::Table(loaded) = package.get_value(ctx, "loaded")
            {
                let key = ctx.intern(name.as_bytes());
                let _ = loaded.set(ctx, key, module);
            }
        });
    }
}
