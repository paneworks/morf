//! The compositor's side of a toplevel, played by a spec: the states it
//! gives a window, what it lets windows do, and the window menu it was
//! asked for.

use std::time::Duration;

use morf_app::{Backend, ToplevelState, WindowId, WmCapabilities};
use morf_value::IpcValue;

use super::TestHost;
use super::values::{field, map, string, text};

/// `field` of a spec's table as a flag, `current` when it is not given.
fn flag(table: Option<&IpcValue>, name: &str, current: bool) -> Result<bool, String> {
    match field(table, name) {
        None | Some(IpcValue::Nil) => Ok(current),
        Some(IpcValue::Boolean(on)) => Ok(*on),
        Some(other) => Err(format!("{name} must be a boolean, not {other:?}")),
    }
}

fn state_value(state: &ToplevelState) -> IpcValue {
    map(vec![
        ("maximized", IpcValue::Boolean(state.maximized)),
        ("fullscreen", IpcValue::Boolean(state.fullscreen)),
        ("activated", IpcValue::Boolean(state.activated)),
        ("suspended", IpcValue::Boolean(state.suspended)),
        ("tiled_left", IpcValue::Boolean(state.tiled_left)),
        ("tiled_right", IpcValue::Boolean(state.tiled_right)),
        ("tiled_top", IpcValue::Boolean(state.tiled_top)),
        ("tiled_bottom", IpcValue::Boolean(state.tiled_bottom)),
    ])
}

/// Gives a window states as a compositor does: `(surface label, states)`,
/// a table of the flags to change. Hands back the window's states after.
pub(super) fn window_state(
    host: &mut TestHost,
    arguments: &[IpcValue],
) -> Result<Vec<IpcValue>, String> {
    let label = arguments
        .first()
        .and_then(text)
        .ok_or("window_state wants a surface")?;
    let changes = arguments.get(1);
    let subject = host.subject()?;
    let role = subject
        .surfaces
        .iter()
        .find(|surface| surface.label() == label || surface.name == label)
        .map(|surface| surface.role)
        .ok_or_else(|| format!("no surface {label}"))?;
    let WindowId::Toplevel(id) = role else {
        return Err(format!("{label} is not a toplevel"));
    };
    let backend = subject
        .host
        .as_mut()
        .and_then(|host| host.backend.as_headless_mut())
        .ok_or("no headless compositor")?;
    let current = backend
        .toplevel_state(id)
        .ok_or_else(|| format!("{label} is not open"))?;
    let state = ToplevelState {
        maximized: flag(changes, "maximized", current.maximized)?,
        fullscreen: flag(changes, "fullscreen", current.fullscreen)?,
        activated: flag(changes, "activated", current.activated)?,
        suspended: flag(changes, "suspended", current.suspended)?,
        tiled_left: flag(changes, "tiled_left", current.tiled_left)?,
        tiled_right: flag(changes, "tiled_right", current.tiled_right)?,
        tiled_top: flag(changes, "tiled_top", current.tiled_top)?,
        tiled_bottom: flag(changes, "tiled_bottom", current.tiled_bottom)?,
    };
    backend.set_toplevel_state(id, state);
    subject.frame(Duration::ZERO);
    Ok(vec![state_value(&state)])
}

/// Says what the compositor lets every window do: a table of
/// `window_menu`, `maximize`, `fullscreen`, `minimize`, each true unless
/// given false.
pub(super) fn wm_capabilities(
    host: &mut TestHost,
    arguments: &[IpcValue],
) -> Result<Vec<IpcValue>, String> {
    let given = arguments.first();
    let capabilities = WmCapabilities {
        window_menu: flag(given, "window_menu", true)?,
        maximize: flag(given, "maximize", true)?,
        fullscreen: flag(given, "fullscreen", true)?,
        minimize: flag(given, "minimize", true)?,
    };
    let subject = host.subject()?;
    if let Some(backend) = subject
        .host
        .as_mut()
        .and_then(|host| host.backend.as_headless_mut())
    {
        backend.set_wm_capabilities(capabilities);
    }
    subject.frame(Duration::ZERO);
    Ok(Vec::new())
}

/// The window menu last asked for: `{ surface, x, y }`, or nil.
pub(super) fn window_menu(host: &mut TestHost) -> Result<Vec<IpcValue>, String> {
    let subject = host.subject()?;
    let Some((id, x, y)) = subject
        .host
        .as_mut()
        .and_then(|host| host.backend.as_headless_mut())
        .and_then(|backend| backend.window_menu())
    else {
        return Ok(vec![IpcValue::Nil]);
    };
    let label = subject
        .surfaces
        .iter()
        .find(|surface| surface.role == WindowId::Toplevel(id))
        .map(|surface| surface.label())
        .unwrap_or_default();
    Ok(vec![map(vec![
        ("surface", string(label)),
        ("x", IpcValue::Integer(i64::from(x))),
        ("y", IpcValue::Integer(i64::from(y))),
    ])])
}
