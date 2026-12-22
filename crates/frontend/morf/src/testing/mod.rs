//! Headless `check`, GPU `render`, Lua spec runner, and skin/kit contract
//! checks for testing Rust+Lua apps and shells without a Wayland compositor.

mod kit_lua;
mod skin_check;
mod skin_report;
mod spec_runner;
mod test_host;

use std::path::{Path, PathBuf};

use morf_lua::{LogEntry, LogLevel};

use crate::app::{App, HeadlessApp};
use crate::module::ModuleBuilder;
use crate::shell::Shell;
use crate::value::IntoValue;
use morf_value::IpcValue;

pub use kit_lua::{run_kit_lua, run_kit_lua_file};
/// Gives programs a spec starts default signals, whatever this process was
/// started ignoring. Call first, before any thread.
pub use morf_io::restore_ignored_signals;
pub use skin_check::{check_kit, check_skin};
pub use skin_report::{
    ContrastFailure, ControlCost, InlineTiming, RectCount, SectionSlots, SkinReport, skin_report,
};
pub use spec_runner::{SpecCase, SpecOptions, SpecReport, run_lua_spec};

/// Result of checking a Morf Lua configuration, kit, or skin headlessly.
#[derive(Clone, Debug, Default)]
pub struct CheckReport {
    /// Fatal load errors or Lua runtime errors logged during layout and settling.
    pub errors: Vec<String>,
    /// Non-fatal lint warnings or unstable layout bindings.
    pub warnings: Vec<String>,
    /// Informational notes emitted by skin/kit checks.
    pub notes: Vec<String>,
    /// Labels of all surfaces declared by the configuration.
    pub surfaces: Vec<String>,
    /// How many nodes each of `surfaces` holds, in the same order.
    pub nodes: Vec<usize>,
}

impl CheckReport {
    /// Returns `true` when no errors were reported.
    pub fn is_ok(&self) -> bool {
        self.errors.is_empty()
    }
}

/// Options shared by [`check_file`], [`check_source`], and [`render_file_png`].
pub struct TestOptions {
    /// Virtual output size `(width, height)` in logical pixels.
    pub size: (u32, u32),
    /// Optional skin override (`"adwaita"`, `"pixel"`, `"tsugumori"`, `"material"`, or custom).
    pub skin: Option<String>,
    /// Optional color variant (`"light"`, `"dark"`, `"high_contrast"`).
    pub variant: Option<String>,
    /// Extra directories prepended to Lua's module search path.
    pub lua_dirs: Vec<PathBuf>,
    /// Positional arguments exposed to Lua in `morf.operands`.
    pub args: Vec<String>,
    /// Whether to run in windowed application mode (`true`) or shell mode (`false`).
    pub app_mode: bool,
    /// Disable session D-Bus connections during headless checks.
    pub no_dbus: bool,
    /// Milliseconds of virtual time to settle after loading.
    pub settle_ms: u64,
    /// Initial shared signals to seed before loading Lua.
    pub signals: Vec<(String, IpcValue)>,
    /// IPC calls (a verb and its arguments) made in order once the
    /// configuration has loaded, each followed by a settle of up to five
    /// seconds, before `settle_ms` passes.
    pub calls: Vec<(String, Vec<IpcValue>)>,
    native_hooks: Vec<Box<dyn FnOnce(TargetBuilder) -> TargetBuilder>>,
}

enum TargetBuilder {
    App(App),
    Shell(Shell),
}

impl Default for TestOptions {
    fn default() -> Self {
        Self {
            size: (1280, 800),
            skin: None,
            variant: None,
            lua_dirs: Vec::new(),
            args: Vec::new(),
            app_mode: false,
            no_dbus: true,
            settle_ms: 250,
            signals: Vec::new(),
            calls: Vec::new(),
            native_hooks: Vec::new(),
        }
    }
}

impl TestOptions {
    /// Sets the virtual output dimensions.
    pub fn size(mut self, width: u32, height: u32) -> Self {
        self.size = (width, height);
        self
    }

    /// Sets the active skin name.
    pub fn skin(mut self, skin: impl Into<String>) -> Self {
        self.skin = Some(skin.into());
        self
    }

    /// Sets the active color variant.
    pub fn variant(mut self, variant: impl Into<String>) -> Self {
        self.variant = Some(variant.into());
        self
    }

    /// Prepends a Lua directory (e.g. a downstream shell root).
    pub fn lua_dir(mut self, dir: impl Into<PathBuf>) -> Self {
        self.lua_dirs.push(dir.into());
        self
    }

    /// Sets positional arguments exposed in `morf.operands`.
    pub fn args<I, S>(mut self, args: I) -> Self
    where
        I: IntoIterator<Item = S>,
        S: Into<String>,
    {
        self.args = args.into_iter().map(Into::into).collect();
        self
    }

    /// Runs the configuration in windowed app mode (`true`) or shell mode (`false`).
    pub fn app_mode(mut self, on: bool) -> Self {
        self.app_mode = on;
        self
    }

    /// Makes an IPC call once the configuration has loaded (see `calls`).
    pub fn call(mut self, verb: impl Into<String>, args: Vec<IpcValue>) -> Self {
        self.calls.push((verb.into(), args));
        self
    }

    /// Seeds a shared reactive signal before loading Lua.
    pub fn signal(mut self, name: impl Into<String>, value: impl IntoValue) -> Self {
        self.signals.push((name.into(), value.into_value()));
        self
    }

    /// Registers a native Rust module available to Lua during the check/render.
    pub fn module<F>(mut self, name: impl Into<String> + 'static, build: F) -> Self
    where
        F: FnOnce(&mut ModuleBuilder) + 'static,
    {
        let name = name.into();
        self.native_hooks.push(Box::new(move |target| match target {
            TargetBuilder::App(app) => TargetBuilder::App(app.module(name, build)),
            TargetBuilder::Shell(shell) => TargetBuilder::Shell(shell.module(name, build)),
        }));
        self
    }
}

/// Checks a Lua file on disk headlessly and returns all errors, warnings, and surfaces.
pub fn check_file(path: impl AsRef<Path>, mut options: TestOptions) -> CheckReport {
    let (settle_ms, calls) = (options.settle_ms, std::mem::take(&mut options.calls));
    match load_headless(Some(path.as_ref()), None, options) {
        Ok(mut app) => checked(&mut app, &calls, settle_ms),
        Err(error) => CheckReport {
            errors: vec![error],
            ..CheckReport::default()
        },
    }
}

/// Checks an in-memory Lua UI script headlessly and returns all errors, warnings, and surfaces.
pub fn check_source(source: impl Into<Vec<u8>>, mut options: TestOptions) -> CheckReport {
    let (settle_ms, calls) = (options.settle_ms, std::mem::take(&mut options.calls));
    let bytes = source.into();
    match load_headless(None, Some(bytes), options) {
        Ok(mut app) => checked(&mut app, &calls, settle_ms),
        Err(error) => CheckReport {
            errors: vec![error],
            ..CheckReport::default()
        },
    }
}

/// Loads a Lua file headlessly and renders the chosen surface (or `"screen"` / default) to PNG.
pub fn render_file_png(
    path: impl AsRef<Path>,
    surface: Option<&str>,
    out_png: impl AsRef<Path>,
    mut options: TestOptions,
) -> Result<CheckReport, String> {
    let (settle_ms, calls) = (options.settle_ms, std::mem::take(&mut options.calls));
    let mut app = load_headless(Some(path.as_ref()), None, options)?;
    let failed = drive(&mut app, &calls, settle_ms);
    app.render_png(surface, out_png)?;
    let mut report = collect_report(&mut app);
    report.errors.extend(failed);
    Ok(report)
}

/// Makes `calls` in order, each followed by a settle of up to five seconds,
/// then lets `settle_ms` pass. Returns the calls that failed.
fn drive(app: &mut HeadlessApp, calls: &[(String, Vec<IpcValue>)], settle_ms: u64) -> Vec<String> {
    let mut failed = Vec::new();
    for (verb, args) in calls {
        let headless = app.inner();
        if let Err(error) = headless.runtime.call_ipc(verb, args) {
            failed.push(format!("ipc {verb}: {error}"));
        }
        headless.settle(std::time::Duration::from_secs(5));
    }
    if settle_ms > 0 {
        app.settle(settle_ms);
    }
    failed
}

/// What a check of `app` found once `calls` were made and `settle_ms` passed.
fn checked(
    app: &mut HeadlessApp,
    calls: &[(String, Vec<IpcValue>)],
    settle_ms: u64,
) -> CheckReport {
    let failed = drive(app, calls, settle_ms);
    let mut report = collect_report(app);
    report.errors.extend(failed);
    report
}

/// Writes LuaLS type stub files (`morf.lua`, `morf/ui.lua`, and with the
/// kit `kit.lua`, from `lib.kit.luals`) into `dir`.
pub fn write_type_defs(dir: impl AsRef<Path>) -> Result<(), String> {
    let dir = dir.as_ref();
    #[cfg_attr(not(feature = "kit"), allow(unused_mut))]
    let mut files = morf_lua::generate_types();
    #[cfg(feature = "kit")]
    files.push((
        "kit.lua".to_owned(),
        run_kit_lua("kit-types", "return require(\"lib.kit.luals\")()")?,
    ));
    for (rel, content) in files {
        let dest = dir.join(rel);
        if let Some(parent) = dest.parent() {
            std::fs::create_dir_all(parent)
                .map_err(|e| format!("could not create {}: {e}", parent.display()))?;
        }
        std::fs::write(&dest, content)
            .map_err(|e| format!("could not write {}: {e}", dest.display()))?;
    }
    Ok(())
}

/// Returns true when a log entry represents a Lua error or failed callback/handler.
pub(crate) fn is_error(entry: &LogEntry) -> bool {
    if entry.level >= LogLevel::Error {
        return true;
    }
    if entry.level < LogLevel::Warn || entry.message.starts_with("lint:") {
        return false;
    }
    let message = entry.message.as_str();
    let located = message.match_indices(".lua:").any(|(at, _)| {
        message[at + 5..]
            .chars()
            .next()
            .is_some_and(|next| next.is_ascii_digit())
    });
    located
        || [
            "callback:",
            "handler:",
            "binding:",
            "Loader:",
            "view:",
            "on_finished:",
            "on_destroyed:",
            "runtime error",
        ]
        .iter()
        .any(|marker| message.contains(marker))
}

fn load_headless(
    path: Option<&Path>,
    source: Option<Vec<u8>>,
    options: TestOptions,
) -> Result<HeadlessApp, String> {
    if options.no_dbus {
        morf_host::headless::env::isolate_from_session(true);
    }
    let (w, h) = options.size;
    let mut target = if options.app_mode {
        let mut a = App::new();
        if let Some(p) = path {
            a = a.ui_file(p);
        } else if let Some(s) = source {
            a = a.ui_source(s);
        }
        if let Some(skin) = options.skin {
            a = a.skin(skin);
        }
        if let Some(variant) = options.variant {
            a = a.variant(variant);
        }
        for dir in options.lua_dirs {
            a = a.lua_dir(dir);
        }
        a = a.args(options.args);
        for (k, v) in options.signals {
            a = a.signal(k, v);
        }
        TargetBuilder::App(a)
    } else {
        let mut sh = Shell::new();
        if let Some(p) = path {
            sh = sh.ui_file(p);
        } else if let Some(s) = source {
            sh = sh.ui_source(s);
        }
        if let Some(skin) = options.skin {
            sh = sh.skin(skin);
        }
        if let Some(variant) = options.variant {
            sh = sh.variant(variant);
        }
        for dir in options.lua_dirs {
            sh = sh.lua_dir(dir);
        }
        sh = sh.args(options.args);
        for (k, v) in options.signals {
            sh = sh.signal(k, v);
        }
        TargetBuilder::Shell(sh)
    };

    for hook in options.native_hooks {
        target = hook(target);
    }

    match target {
        TargetBuilder::App(a) => a.run_headless(w, h),
        TargetBuilder::Shell(sh) => sh.run_headless(w, h),
    }
}

fn collect_report(app: &mut HeadlessApp) -> CheckReport {
    let mut report = CheckReport {
        surfaces: app.surface_labels(),
        ..CheckReport::default()
    };
    let headless = app.inner();
    for problem in &headless.problems {
        report.errors.push(problem.clone());
    }
    for entry in headless.logs_at(LogLevel::Warn) {
        if is_error(entry) {
            report.errors.push(entry.message.clone());
        } else if !report.warnings.contains(&entry.message) {
            report.warnings.push(entry.message.clone());
        }
    }
    for surface in &headless.surfaces {
        if !surface.stable {
            report.warnings.push(format!(
                "{}: layout did not stabilize across passes",
                surface.label()
            ));
        }
        report.nodes.push(node_count(headless, surface.root));
    }
    report
}

/// Counts the nodes under `root`, itself included.
fn node_count(headless: &morf_host::headless::Headless, root: morf_scene::NodeHandle) -> usize {
    let scene = headless.runtime.scene();
    let mut count = 0;
    let mut pending = vec![root];
    while let Some(node) = pending.pop() {
        count += 1;
        if let Ok(children) = scene.children(node) {
            pending.extend(children.iter().copied());
        }
    }
    count
}
