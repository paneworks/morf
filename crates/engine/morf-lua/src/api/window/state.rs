//! A toplevel's states as the compositor gives them -- maximized,
//! fullscreen, tiled on an edge, active, suspended -- what the compositor
//! lets it do, and the frame it draws round itself. Read live: a binding
//! that reads them follows every change, and `on_state_changed(state)`
//! hears it.

use luna::{Callback, CallbackReturn, Context, Table, UserRef, Value as LuaValue};
use std::collections::BTreeMap;
use std::rc::Rc;
use std::sync::Arc;

use morf_value::IpcTable;

use crate::{
    api::ui::bindings::*, api::ui::scene::*, runtime::host_types::*, runtime::state::*,
    vm::types::*,
};

/// Gives a newly registered toplevel its state signal.
pub(crate) fn register_window_state(state: &mut ReactiveState, id: u64) {
    let toplevel = state
        .windows()
        .window_surfaces
        .get(&id)
        .is_some_and(|surface| matches!(surface.kind, WindowSurfaceKind::Toplevel(_)));
    if !toplevel {
        return;
    }
    let Some(signal) = state
        .reactive_mut()
        .signal(format!("window.{id}.state"), IpcValue::Integer(0))
    else {
        return;
    };
    state.windows_mut().window_states.insert(
        id,
        WindowStates {
            signal,
            revision: 0,
            state: WindowState::default(),
            capabilities: WindowCapabilities::default(),
        },
    );
}

/// Gives a newly registered popup the signal its position's reads track.
pub(crate) fn register_popup_position(state: &mut ReactiveState, id: u64) {
    let Some(signal) = state
        .reactive_mut()
        .signal(format!("window.{id}.position"), IpcValue::Integer(0))
    else {
        return;
    };
    state.windows_mut().popup_positions.insert(
        id,
        PopupPosition {
            signal,
            revision: 0,
            at: None,
        },
    );
}

/// `win.x` / `win.y` on a popup: where the compositor put it from its
/// parent's top left, nil until it has, tracked by the binding reading it.
pub(crate) fn popup_position_field<'gc>(
    state: &mut ReactiveState,
    id: u64,
    key: &str,
) -> Option<LuaValue<'gc>> {
    if !matches!(key, "x" | "y") {
        return None;
    }
    let position = state.windows().popup_positions.get(&id).copied()?;
    if let Some(active) = state.tracking_mut().capture() {
        active.reads.insert(position.signal);
    }
    Some(position.at.map_or(LuaValue::Nil, |(x, y)| {
        LuaValue::Integer(i64::from(if key == "x" { x } else { y }))
    }))
}

/// Toplevel `id`'s states, the read tracked by the binding making it.
pub(crate) fn read_window_state(state: &mut ReactiveState, id: u64) -> Option<WindowStates> {
    let states = state.windows().window_states.get(&id).copied()?;
    if let Some(active) = state.tracking_mut().capture() {
        active.reads.insert(states.signal);
    }
    Some(states)
}

/// The frame toplevel `id` asked for.
fn asked_frame(state: &ReactiveState, id: u64) -> Option<WindowFrame> {
    match &state.windows().window_surfaces.get(&id)?.kind {
        WindowSurfaceKind::Toplevel(config) => Some(config.frame),
        _ => None,
    }
}

/// The states as a record: each flag, `tiled` (any edge) and `floating`
/// (no edge laid against anything).
fn state_fields(window: &WindowState) -> Vec<(&'static str, bool)> {
    let tiled = window.tiled_left || window.tiled_right || window.tiled_top || window.tiled_bottom;
    vec![
        ("maximized", window.maximized),
        ("fullscreen", window.fullscreen),
        ("activated", window.activated),
        ("suspended", window.suspended),
        ("tiled_left", window.tiled_left),
        ("tiled_right", window.tiled_right),
        ("tiled_top", window.tiled_top),
        ("tiled_bottom", window.tiled_bottom),
        ("tiled", tiled),
        (
            "floating",
            !tiled && !window.maximized && !window.fullscreen,
        ),
    ]
}

fn capability_fields(capabilities: &WindowCapabilities) -> [(&'static str, bool); 4] {
    [
        ("window_menu", capabilities.window_menu),
        ("maximize", capabilities.maximize),
        ("fullscreen", capabilities.fullscreen),
        ("minimize", capabilities.minimize),
    ]
}

fn flags_table<'gc>(ctx: Context<'gc>, fields: &[(&'static str, bool)]) -> Table<'gc> {
    let table = Table::new(&ctx);
    for &(name, on) in fields {
        table.set_field(ctx, name, on);
    }
    table
}

fn frame_table<'gc>(ctx: Context<'gc>, shown: [u32; 4], grip: u32) -> Table<'gc> {
    let table = Table::new(&ctx);
    for (name, value) in ["left", "top", "right", "bottom"].into_iter().zip(shown) {
        table.set_field(ctx, name, i64::from(value));
    }
    table.set_field(
        ctx,
        "grip",
        i64::from(grip.min(shown.into_iter().max().unwrap_or(0))),
    );
    table
}

fn toplevel_states(state: &mut ReactiveState, id: u64) -> Result<WindowStates, HostError> {
    if !state.windows().window_surfaces.contains_key(&id) {
        return Err(HostError("window destroyed".into()));
    }
    read_window_state(state, id).ok_or_else(|| HostError("only a toplevel has states".into()))
}

/// `win:state()`: the compositor's states, live.
pub(crate) fn window_state_method<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
) -> Callback<'gc> {
    Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let surface: UserRef<WindowSurfaceToken> = stack.consume(ctx)?;
        let states = toplevel_states(&mut state.borrow_mut(), surface.id)?;
        stack.replace(ctx, flags_table(ctx, &state_fields(&states.state)));
        Ok(CallbackReturn::Return)
    })
}

/// `win:capabilities()`: what the compositor lets the window do, live.
pub(crate) fn window_capabilities_method<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
) -> Callback<'gc> {
    Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let surface: UserRef<WindowSurfaceToken> = stack.consume(ctx)?;
        let states = toplevel_states(&mut state.borrow_mut(), surface.id)?;
        stack.replace(
            ctx,
            flags_table(ctx, &capability_fields(&states.capabilities)),
        );
        Ok(CallbackReturn::Return)
    })
}

/// A frame from Lua: `{ left, top, right, bottom, grip }`, each side
/// `margin` when not given.
pub(crate) fn parse_window_frame<'gc>(
    ctx: Context<'gc>,
    value: LuaValue<'gc>,
) -> Result<WindowFrame, String> {
    let table = match value {
        LuaValue::Nil => return Ok(WindowFrame::default()),
        LuaValue::Table(table) => table,
        _ => return Err("window frame must be a table".into()),
    };
    let length = |key: &str, default: u32| match table.get_value(ctx, key) {
        LuaValue::Nil => Ok(default),
        LuaValue::Integer(value) => u32::try_from(value)
            .ok()
            .filter(|value| *value <= 512)
            .ok_or_else(|| format!("window frame {key} must be 0..512")),
        LuaValue::Number(value) if (0.0..=512.0).contains(&value) => Ok(value.round() as u32),
        _ => Err(format!("window frame {key} must be 0..512")),
    };
    let margin = length("margin", 0)?;
    Ok(WindowFrame {
        left: length("left", margin)?,
        top: length("top", margin)?,
        right: length("right", margin)?,
        bottom: length("bottom", margin)?,
        grip: length("grip", 0)?,
    })
}

/// `win:frame([frame])`: the frame shown round the window now (`left`,
/// `top`, `right`, `bottom`, `grip`), live; given one, asks for it first.
pub(crate) fn window_frame_method<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
) -> Callback<'gc> {
    Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let (surface, value): (UserRef<WindowSurfaceToken>, LuaValue) = stack.consume(ctx)?;
        let mut state = state.borrow_mut();
        if !value.is_nil() {
            let frame = parse_window_frame(ctx, value).map_err(HostError)?;
            let changed = match state
                .windows_mut()
                .window_surfaces
                .get_mut(&surface.id)
                .map(|surface| &mut surface.kind)
            {
                Some(WindowSurfaceKind::Toplevel(config)) => {
                    std::mem::replace(&mut config.frame, frame) != frame
                }
                _ => return Err(HostError("only a toplevel has a frame".into()).into()),
            };
            state.windows_mut().window_surfaces_changed |= changed;
        }
        let states = toplevel_states(&mut state, surface.id)?;
        let frame = asked_frame(&state, surface.id).unwrap_or_default();
        stack.replace(
            ctx,
            frame_table(ctx, frame.shown(&states.state), frame.grip),
        );
        Ok(CallbackReturn::Return)
    })
}

/// `win:show_window_menu(x, y)`: the compositor's window menu at a point
/// on the window, where it offers one. Returns whether it was asked.
pub(crate) fn window_menu_method<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
) -> Callback<'gc> {
    Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let (surface, x, y): (UserRef<WindowSurfaceToken>, Option<f64>, Option<f64>) =
            stack.consume(ctx)?;
        let mut state = state.borrow_mut();
        let offered = state
            .windows()
            .window_states
            .get(&surface.id)
            .is_some_and(|states| states.capabilities.window_menu);
        let shown = state
            .windows()
            .window_surfaces
            .get(&surface.id)
            .is_some_and(|surface| surface.visible);
        let valid = offered && shown;
        if valid {
            state
                .windows_mut()
                .window_surface_actions
                .push(WindowSurfaceAction::WindowMenu {
                    id: surface.id,
                    x: x.unwrap_or(0.0).round() as i32,
                    y: y.unwrap_or(0.0).round() as i32,
                });
        }
        stack.replace(ctx, valid);
        Ok(CallbackReturn::Return)
    })
}

/// The states as the value `on_state_changed` is handed.
fn state_value(window: &WindowState, capabilities: &WindowCapabilities) -> IpcValue {
    let mut fields: BTreeMap<String, IpcValue> = state_fields(window)
        .into_iter()
        .map(|(name, on)| (name.to_owned(), IpcValue::Boolean(on)))
        .collect();
    let offered = capability_fields(capabilities)
        .into_iter()
        .map(|(name, on)| (name.to_owned(), IpcValue::Boolean(on)))
        .collect();
    fields.insert(
        "capabilities".to_owned(),
        IpcValue::Table(Arc::new(IpcTable::Map(offered))),
    );
    IpcValue::Table(Arc::new(IpcTable::Map(fields)))
}

impl Runtime {
    /// Records where the compositor put popup `id`, from its parent's top
    /// left: `win.x` and `win.y` follow it.
    pub fn set_window_surface_position(&mut self, id: u64, x: i32, y: i32) {
        let changed = {
            let mut state = self.reactive.borrow_mut();
            let Some(position) = state.windows_mut().popup_positions.get_mut(&id) else {
                return;
            };
            if position.at == Some((x, y)) {
                return;
            }
            position.at = Some((x, y));
            position.revision += 1;
            let (signal, revision) = (position.signal, position.revision);
            state
                .reactive_mut()
                .update(signal, IpcValue::Integer(revision))
        };
        if changed
            && let Err(message) = self
                .lua
                .enter(|ctx| flush_reactive(&self.reactive, ctx, self.limits))
        {
            self.reactive
                .borrow_mut()
                .log(LogLevel::Warn, format!("popup position: {message}"));
        }
    }

    /// Records what the compositor says of toplevel `id`: its states and
    /// what it may do. Bindings reading them follow, the request to
    /// maximize or go fullscreen reads as what was given, and
    /// `on_state_changed` runs. Returns whether anything changed.
    pub fn set_window_surface_state(
        &mut self,
        id: u64,
        window: WindowState,
        capabilities: WindowCapabilities,
    ) -> bool {
        let changed = {
            let mut state = self.reactive.borrow_mut();
            let Some(states) = state.windows_mut().window_states.get_mut(&id) else {
                return false;
            };
            if states.state == window && states.capabilities == capabilities {
                return false;
            }
            states.state = window;
            states.capabilities = capabilities;
            states.revision += 1;
            let (signal, revision) = (states.signal, states.revision);
            if let Some(WindowSurfaceKind::Toplevel(config)) = state
                .windows_mut()
                .window_surfaces
                .get_mut(&id)
                .map(|surface| &mut surface.kind)
            {
                config.maximized = window.maximized;
                config.fullscreen = window.fullscreen;
            }
            state
                .reactive_mut()
                .update(signal, IpcValue::Integer(revision))
        };
        if changed
            && let Err(message) = self
                .lua
                .enter(|ctx| flush_reactive(&self.reactive, ctx, self.limits))
        {
            self.reactive
                .borrow_mut()
                .log(LogLevel::Warn, format!("window state: {message}"));
        }
        self.run_window_handler(
            id,
            WindowEvent::StateChanged,
            &[state_value(&window, &capabilities)],
        );
        true
    }
}
