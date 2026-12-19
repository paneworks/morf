//! Embed Morf's Lua UI engine, widget kit, skins, and Wayland host directly
//! inside a Rust application or desktop shell.
//!
//! Lua serves as the declarative UI DSL (`lib.kit.app`, `lib.kit.widgets`,
//! custom `skins/<id>/skin.lua` extensions, and raw `ui.Sdf`/`morf.shader`
//! gadgets), while Rust owns application/shell state, threads, I/O, and native
//! modules exposed to Lua via `require(...)`.
//!
//! - Use [`App`] for windowed desktop applications.
//! - Use [`Shell`] for multi-output Wayland layer-shell desktop shells, lock
//!   screens, and greeters.
//! - Use [`IpcClient`] to talk to a running shell's control socket.
//! - Use [`testing`] for headless checks and GPU PNG snapshots without a
//!   compositor.
//!
//! ```no_run
//! use morf::App;
//!
//! fn main() -> Result<(), String> {
//!     App::new()
//!         .skin("adwaita")
//!         .ui_source(r#"
//!             local app = require("lib.kit.app")
//!             app.kit()
//!             local w = require("lib.kit.widgets")
//!             local core = require("core")
//!             app.application {
//!               title = "Hello Morf", width = 640, height = 420,
//!               build = function(win)
//!                 return w.status_page {
//!                   width = function() return win.width end,
//!                   height = function() return win.height end,
//!                   title = core.greeting(),
//!                 }
//!               end,
//!             }
//!         "#)
//!         .module("core", |m| {
//!             m.fn0("greeting", || "Hello from Rust + Lua!");
//!         })
//!         .run()
//! }
//! ```

mod app;
mod handle;
mod ipc;
mod library;
mod module;
mod shell;
pub mod testing;
mod value;

pub use app::{App, HeadlessApp};
pub use handle::AppHandle;
pub use ipc::{InstanceInfo, IpcClient, ListedInstance};
pub use module::ModuleBuilder;
pub use morf_lua::{LogEntry, LogLevel};
pub use morf_value::{Color, IpcTable as Table, IpcValue as Value};
pub use shell::Shell;
pub use value::{FromValue, IntoValue, Json, from_value, to_value};

/// Writes a shared reactive signal (`morf.shared(name, ...)` in Lua) from any
/// Rust thread and wakes all UI runtimes observing it.
pub fn set_shared(name: &str, value: impl IntoValue) {
    morf_lua::set_shared(name, value.into_value());
}

/// Reads the current value of a shared reactive signal (`morf.shared(name, ...)`).
pub fn get_shared<T: FromValue>(name: &str) -> Option<T> {
    let raw = morf_lua::get_shared(name)?;
    T::from_value(&raw).ok()
}
