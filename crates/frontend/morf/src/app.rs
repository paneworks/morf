//! Builder for running a Morf Lua UI as a windowed desktop application (`App`)
//! or headlessly (`HeadlessApp`).

use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use morf_host::headless::{Headless, LoadOptions};
use morf_host::process::socket_path::{select_instance, select_namespace};
use morf_host::process::supervisor::{LoadPolicy, supervise};
use morf_lua::{ExtensionGuard, LogLevel, PollerGuard};
use morf_value::IpcValue;

use crate::handle::{ActionQueue, AppHandle};
use crate::library::{
    carry_skin_fonts, ensure_embedded_library, prepend_env_path, stage_embedded_ui,
};
use crate::module::{ModuleBuilder, SharedFn, to_host_functions};
use crate::value::{FromValue, IntoValue};

pub(crate) enum UiSource {
    Source(Vec<u8>),
    File(PathBuf),
}

pub(crate) type StartHook = Box<dyn FnOnce(AppHandle)>;

pub(crate) struct LaunchConfig {
    pub(crate) ui: Option<UiSource>,
    pub(crate) skin: Option<String>,
    pub(crate) variant: Option<String>,
    pub(crate) namespace: Option<String>,
    pub(crate) instance: Option<String>,
    pub(crate) args: Vec<String>,
    pub(crate) lua_dirs: Vec<PathBuf>,
    pub(crate) lua_modules: Vec<(String, Vec<u8>)>,
    pub(crate) native_modules: Vec<(String, Vec<(String, SharedFn)>)>,
    pub(crate) initial_signals: Vec<(String, IpcValue)>,
    pub(crate) on_start: Option<StartHook>,
    pub(crate) external_roots: bool,
    pub(crate) plugins: bool,
    pub(crate) app_mode: bool,
}

impl LaunchConfig {
    pub(crate) fn new(app_mode: bool) -> Self {
        Self {
            ui: None,
            skin: None,
            variant: None,
            namespace: None,
            instance: None,
            args: Vec::new(),
            lua_dirs: Vec::new(),
            lua_modules: Vec::new(),
            native_modules: Vec::new(),
            initial_signals: Vec::new(),
            on_start: None,
            external_roots: true,
            plugins: false,
            app_mode,
        }
    }

    pub(crate) fn prepare(self, headless: bool) -> Result<Prepared, String> {
        #[cfg(feature = "kit")]
        morf_lua::register_kit();

        if self.app_mode {
            morf_host::app::enter();
        } else {
            morf_host::app::leave();
        }
        if let Some(ns) = &self.namespace {
            select_namespace(ns)?;
        }
        if let Some(inst) = &self.instance {
            select_instance(inst)?;
        }
        if !headless {
            if let Some(skin) = &self.skin {
                // SAFETY: configured during app startup before loading Lua.
                unsafe { std::env::set_var("MORF_SKIN", skin) };
            }
            if let Some(variant) = &self.variant {
                // SAFETY: configured during app startup before loading Lua.
                unsafe { std::env::set_var("MORF_KIT_VARIANT", variant) };
            }
        }
        let mut runtime_path = Vec::new();
        for dir in &self.lua_dirs {
            runtime_path.push(dir.clone());
        }
        if let Some(lib_dir) = ensure_embedded_library()? {
            if !headless {
                prepend_env_path("MORF_RUNTIME_PATH", &lib_dir);
                carry_skin_fonts(&lib_dir);
            }
            runtime_path.push(lib_dir);
        }
        // User Lua directories win over the embedded library so downstream shells
        // can extend skins, override palettes, and add custom widgets.
        for dir in self.lua_dirs.iter().rev() {
            if !headless {
                prepend_env_path("MORF_RUNTIME_PATH", dir);
                let fonts = dir.join("fonts");
                if fonts.is_dir() {
                    prepend_env_path("MORF_FONT_PATH", &fonts);
                }
                carry_skin_fonts(dir);
            }
        }
        morf_lua::arguments::install(self.args);

        for (name, val) in self.initial_signals {
            morf_lua::set_shared(&name, val);
        }

        let (entry_path, source, in_memory) = match self.ui {
            Some(UiSource::Source(bytes)) => {
                if headless && self.lua_modules.is_empty() {
                    (PathBuf::from("morf-embedded.lua"), bytes, true)
                } else {
                    let path = stage_embedded_ui(&bytes, &self.lua_modules)?;
                    (path, bytes, false)
                }
            }
            Some(UiSource::File(path)) => {
                if !self.lua_modules.is_empty() {
                    let mod_path = stage_embedded_ui(b"", &self.lua_modules)?;
                    if let Some(dir) = mod_path.parent() {
                        runtime_path.insert(0, dir.to_path_buf());
                        if !headless {
                            prepend_env_path("MORF_RUNTIME_PATH", dir);
                        }
                    }
                }
                if !headless && let Some(parent) = path.parent() {
                    let fonts = parent.join("fonts");
                    if fonts.is_dir() {
                        prepend_env_path("MORF_FONT_PATH", &fonts);
                    }
                    carry_skin_fonts(parent);
                }
                let bytes = fs::read(&path)
                    .map_err(|e| format!("could not read {}: {e}", path.display()))?;
                (path, bytes, false)
            }
            None => return Err("morf requires .ui_source(...) or .ui_file(...)".to_owned()),
        };

        let modules = Arc::new(self.native_modules);
        let ext_guard = morf_lua::register_dynamic_extension(Arc::new(move |runtime| {
            for (name, entries) in modules.iter() {
                runtime.add_native_module_owned(name, to_host_functions(entries));
            }
        }));

        let queue = Arc::new(ActionQueue::default());
        let poll_queue = Arc::clone(&queue);
        let poll_guard =
            morf_lua::register_poller(Arc::new(move |runtime| poll_queue.drain(runtime)));

        Ok(Prepared {
            entry_path,
            source,
            in_memory,
            runtime_path,
            skin: self.skin,
            variant: self.variant,
            handle: AppHandle::new(queue),
            on_start: self.on_start,
            plugins: self.plugins,
            external_roots: self.external_roots,
            _ext_guard: ext_guard,
            _poll_guard: poll_guard,
        })
    }

    pub(crate) fn run_live(self) -> Result<(), String> {
        morf_host::process::crash::install();
        // SAFETY: called on the main thread before spawning host threads.
        unsafe { morf_host::process::prepare_environment() };
        morf_io::restore_ignored_signals();
        morf_scene::set_default_rtl(match morf_value::env::var("MORF_DIRECTION").as_deref() {
            Some("rtl") => true,
            Some("ltr") => false,
            _ => morf_scene::locale_rtl_from_env(),
        });

        let prepared = self.prepare(false)?;
        if let Some(hook) = prepared.on_start {
            hook(prepared.handle.clone());
        }
        let policy = LoadPolicy {
            plugins: prepared.plugins,
            external_roots: prepared.external_roots,
        };
        let _guards = (prepared._ext_guard, prepared._poll_guard);
        supervise(prepared.entry_path, prepared.source, policy)
    }

    pub(crate) fn run_headless(self, width: u32, height: u32) -> Result<HeadlessApp, String> {
        let prepared = self.prepare(true)?;
        let mut options = LoadOptions::new(prepared.entry_path);
        options.size = (width, height);
        options.runtime_path = prepared.runtime_path;
        if prepared.in_memory {
            options.source = Some(prepared.source);
        }
        options.prelude =
            env_overlay_prelude(prepared.skin.as_deref(), prepared.variant.as_deref());
        options.policy = LoadPolicy {
            plugins: prepared.plugins,
            external_roots: prepared.external_roots,
        };
        let mut headless = Headless::load(&options).map_err(|failure| failure.error)?;
        if let Some(hook) = prepared.on_start {
            hook(prepared.handle.clone());
        }
        headless.settle(Duration::from_millis(250));
        Ok(HeadlessApp {
            headless,
            handle: prepared.handle,
            _ext_guard: prepared._ext_guard,
            _poll_guard: prepared._poll_guard,
        })
    }
}

pub(crate) struct Prepared {
    pub(crate) entry_path: PathBuf,
    pub(crate) source: Vec<u8>,
    pub(crate) in_memory: bool,
    pub(crate) runtime_path: Vec<PathBuf>,
    pub(crate) skin: Option<String>,
    pub(crate) variant: Option<String>,
    pub(crate) handle: AppHandle,
    pub(crate) on_start: Option<StartHook>,
    pub(crate) plugins: bool,
    pub(crate) external_roots: bool,
    pub(crate) _ext_guard: ExtensionGuard,
    pub(crate) _poll_guard: PollerGuard,
}

fn env_overlay_prelude(skin: Option<&str>, variant: Option<&str>) -> Option<String> {
    if skin.is_none() && variant.is_none() {
        return None;
    }
    let mut entries = Vec::new();
    if let Some(skin) = skin {
        entries.push(format!("MORF_SKIN = {:?}", skin));
    }
    if let Some(variant) = variant {
        entries.push(format!("MORF_KIT_VARIANT = {:?}", variant));
    }
    Some(format!(
        "do local _m = require('morf'); local _orig = _m.env; local _ov = {{ {} }}; _m.env = function(k) if _ov[k] ~= nil then return _ov[k] end return _orig(k) end end",
        entries.join(", ")
    ))
}

/// Configures and launches an embedded Morf windowed application from Rust.
pub struct App {
    cfg: LaunchConfig,
}

impl Default for App {
    fn default() -> Self {
        Self::new()
    }
}

impl App {
    /// Creates a new Morf windowed application builder.
    pub fn new() -> Self {
        Self {
            cfg: LaunchConfig::new(true),
        }
    }

    /// Sets the Lua UI entry script from an in-memory string (e.g. `include_str!("ui.lua")`).
    pub fn ui_source(mut self, source: impl Into<Vec<u8>>) -> Self {
        self.cfg.ui = Some(UiSource::Source(source.into()));
        self
    }

    /// Sets the Lua UI entry script from a file path on disk (supports live hot-reload).
    pub fn ui_file(mut self, path: impl Into<PathBuf>) -> Self {
        self.cfg.ui = Some(UiSource::File(path.into()));
        self
    }

    /// Prepends a directory on disk to Lua's module search path and font discovery
    /// (allowing custom `skins/<id>/skin.lua` extensions and custom Lua widgets).
    pub fn lua_dir(mut self, dir: impl Into<PathBuf>) -> Self {
        self.cfg.lua_dirs.push(dir.into());
        self
    }

    /// Embeds an additional Lua module reachable via `require(name)`.
    pub fn lua_module(mut self, name: impl Into<String>, source: impl Into<Vec<u8>>) -> Self {
        self.cfg.lua_modules.push((name.into(), source.into()));
        self
    }

    /// Registers a native Rust module reachable via `require(name)` from Lua.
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

    /// Seeds a shared reactive signal (`morf.shared(name, ...)`) before the UI starts.
    pub fn signal(mut self, name: impl Into<String>, value: impl IntoValue) -> Self {
        self.cfg
            .initial_signals
            .push((name.into(), value.into_value()));
        self
    }

    /// Sets the control socket namespace (default `"morf"`, e.g. `"eva"`).
    pub fn namespace(mut self, name: impl Into<String>) -> Self {
        self.cfg.namespace = Some(name.into());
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

    /// Runs the application on Wayland until all windows close or [`AppHandle::quit`] is called.
    pub fn run(self) -> Result<(), String> {
        self.cfg.run_live()
    }

    /// Runs the application headlessly (no compositor required) for Rust tests
    /// and offscreen rendering.
    pub fn run_headless(self, width: u32, height: u32) -> Result<HeadlessApp, String> {
        self.cfg.run_headless(width, height)
    }
}

/// A Morf application or shell running headlessly without a display server.
pub struct HeadlessApp {
    headless: Headless,
    handle: AppHandle,
    _ext_guard: ExtensionGuard,
    _poll_guard: PollerGuard,
}

impl HeadlessApp {
    /// Returns a cloneable [`AppHandle`] bound to this headless instance.
    pub fn handle(&self) -> AppHandle {
        self.handle.clone()
    }

    /// Advances virtual time and settles layout, timers, shared signals, and host actions.
    pub fn settle(&mut self, millis: u64) {
        self.headless
            .advance(Duration::from_millis(millis), Duration::from_millis(millis));
        self.headless.settle(Duration::from_millis(200));
    }

    /// Calls a Lua `morf.ipc[verb]` handler and returns its results.
    pub fn call_ipc(&mut self, verb: &str, args: &[IpcValue]) -> Result<Vec<IpcValue>, String> {
        let out = self
            .headless
            .runtime
            .call_ipc(verb, args)
            .map_err(|e| e.to_string())?;
        self.headless.settle(Duration::from_millis(100));
        Ok(out)
    }

    /// Reads a typed value from a shared signal (`morf.shared(name, ...)`).
    pub fn shared<T: FromValue>(&self, name: &str) -> Option<T> {
        self.handle.get(name)
    }

    /// Whether the Lua UI or [`AppHandle::quit`] has requested shutdown.
    pub fn quit_requested(&self) -> bool {
        self.headless.runtime.quit_requested()
    }

    /// Returns all Lua error log messages recorded so far.
    pub fn errors(&self) -> Vec<String> {
        self.headless
            .logs_at(LogLevel::Error)
            .map(|entry| entry.message.clone())
            .collect()
    }

    /// Returns the labels of all declared surfaces.
    pub fn surface_labels(&self) -> Vec<String> {
        self.headless.surfaces.iter().map(|s| s.label()).collect()
    }

    /// Renders the named surface (or the first toplevel/primary surface when `None`) to a PNG file.
    pub fn render_png(
        &mut self,
        surface: Option<&str>,
        path: impl AsRef<Path>,
    ) -> Result<(), String> {
        let index = match surface {
            Some("screen") => {
                let picture = morf_host::headless::render::render_screen(&mut self.headless, 1)?;
                return picture.save(path.as_ref());
            }
            Some(name) => self.headless.surface_index(Some(name))?,
            None => self
                .headless
                .surfaces
                .iter()
                .position(|s| s.kind == "toplevel")
                .unwrap_or(0),
        };
        let picture = morf_host::headless::render::render_surface(&mut self.headless, index, 1)?;
        picture.save(path.as_ref())
    }

    /// Returns direct access to the underlying [`Headless`] host.
    pub fn inner(&mut self) -> &mut Headless {
        &mut self.headless
    }
}
