use luna::{Executor, ExecutorMode, Fuel, Lua};
use morf_scene::NodeHandle;
use std::cell::RefCell;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::rc::Rc;

use crate::{
    api::install::*, api::ui::bindings::run_destroyed_hooks, runtime::host_types::*,
    runtime::state::*, vm::execute::*, vm::loader::*, vm::types::*,
};

pub(crate) mod cover;
pub(crate) mod lint;
pub(crate) mod reload_band;
mod shell_manifest;

pub(crate) use lint::lint_path;

impl Runtime {
    /// Creates a sandboxed runtime with the supplied limits.
    pub fn new(limits: Limits) -> Self {
        Self::with_screen(limits, None)
    }

    /// Creates a runtime whose `morf.screens` model contains one output.
    pub fn for_screen(limits: Limits, screen: Screen) -> Self {
        Self::with_screen(limits, Some(screen))
    }

    pub(crate) fn with_screen(limits: Limits, screen: Option<Screen>) -> Self {
        let mut lua = Lua::core();
        lua.set_memory_limit(Some(limits.memory));
        crate::vm::jit::configure(&mut lua);
        let reactive = Rc::new(StateCell::new(ReactiveState::new()));
        *reactive.borrow_mut().limits_mut() = limits;
        let module_roots = Rc::new(RefCell::new(default_module_roots()));
        install_reactive_api(
            &mut lua,
            Rc::clone(&reactive),
            Rc::clone(&module_roots),
            limits,
            screen.as_ref(),
        );
        let mut runtime = Self {
            lua,
            limits,
            reactive,
            controller_authorizer: None,
            recognizer_gate: None,
            handoff_authorizer: None,
            policy_retirement: None,
            module_roots,
            lint_queue: RefCell::new(Vec::new()),
            reload_error: RefCell::new(None),
            cover: RefCell::new(None),
        };
        crate::vm::extensions::apply_extensions(&mut runtime);
        runtime
    }

    /// Compiles and executes a Lua chunk.
    pub fn execute(&mut self, name: &str, source: &[u8]) -> Result<(), Error> {
        if let Some(parent) = Path::new(name).parent()
            && !parent.as_os_str().is_empty()
            && !self.module_roots.borrow().contains(&parent.to_path_buf())
        {
            self.module_roots
                .borrow_mut()
                .insert(0, parent.to_path_buf());
        }
        let executor = self
            .lua
            .try_enter(|ctx| {
                let closure = crate::vm::loader::load_compiled(ctx, name, source)?;
                Ok(ctx.stash(Executor::start(ctx, closure.into(), ())))
            })
            .map_err(|error| Error::Load(format!("{name}: {error}")))?;
        self.drive_top_level(executor)
    }

    fn drive_top_level(&mut self, executor: luna::StashedExecutor) -> Result<(), Error> {
        self.prepare_jit();

        let slice_fuel = self.limits.slice_fuel.max(1);
        let mut remaining = self.limits.fuel;

        loop {
            if remaining == 0 {
                self.lua.enter(|ctx| ctx.fetch(&executor).stop(&ctx));
                return Err(Error::FuelExhausted {
                    budget: self.limits.fuel,
                });
            }

            let allowance = remaining.min(slice_fuel as u64) as i32;
            let mut fuel = Fuel::with(allowance);
            crate::vm::fuel_meter::begin_slice(allowance);
            let stepped = self
                .lua
                .enter(|ctx| ctx.fetch(&executor).step(ctx, &mut fuel));
            let consumed = allowance.saturating_sub(fuel.remaining()).max(0) as u64;
            crate::vm::fuel_meter::end_slice(consumed);
            let finished = stepped.map_err(|error| Error::Runtime(error.to_string()))?;
            // Between slices, outside the arena: compile what turned hot.
            self.service_jit();
            remaining = remaining.saturating_sub(consumed.max(1));

            if finished {
                break;
            }
        }

        let mode = self.lua.enter(|ctx| ctx.fetch(&executor).mode());
        if mode != ExecutorMode::Result {
            return Err(Error::Runtime(format!(
                "execution stopped in {mode:?} mode"
            )));
        }

        let result = self
            .lua
            .execute::<()>(&executor)
            .map_err(|error| Error::Runtime(error.to_string()));
        self.lua
            .enter(|ctx| run_destroyed_hooks(&self.reactive, ctx, self.limits));
        result
    }

    /// Replaces the ordered filesystem roots used for user Lua modules.
    pub fn set_module_roots(&mut self, roots: Vec<PathBuf>) {
        *self.module_roots.borrow_mut() = roots;
    }

    /// Sets the root directory used by native shell path helpers.
    pub fn set_shell_root(&mut self, root: PathBuf) {
        self.reactive
            .borrow_mut()
            .lifecycle_mut()
            .set_shell_root(root);
    }

    /// Returns the native layer-surface settings assigned by the configuration.
    pub fn layer_surface_config(&self) -> LayerSurfaceConfig {
        self.reactive.borrow().windows().layer_surface.clone()
    }

    pub fn window_surface_configs(&self) -> Vec<WindowSurfaceConfig> {
        self.reactive.borrow().windows().configs()
    }

    pub fn take_window_surface_change(&mut self) -> bool {
        self.reactive.borrow_mut().windows_mut().take_change()
    }

    /// Takes a pending change to the shell's own layer-surface geometry.
    ///
    /// Size, anchors, margins, exclusive zone and keyboard interactivity may all
    /// be re-issued on a mapped surface, so an assignment to `morf.surface`
    /// reaches the compositor without a reconnect.
    pub fn take_layer_surface_change(&mut self) -> bool {
        self.reactive.borrow_mut().windows_mut().take_layer_change()
    }

    pub fn take_window_surface_actions(&mut self) -> Vec<WindowSurfaceAction> {
        self.reactive.borrow_mut().windows_mut().take_actions()
    }

    pub fn set_window_surface_visible(&mut self, id: u64, visible: bool) -> bool {
        self.reactive
            .borrow_mut()
            .windows_mut()
            .set_visible(id, visible)
    }

    /// How big one of morf's pixels is: what the window system converts
    /// the compositor's pixels by.
    pub fn density(&self) -> morf_value::density::Density {
        self.reactive.borrow().display().density()
    }

    /// The density, when the configuration changed it since this was last
    /// asked (a scale slider): the window system converts by it from now.
    pub fn take_density_change(&mut self) -> Option<morf_value::density::Density> {
        self.reactive
            .borrow_mut()
            .display_mut()
            .take_density_change()
    }

    /// Records what the compositor and GPU under this output can do.
    ///
    /// Published to the configuration as `morf.capabilities`, a plain table of
    /// name to value, so a shell can ask "is there screencopy here" rather than
    /// try it and read the error. And answered over IPC for `morf info`, which
    /// is the same question asked from a terminal.
    pub fn set_capabilities(&mut self, capabilities: &[(String, String)]) {
        self.reactive
            .borrow_mut()
            .display_mut()
            .set_capabilities(capabilities.to_vec());
        self.lua.enter(|ctx| {
            let Ok(morf) = ctx.get_global::<luna::Table>("morf") else {
                return;
            };
            let table = luna::Table::new(&ctx);
            for (name, value) in capabilities {
                let entry: luna::Value = match value.as_str() {
                    "true" => luna::Value::Boolean(true),
                    "false" => luna::Value::Boolean(false),
                    other => match other.parse::<i64>() {
                        Ok(number) => luna::Value::Integer(number),
                        Err(_) => luna::Value::String(ctx.intern(other.as_bytes())),
                    },
                };
                // Interned, not borrowed: the key has to outlive this call.
                let key = luna::Value::String(ctx.intern(name.as_bytes()));
                let _ = table.set(ctx, key, entry);
            }
            morf.set_field(ctx, "capabilities", table);
        });
    }

    /// Publishes what the program fixed of this process's appearance as
    /// `morf.appearance` (`skin`, `variant`), which `lib.kit.appearance`
    /// takes as this process's override.
    pub fn set_appearance(&mut self, fields: &[(String, String)]) {
        self.lua.enter(|ctx| {
            let Ok(morf) = ctx.get_global::<luna::Table>("morf") else {
                return;
            };
            let table = luna::Table::new(&ctx);
            for (name, value) in fields {
                let _ = table.set(
                    ctx,
                    ctx.intern(name.as_bytes()),
                    ctx.intern(value.as_bytes()),
                );
            }
            morf.set_field(ctx, "appearance", table);
        });
    }

    /// The list as it was recorded, for a runtime that replaces this one.
    pub fn capability_pairs(&self) -> Vec<(String, String)> {
        self.reactive.borrow().display().capabilities().to_vec()
    }

    /// The same list, as `name=value` lines for the wire.
    pub fn capabilities(&self) -> Vec<String> {
        self.reactive
            .borrow()
            .display()
            .capabilities()
            .iter()
            .map(|(name, value)| format!("{name}={value}"))
            .collect()
    }

    /// Records a warning from outside the runtime, into the same log a
    /// configuration's own diagnostics go to.
    pub fn warn(&self, message: impl Into<String>) {
        self.reactive.borrow_mut().log(LogLevel::Warn, message);
    }

    /// Drains non-fatal binding diagnostics produced since the previous call.
    pub fn take_logs(&mut self) -> Vec<LogEntry> {
        self.reactive.borrow_mut().logs_mut().take()
    }

    /// Returns bindings that currently read frame-varying scene properties.
    pub fn binding_dependencies(&self) -> Vec<String> {
        let state = self.reactive.borrow();
        let Some(graph) = state.reactive().graph() else {
            return Vec::new();
        };
        graph
            .dependencies()
            .into_iter()
            .filter_map(|entry| {
                let mut animated = entry
                    .signals
                    .into_iter()
                    .filter(|signal| {
                        state
                            .tracking()
                            .property_named(signal)
                            .is_some_and(|(node, property)| {
                                state.scene().is_animating(*node, property).unwrap_or(false)
                            })
                    })
                    .collect::<Vec<_>>();
                animated.sort();
                (!animated.is_empty()).then(|| {
                    format!(
                        "depth {}: {} <- {} (current animation values do not trigger Lua; use the target accessor)",
                        entry.depth,
                        entry.effect,
                        animated.join(", ")
                    )
                })
            })
            .collect()
    }

    /// Captures values explicitly marked for transfer to a replacement runtime.
    pub fn reloadable_state(&self) -> BTreeMap<String, IpcValue> {
        let state = self.reactive.borrow();
        state
            .lifecycle()
            .reloadables()
            .filter_map(|(name, signal)| {
                state
                    .reactive()
                    .value(signal)
                    .map(|value| (name.to_owned(), value.clone()))
            })
            .collect()
    }

    /// Seeds reloadable values before executing replacement configuration code.
    pub fn restore_reloadable_state(&mut self, values: BTreeMap<String, IpcValue>) {
        self.reactive.borrow_mut().lifecycle_mut().seed(values);
    }

    /// Takes a reload request raised by Lua configuration.
    pub fn take_reload_request(&mut self) -> Option<ReloadRequest> {
        self.reactive
            .borrow_mut()
            .lifecycle_mut()
            .take_reload_request()
    }

    /// Whether the configuration has asked the shell to stop.
    pub fn quit_requested(&self) -> bool {
        self.reactive.borrow().lifecycle().quit_requested()
    }

    /// Marks the runtime as requesting shutdown on the next host turn.
    pub fn request_quit(&self) {
        self.reactive.borrow_mut().lifecycle_mut().quit();
    }

    /// Tells every `on_reload` handler that a reload worked.
    pub fn dispatch_reload_completed(&mut self) {
        self.dispatch_reload_callbacks(None, 0);
    }

    /// Tells every `on_reload` handler that a reload failed; whether one
    /// took the failure.
    pub fn dispatch_reload_failed(&mut self, error: String) -> bool {
        self.dispatch_reload_callbacks(Some(error), 0).1 > 0
    }

    /// Runs the reload handlers from the `skip`th on with `(ok, err)`.
    /// Returns how many are registered, and how many of those run took a
    /// failure: returned true without an error.
    pub(crate) fn dispatch_reload_callbacks(
        &mut self,
        error: Option<String>,
        skip: usize,
    ) -> (usize, usize) {
        let callbacks = self.reactive.borrow().lifecycle().reload_callbacks();
        let mut args = vec![IpcValue::Boolean(error.is_none())];
        args.extend(error.map(IpcValue::String));
        let mut succeeded = 0;
        for callback in callbacks.iter().skip(skip) {
            match self
                .run_handler(|ctx, limits| execute_handler_answer(ctx, callback, &args, limits))
            {
                Ok(true) => succeeded += 1,
                Ok(false) => {}
                Err(message) => self
                    .reactive
                    .borrow_mut()
                    .log(LogLevel::Warn, format!("reload callback: {message}")),
            }
        }
        (callbacks.len(), succeeded)
    }
}

/// One shape a configuration registered with `ui.sdf_shape`, as the
/// renderer needs it.
pub struct SdfShapeProgram {
    /// The id its layers carry.
    pub id: u16,
    pub name: String,
    /// The distance function's body.
    pub wgsl: String,
    /// Its parameter names, in the order they are bound.
    pub params: Vec<String>,
}

/// One shader a configuration registered, as the host needs it.
pub struct ShaderProgram {
    /// Hash of the generated WGSL: what a node carries and the backend keys on.
    pub program: u64,
    pub wgsl: String,
    /// Byte offset of each parameter in the uniform block.
    pub offsets: Vec<u32>,
    pub uniform_size: u32,
    /// Whether the shader reads the frame clock, and so repaints every frame.
    pub reads_time: bool,
    /// Whether the shader decides its own coverage rather than colouring what
    /// the field shaped.
    pub owns_coverage: bool,
    /// Whether the shader reads what is rendered underneath, and so belongs to
    /// the composite pass rather than the field pass.
    pub samples_behind: bool,
    /// The vertex displacement's WGSL, if it has one.
    pub vertex: Option<String>,
    /// Image paths for its declared textures, in binding order.
    pub textures: Vec<String>,
    /// Its data blocks: name and element count, in binding order.
    pub data: Vec<(String, u32)>,
}

impl Runtime {
    /// Every shader the configuration registered.
    ///
    /// The host hands these to the renderer once, at startup: compiling a
    /// pipeline costs tens of milliseconds and cannot happen during a frame.
    pub fn shaders(&self) -> Vec<ShaderProgram> {
        self.reactive
            .borrow()
            .shaders()
            .values()
            .map(|shader| ShaderProgram {
                program: shader.compiled.hash,
                wgsl: shader.compiled.wgsl.clone(),
                offsets: shader
                    .compiled
                    .params
                    .iter()
                    .map(|slot| slot.offset)
                    .collect(),
                uniform_size: shader.compiled.uniform_size,
                reads_time: shader.compiled.reads_time,
                owns_coverage: shader.kind == morf_shader::ShaderKind::Surface,
                samples_behind: shader.kind == morf_shader::ShaderKind::Effect,
                vertex: shader.vertex.as_ref().map(|compiled| compiled.wgsl.clone()),
                textures: shader.texture_paths.clone(),
                data: shader.compiled.data.clone(),
            })
            .collect()
    }

    /// Whether any registered shader animates on its own.
    ///
    /// Every shape the configuration registered, by id.
    pub fn sdf_shapes(&self) -> Vec<SdfShapeProgram> {
        self.reactive
            .borrow()
            .sdf_shapes()
            .iter()
            .map(|shape| SdfShapeProgram {
                id: shape.id,
                name: shape.name.clone(),
                wgsl: shape.wgsl.clone(),
                params: shape.params.iter().map(|(name, _)| name.clone()).collect(),
            })
            .collect()
    }

    /// A shader that reads the clock has to repaint every frame; one that does
    /// not costs nothing after the first. Derived from the compiler rather than
    /// declared, so it cannot be forgotten.
    pub fn shaders_animate(&self) -> bool {
        self.reactive.borrow().shaders().values().any(|shader| {
            shader.compiled.reads_time
                || shader
                    .vertex
                    .as_ref()
                    .is_some_and(|vertex| vertex.reads_time)
        })
    }
}
