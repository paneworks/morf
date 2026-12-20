//! A window's blend space, live on every kind: `win.blend` reads it, and an
//! assignment draws the surface in the new space from its next frame.

use super::*;

/// `win.blend`: the space the window's own setting names.
pub(crate) fn window_blend_field<'gc>(
    ctx: Context<'gc>,
    state: &ReactiveState,
    id: u64,
) -> Result<LuaValue<'gc>, HostError> {
    let surface = state
        .windows()
        .window_surfaces
        .get(&id)
        .ok_or_else(|| HostError("window destroyed".into()))?;
    Ok(LuaValue::String(
        ctx.intern(surface.kind.blend().as_bytes()),
    ))
}

/// `win.blend = "linear" | "srgb"` on a popup, a toplevel or a layer.
pub(crate) fn set_window_blend(
    state: &mut ReactiveState,
    id: u64,
    value: LuaValue<'_>,
) -> Result<(), HostError> {
    let blend = parse_blend(value).map_err(HostError)?;
    let surface = state
        .windows_mut()
        .window_surfaces
        .get_mut(&id)
        .ok_or_else(|| HostError("window destroyed".into()))?;
    let setting = surface.kind.blend_mut();
    if *setting != blend {
        *setting = blend;
        state.windows_mut().window_surfaces_changed = true;
    }
    Ok(())
}
