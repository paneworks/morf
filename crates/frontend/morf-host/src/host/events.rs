use morf_app::Backend;
use morf_lua::Runtime;

use morf_app::{Event, PRIMARY_LAYER, WindowId, physical_size};
use std::sync::mpsc;

use crate::host::windows::Kind;
use crate::{
    host::layers::*, host::surfaces::*, input::keys::*, input::pointer::*, lock::*,
    paint::pacing::*,
};

pub fn handle_surface_event(
    runtime: &mut Runtime,
    client: &mut dyn Backend,
    desktop: &mut dyn morf_desktop::Desktop,
    state: &mut SurfaceEventState,
    event: Event,
    tx: Option<&mpsc::Sender<SupervisorMessage>>,
    name: &str,
) -> Result<bool, String> {
    let mut repaint = false;
    // Then selections and drags, which need the layout and the client.
    let event = match crate::input::drag::handle_data_event(runtime, client, desktop, state, event)
    {
        Ok(repaint) => return repaint,
        Err(event) => event,
    };
    // Then the pointer and the fingers, which need only the layouts.
    let layouts = LayerLayouts {
        layout: &state.layout,
        windows: &state.windows,
    };
    let event = match handle_pointer_event(
        runtime,
        &mut crate::input::cursor::BackendCursor(&mut *client),
        &mut state.input,
        &layouts,
        event,
    )? {
        Ok(repaint) => return Ok(repaint),
        Err(event) => event,
    };
    match event {
        Event::Configure { id, .. } if id == PRIMARY_LAYER => {
            let (width, height) = client.physical_size();
            crate::paint::cover::before_resize(state, client, name, (width, height));
            state.painter.resize(width, height);
            apply_primary_opaque(runtime, client);
            repaint = true;
        }
        Event::Scale { id, .. } if id == PRIMARY_LAYER => {
            let (width, height) = client.physical_size();
            crate::paint::cover::before_resize(state, client, name, (width, height));
            state.painter.resize(width, height);
            for surface in state
                .windows
                .values_mut()
                .filter(|surface| surface.layer_config.is_none())
            {
                if let Some(renderer) = &mut surface.renderer {
                    let role = if surface.popup_config.is_some() {
                        WindowId::Popup(surface.id)
                    } else {
                        WindowId::Toplevel(surface.id)
                    };
                    let (width, height) = client.buffer_size(role).unwrap_or_else(|| {
                        physical_size((surface.width, surface.height), client.primary_scale_120())
                    });
                    if renderer.backend_mut().target_size() != (width, height) {
                        renderer.resize(width, height);
                        surface.needs_paint = true;
                    }
                }
            }
            apply_primary_opaque(runtime, client);
            repaint = true;
        }
        Event::Configure { id, width, height } => {
            repaint |= layer_surface_configure(runtime, client, state, id, width, height)?;
        }
        Event::Scale { id, .. } => {
            repaint |= layer_surface_scale(client, state, id)?;
        }
        Event::Frame { id, time_ms } => {
            repaint |= tick_surface_frame(runtime, client, state, WindowId::Layer(id), time_ms)?;
        }
        Event::Closed { id } if id == PRIMARY_LAYER => {
            return Err(crate::process::supervisor::SURFACE_CLOSED.to_owned());
        }
        Event::Closed { id } => layer_surface_closed(runtime, client, state, id),
        Event::Clipboard { text } => {
            repaint |= runtime.dispatch_clipboard(text);
        }
        Event::KeyboardFocus { active } => repaint |= runtime.dispatch_keyboard_focus(active),
        Event::SurfaceKeyboard { surface, focused } => {
            // The node with focus shows it only while its surface has the
            // keyboard, and shows it again when the keyboard comes back.
            if let Some(root) = surface_root(surface, state.primary_root, &state.windows) {
                repaint |= runtime.set_focus_active(root, focused);
                state.keyboard_changes.push((root, focused));
            }
            if let Some(window) = surface_window(surface) {
                repaint |= runtime.dispatch_surface_focus(window, focused);
            }
        }
        Event::SurfacePointer { surface, inside } => {
            if let Some(window) = surface_window(surface) {
                repaint |= runtime.dispatch_surface_pointer(window, inside);
            }
        }
        Event::OfferRead { .. }
        | Event::DragEnter { .. }
        | Event::DragMotion { .. }
        | Event::DragLeave { .. }
        | Event::Drop { .. }
        | Event::DragSourceEnded { .. } => {}
        Event::InputMethod(state) => {
            repaint |= runtime.dispatch_input_method(
                state.active,
                state.surrounding_text,
                state.cursor,
                state.anchor,
                state.serial,
            );
        }
        Event::TextInput(state) => {
            repaint |= runtime.dispatch_text_input(
                state.focused,
                state.preedit,
                state.preedit_begin,
                state.preedit_end,
                state.commit,
                state.delete_before,
                state.delete_after,
                state.serial,
            );
        }
        Event::Key {
            surface,
            pressed,
            repeat,
            keysym,
            text,
            modifiers,
        } => {
            repaint |= surface_key(
                runtime,
                state,
                surface,
                KeyAction::of(pressed, repeat),
                keysym,
                text.as_deref(),
                modifiers,
            );
        }
        Event::PopupConfigure {
            id,
            x,
            y,
            width,
            height,
        } => {
            if let Some(surface) = state.windows.get_mut(Kind::Popup, id) {
                let initial = !surface.configured && surface.layout.is_none();
                surface.configured = true;
                surface.width = width.max(1);
                surface.height = height.max(1);
                runtime.set_window_surface_position(surface.id, x, y);
                runtime.set_window_surface_size(surface.id, surface.width, surface.height);
                let (physical_width, physical_height) =
                    client.buffer_size(WindowId::Popup(id)).unwrap_or_else(|| {
                        physical_size(
                            (surface.width, surface.height),
                            client.surface_scale_120(WindowId::Popup(id)),
                        )
                    });
                if let Some(renderer) = &mut surface.renderer
                    && renderer.backend_mut().target_size() != (physical_width, physical_height)
                {
                    renderer.resize(physical_width, physical_height);
                }
                if initial || surface.updates_enabled {
                    surface.needs_paint = true;
                    repaint = true;
                }
            }
        }
        Event::ShortcutsInhibited { active } => {
            repaint |= runtime.dispatch_shortcuts_inhibited(active);
        }
        Event::AuxScale { role, scale_120 } => {
            let surface = match role {
                WindowId::Popup(id) => state.windows.get_mut(Kind::Popup, id),
                WindowId::Toplevel(id) => state.windows.get_mut(Kind::Toplevel, id),
                WindowId::Layer(_) | WindowId::Lock(_) => None,
            };
            if let Some(surface) = surface {
                if let Some(renderer) = &mut surface.renderer {
                    let (width, height) = client.buffer_size(role).unwrap_or_else(|| {
                        physical_size((surface.width, surface.height), scale_120)
                    });
                    if renderer.backend_mut().target_size() != (width, height) {
                        renderer.resize(width, height);
                    }
                }
                surface.needs_paint = true;
                repaint = true;
            }
        }
        Event::PopupFrame { id, time_ms } => {
            repaint |= tick_surface_frame(runtime, client, state, WindowId::Popup(id), time_ms)?;
        }
        Event::PopupDone { id } => {
            if let Some(surface) = state.windows.remove(Kind::Popup, id) {
                runtime.set_window_surface_visible(surface.id, false);
                repaint |= runtime.dispatch_window_closed(surface.id);
            }
        }
        Event::ToplevelConfigure { id, width, height } => {
            if let Some(surface) = state.windows.get_mut(Kind::Toplevel, id) {
                let initial = !surface.configured && surface.layout.is_none();
                surface.configured = true;
                surface.width = width.max(1);
                surface.height = height.max(1);
                runtime.set_window_surface_size(surface.id, surface.width, surface.height);
                let (physical_width, physical_height) = client
                    .buffer_size(WindowId::Toplevel(id))
                    .unwrap_or_else(|| {
                        physical_size(
                            (surface.width, surface.height),
                            client.surface_scale_120(WindowId::Toplevel(id)),
                        )
                    });
                if let Some(renderer) = &mut surface.renderer
                    && renderer.backend_mut().target_size() != (physical_width, physical_height)
                {
                    renderer.resize(physical_width, physical_height);
                }
                if initial || surface.updates_enabled {
                    surface.needs_paint = true;
                    repaint = true;
                }
            }
        }
        Event::ToplevelState {
            id,
            state: given,
            capabilities,
        } => {
            if let Some(surface) = state.windows.get_mut(Kind::Toplevel, id) {
                if let Some(config) = &mut surface.floating_config {
                    config.maximized = given.maximized;
                    config.fullscreen = given.fullscreen;
                }
                repaint |= runtime.set_window_surface_state(
                    surface.id,
                    morf_lua::WindowState {
                        maximized: given.maximized,
                        fullscreen: given.fullscreen,
                        activated: given.activated,
                        tiled_left: given.tiled_left,
                        tiled_right: given.tiled_right,
                        tiled_top: given.tiled_top,
                        tiled_bottom: given.tiled_bottom,
                        suspended: given.suspended,
                    },
                    morf_lua::WindowCapabilities {
                        window_menu: capabilities.window_menu,
                        maximize: capabilities.maximize,
                        fullscreen: capabilities.fullscreen,
                        minimize: capabilities.minimize,
                    },
                );
            }
        }
        Event::ToplevelFrame { id, time_ms } => {
            repaint |= tick_surface_frame(runtime, client, state, WindowId::Toplevel(id), time_ms)?;
        }
        Event::ToplevelClose { id } => {
            // A request, not a close: the window stays until the
            // configuration's `on_close_requested` lets it go, and then the
            // next sync takes it down like any hidden window.
            if state.windows.contains(Kind::Toplevel, id) {
                repaint |= runtime.request_window_close(id);
            }
        }
        // Already taken above, by the pointer path.
        Event::PointerMotion { .. }
        | Event::PointerLeave { .. }
        | Event::PointerAxis { .. }
        | Event::PointerButton { .. }
        | Event::TouchDown { .. }
        | Event::TouchMotion { .. }
        | Event::TouchUp { .. }
        | Event::TouchCancel => {}
        Event::SessionLocked
        | Event::SessionLockFinished
        | Event::SessionLockConfigure { .. }
        | Event::SessionLockSurfaceRemoved { .. }
        | Event::SessionLockFrame { .. } => {}
        Event::Screens(screens) => {
            // This client sees every output, not just the one it draws to. The
            // supervisor records the list and hands it back to every worker, so
            // each runtime's `morf.screens` follows the hotplug rather than
            // keeping the entry for a monitor that has gone away.
            // A host with no supervisor (headless) has its outputs given.
            if let Some(tx) = tx {
                tx.send(SupervisorMessage::Worker(WorkerMessage::Screens {
                    output: name.to_owned(),
                    screens,
                }))
                .map_err(|_| "output supervisor stopped".to_owned())?;
            }
        }
    }
    Ok(repaint)
}

/// Which of the configuration's surfaces a role is: `Some(None)` for the
/// shell's own, `Some(Some(id))` for a window, `None` for one the engine
/// keeps for itself (the backdrop, the edge reservers, a lock surface).
fn surface_window(surface: morf_app::WindowId) -> Option<Option<u64>> {
    use morf_app::WindowId;
    match surface {
        WindowId::Layer(morf_app::PRIMARY_LAYER) => Some(None),
        WindowId::Layer(layer) => crate::host::layers::window_surface_id(layer)
            .filter(|_| layer < crate::host::layers::RESERVE_LAYER_BASE)
            .map(Some),
        WindowId::Popup(id) | WindowId::Toplevel(id) => Some(Some(id)),
        WindowId::Lock(_) => None,
    }
}
