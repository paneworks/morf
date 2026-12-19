//! Builder for running a multi-output Wayland desktop shell, session lock
//! screen, or greeter from a compiled Rust binary.

use std::path::PathBuf;

use crate::app::{HeadlessApp, LaunchConfig, UiSource};
use crate::handle::AppHandle;
use crate::module::ModuleBuilder;
use crate::value::IntoValue;

/// Configures and launches a Morf desktop shell (multi-output layer-shell,
/// `ext-session-lock`, or greeter) from Rust.
pub struct Shell {
    cfg: LaunchConfig,
}

impl Default for Shell {
    fn default() -> Self {
        Self::new()
    }
}

impl Shell {
    /// Creates a new desktop shell builder (multi-output layer-shell mode).
    pub fn new() -> Self {
        Self {
            cfg: LaunchConfig::new(false),
        }
    }

    /// Sets the control socket namespace (e.g. `"eva"` -> `$XDG_RUNTIME_DIR/eva/`).
    pub fn namespace(mut self, name: impl Into<String>) -> Self {
        self.cfg.namespace = Some(name.into());
        self
    }

    /// Overrides the control socket instance name (defaults to `WAYLAND_DISPLAY`).
    pub fn instance(mut self, name: impl Into<String>) -> Self {
        self.cfg.instance = Some(name.into());
        self
    }

    /// Sets the Lua shell entry script from an in-memory string (e.g. `include_str!`).
    pub fn ui_source(mut self, source: impl Into<Vec<u8>>) -> Self {
        self.cfg.ui = Some(UiSource::Source(source.into()));
        self
    }

    /// Sets the Lua shell entry script from a file path on disk (supports live hot-reload).
    pub fn ui_file(mut self, path: impl Into<PathBuf>) -> Self {
        self.cfg.ui = Some(UiSource::File(path.into()));
        self
    }

    /// Prepends a directory on disk to Lua's module search path and font discovery
    /// (for custom `skins/<id>/skin.lua`, `models/`, `shell/`, and custom gadgets).
    pub fn lua_dir(mut self, dir: impl Into<PathBuf>) -> Self {
        self.cfg.lua_dirs.push(dir.into());
        self
    }

    /// Embeds an additional Lua module reachable via `require(name)`.
    pub fn lua_module(mut self, name: impl Into<String>, source: impl Into<Vec<u8>>) -> Self {
        self.cfg.lua_modules.push((name.into(), source.into()));
        self
    }

    /// Registers a native Rust module reachable via `require(name)` from every output runtime.
    pub fn module<F>(mut self, name: impl Into<String>, build: F) -> Self
    where
        F: FnOnce(&mut ModuleBuilder),
    {
        let mut builder = ModuleBuilder::default();
        build(&mut builder);
        self.cfg
            .native_modules
            .push((name.into(), builder.into_entries()));
        self
    }

    /// Seeds a shared reactive signal (`morf.shared(name, ...)`) before the shell starts.
    pub fn signal(mut self, name: impl Into<String>, value: impl IntoValue) -> Self {
        self.cfg
            .initial_signals
            .push((name.into(), value.into_value()));
        self
    }

    /// Sets the active skin (`"adwaita"`, `"pixel"`, `"tsugumori"`, `"material"`, or a custom skin).
    pub fn skin(mut self, skin: impl Into<String>) -> Self {
        self.cfg.skin = Some(skin.into());
        self
    }

    /// Sets the kit color variant (`"light"`, `"dark"`, `"high_contrast"`).
    pub fn variant(mut self, variant: impl Into<String>) -> Self {
        self.cfg.variant = Some(variant.into());
        self
    }

    /// Appends a command-line argument exposed to Lua in `morf.operands`.
    pub fn arg(mut self, arg: impl Into<String>) -> Self {
        self.cfg.args.push(arg.into());
        self
    }

    /// Appends multiple arguments exposed to Lua in `morf.operands`.
    pub fn args<I, S>(mut self, args: I) -> Self
    where
        I: IntoIterator<Item = S>,
        S: Into<String>,
    {
        self.cfg.args.extend(args.into_iter().map(Into::into));
        self
    }

    /// Enables or disables loading external module roots (`MORF_RUNTIME_PATH`, XDG data dirs).
    pub fn external_roots(mut self, allow: bool) -> Self {
        self.cfg.external_roots = allow;
        self
    }

    /// Enables or disables auto-sourced Lua plugins beside the configuration.
    pub fn plugins(mut self, allow: bool) -> Self {
        self.cfg.plugins = allow;
        self
    }

    /// Registers a startup callback receiving a thread-safe [`AppHandle`].
    pub fn on_start<F>(mut self, hook: F) -> Self
    where
        F: FnOnce(AppHandle) + 'static,
    {
        self.cfg.on_start = Some(Box::new(hook));
        self
    }

    /// Runs the desktop shell across all Wayland outputs until shutdown.
    pub fn run(self) -> Result<(), String> {
        self.cfg.run_live()
    }

    /// Runs the shell headlessly on a virtual output of `width x height`.
    pub fn run_headless(self, width: u32, height: u32) -> Result<HeadlessApp, String> {
        self.cfg.run_headless(width, height)
    }
}
