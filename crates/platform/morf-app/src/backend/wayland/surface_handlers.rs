use smithay_client_toolkit::compositor::CompositorHandler;
use smithay_client_toolkit::output::{OutputHandler, OutputState};
use smithay_client_toolkit::session_lock::{
    SessionLock, SessionLockHandler, SessionLockSurface, SessionLockSurfaceConfigure,
};
use smithay_client_toolkit::shell::WaylandSurface;
use smithay_client_toolkit::shell::wlr_layer::{
    LayerShellHandler, LayerSurface, LayerSurfaceConfigure,
};
use smithay_client_toolkit::shell::xdg::popup::{Popup, PopupConfigure, PopupHandler};
use smithay_client_toolkit::shell::xdg::window::{Window, WindowConfigure, WindowHandler};
use std::num::NonZeroU32;
use wayland_client::protocol::{wl_output, wl_surface};
use wayland_client::{Connection, QueueHandle};

use crate::backend::wayland::{state_types::*, surface_types::*};

impl CompositorHandler for LayerState {
    fn scale_factor_changed(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        surface: &wl_surface::WlSurface,
        factor: i32,
    ) {
        if let Some(id) = self.layer_id(surface) {
            let Some(layer) = self
                .layers
                .get_mut(&id)
                .filter(|layer| layer.fractional_scale.is_none())
            else {
                return;
            };
            layer.scale_120 = factor.max(1) as u32 * 120;
            let scale_120 = layer.scale_120;
            self.events.push_back(Event::Scale { id, scale_120 });
            return;
        }
        let Some(role) = self.surface_role(surface) else {
            return;
        };
        let Some(entry) = self
            .aux_scales
            .get_mut(&role)
            .filter(|entry| entry.fractional.is_none())
        else {
            return;
        };
        let scale_120 = factor.max(1) as u32 * 120;
        if entry.scale_120 != scale_120 {
            entry.scale_120 = scale_120;
            self.events.push_back(Event::AuxScale { role, scale_120 });
        }
    }

    fn transform_changed(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        _surface: &wl_surface::WlSurface,
        _transform: wl_output::Transform,
    ) {
    }

    fn frame(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        surface: &wl_surface::WlSurface,
        time: u32,
    ) {
        self.frames_outstanding
            .borrow_mut()
            .remove(&wayland_client::Proxy::id(surface));
        if let Some(id) = self.layer_id(surface) {
            self.events.push_back(Event::Frame { id, time_ms: time });
        } else if let Some(id) = self
            .popups
            .iter()
            .find_map(|(id, popup)| (surface == popup.wl_surface()).then_some(*id))
        {
            self.events
                .push_back(Event::PopupFrame { id, time_ms: time });
        } else if let Some(id) = self
            .floatings
            .iter()
            .find_map(|(id, window)| (surface == window.wl_surface()).then_some(*id))
        {
            self.events
                .push_back(Event::ToplevelFrame { id, time_ms: time });
        } else if let Some(index) = self
            .lock_surfaces
            .iter()
            .position(|lock| surface == lock.surface.wl_surface())
        {
            self.events.push_back(Event::SessionLockFrame {
                index,
                time_ms: time,
            });
        }
    }

    fn surface_enter(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        _surface: &wl_surface::WlSurface,
        _output: &wl_output::WlOutput,
    ) {
    }

    fn surface_leave(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        _surface: &wl_surface::WlSurface,
        _output: &wl_output::WlOutput,
    ) {
    }
}

impl LayerShellHandler for LayerState {
    fn closed(&mut self, _connection: &Connection, _qh: &QueueHandle<Self>, layer: &LayerSurface) {
        let Some(id) = self.layer_id(layer.wl_surface()) else {
            return;
        };
        self.events.push_back(Event::Closed { id });
    }

    fn configure(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        layer: &LayerSurface,
        configure: LayerSurfaceConfigure,
        _serial: u32,
    ) {
        let Some(id) = self.layer_id(layer.wl_surface()) else {
            return;
        };
        self.configure_shell_surface(id, configure.new_size.0, configure.new_size.1);
    }
}

impl LayerState {
    /// Records a configure for a primary surface, in either shell role.
    ///
    /// Layer-shell and xdg-shell deliver a configure through different handlers
    /// but mean the same thing by it, so the response lives here once. A zero
    /// or absent dimension means "you choose", which is why each falls back to
    /// what the record already holds rather than to zero.
    pub(crate) fn configure_shell_surface(&mut self, id: u64, width: u32, height: u32) {
        let Some(record) = self.layers.get_mut(&id) else {
            return;
        };
        record.width = NonZeroU32::new(width).map_or(record.width, NonZeroU32::get);
        record.height = NonZeroU32::new(height).map_or(record.height, NonZeroU32::get);
        if let Some(viewport) = &record.viewport {
            viewport.set_destination(record.width as i32, record.height as i32);
        }
        record.configured = true;
        let (width, height) = (record.width, record.height);
        // sctk acknowledges the configure for us, so a surface waiting to map
        // itself may attach its buffer now.
        self.attach_blank_buffer(id);
        self.events
            .push_back(Event::Configure { id, width, height });
        // Without layer-shell the primary's size is the output's, and every
        // subsurface is placed against it.
        if id == crate::backend::wayland::PRIMARY_LAYER && self.layer_shell.is_none() {
            self.arrange_subsurfaces();
        }
    }
}

impl SessionLockHandler for LayerState {
    fn locked(
        &mut self,
        _connection: &Connection,
        qh: &QueueHandle<Self>,
        _session_lock: SessionLock,
    ) {
        // The surfaces were made when the lock was asked for; this fills in
        // any output that has appeared since, without touching the rest.
        for output in self.outputs.outputs() {
            self.create_lock_surface(output, qh);
        }
        self.events.push_back(Event::SessionLocked);
    }

    fn finished(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        _session_lock: SessionLock,
    ) {
        self.lock_surfaces.clear();
        self.forget_lock_surfaces();
        self.session_lock = None;
        self.events.push_back(Event::SessionLockFinished);
    }

    fn configure(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        surface: SessionLockSurface,
        configure: SessionLockSurfaceConfigure,
        _serial: u32,
    ) {
        let Some(index) = self
            .lock_surfaces
            .iter()
            .position(|lock| lock.surface.wl_surface() == surface.wl_surface())
        else {
            return;
        };
        let size = (configure.new_size.0.max(1), configure.new_size.1.max(1));
        self.lock_surfaces[index].size = size;
        self.events.push_back(Event::SessionLockConfigure {
            index,
            width: size.0,
            height: size.1,
        });
    }
}

impl OutputHandler for LayerState {
    fn output_state(&mut self) -> &mut OutputState {
        &mut self.outputs
    }

    fn new_output(
        &mut self,
        _connection: &Connection,
        qh: &QueueHandle<Self>,
        output: wl_output::WlOutput,
    ) {
        self.refresh_screens(None);
        self.watch_output_color(&output, qh);
        self.create_lock_surface(output, qh);
    }

    fn update_output(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        output: wl_output::WlOutput,
    ) {
        self.refresh_screens(None);
        let scale = self
            .outputs
            .info(&output)
            .map(|info| info.scale_factor.max(1) as u32)
            .unwrap_or(1);
        if let Some((index, surface)) = self
            .lock_surfaces
            .iter_mut()
            .enumerate()
            .find(|(_, surface)| surface.output == output)
            && surface.scale != scale
        {
            surface.scale = scale;
            // The scale is pending state and rides on the next frame's
            // commit; committing it alone would be a commit without a buffer,
            // which a lock surface is not allowed.
            surface.surface.wl_surface().set_buffer_scale(scale as i32);
            self.events.push_back(Event::SessionLockConfigure {
                index,
                width: surface.size.0,
                height: surface.size.1,
            });
        }
    }

    fn output_destroyed(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        output: wl_output::WlOutput,
    ) {
        // Told before the toolkit forgets it: the list must leave it out here,
        // or an output going away never changed the list at all.
        self.refresh_screens(Some(&output));
        self.forget_output_color(&output);
        if let Some(index) = self
            .lock_surfaces
            .iter()
            .position(|surface| surface.output == output)
        {
            self.lock_surfaces.remove(index);
            self.forget_lock_surface(index);
            self.events
                .push_back(Event::SessionLockSurfaceRemoved { index });
        }
    }
}

impl PopupHandler for LayerState {
    fn configure(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        popup: &Popup,
        config: PopupConfigure,
    ) {
        let Some(id) = self.popups.iter().find_map(|(id, candidate)| {
            (candidate.wl_surface() == popup.wl_surface()).then_some(*id)
        }) else {
            return;
        };
        // A configure that answers a reposition carries the token of the
        // request it answers. Recording it here is what lets a caller tell the
        // configure for the move it just asked for apart from a reactive one
        // the compositor sent on its own.
        let (width, height) = (config.width.max(1) as u32, config.height.max(1) as u32);
        if let Some(viewport) = self
            .aux_scales
            .get(&WindowId::Popup(id))
            .and_then(|entry| entry.viewport.as_ref())
        {
            viewport.set_destination(width as i32, height as i32);
        }
        self.popup_sizes.insert(id, (width, height));
        let origin = self
            .popup_parents
            .get(&id)
            .map_or((0, 0), |parent| self.popup_origin(*parent));
        let (x, y) = (config.position.0 + origin.0, config.position.1 + origin.1);
        self.events.push_back(Event::PopupConfigure {
            id,
            x,
            y,
            width,
            height,
        });
    }

    fn done(&mut self, _connection: &Connection, _qh: &QueueHandle<Self>, popup: &Popup) {
        let Some(id) = self.popups.iter().find_map(|(id, candidate)| {
            (candidate.wl_surface() == popup.wl_surface()).then_some(*id)
        }) else {
            return;
        };
        if let Some(popup) = self.popups.remove(&id) {
            self.frames_outstanding
                .borrow_mut()
                .remove(&wayland_client::Proxy::id(popup.wl_surface()));
        }
        self.popup_parents.remove(&id);
        self.popup_sizes.remove(&id);
        self.aux_scales.remove(&WindowId::Popup(id));
        self.popup_repositions.remove(&id);
        self.events.push_back(Event::PopupDone { id });
    }
}

impl WindowHandler for LayerState {
    fn request_close(
        &mut self,
        _connection: &Connection,
        _qh: &QueueHandle<Self>,
        window: &Window,
    ) {
        if let Some(id) = self.layer_id(window.wl_surface()) {
            self.events.push_back(Event::Closed { id });
            return;
        }
        let Some(id) = self.floatings.iter().find_map(|(id, candidate)| {
            (candidate.wl_surface() == window.wl_surface()).then_some(*id)
        }) else {
            return;
        };
        // `xdg_toplevel.close` asks; it does not close. The window stays
        // until its owner decides — a settings window may want to ask about
        // unsaved changes first — and is destroyed through `close_floating`.
        self.events.push_back(Event::ToplevelClose { id });
    }

    fn configure(
        &mut self,
        _connection: &Connection,
        qh: &QueueHandle<Self>,
        window: &Window,
        configure: WindowConfigure,
        _serial: u32,
    ) {
        // A primary surface standing in as a toplevel arrives here too, and
        // it is not a floating window: it belongs to the layer map and wants
        // the shared configure path.
        if let Some(id) = self.layer_id(window.wl_surface()) {
            self.configure_shell_surface(
                id,
                configure.new_size.0.map_or(0, NonZeroU32::get),
                configure.new_size.1.map_or(0, NonZeroU32::get),
            );
            return;
        }
        let Some(id) = self.floatings.iter().find_map(|(id, candidate)| {
            (candidate.wl_surface() == window.wl_surface()).then_some(*id)
        }) else {
            return;
        };
        let previous = self.floating_sizes.get(&id).copied().unwrap_or((1, 1));
        let width = configure.new_size.0.map_or(previous.0, NonZeroU32::get);
        let height = configure.new_size.1.map_or(previous.1, NonZeroU32::get);
        self.floating_sizes.insert(id, (width, height));
        let given = (
            crate::backend::wayland::helpers::toplevel_state(configure.state),
            crate::backend::wayland::helpers::wm_capabilities(configure.capabilities),
        );
        if self.floating_states.get(&id) != Some(&given) {
            self.floating_states.insert(id, given);
            // The request follows what was given.
            if let Some(config) = self.floating_configs.get_mut(&id) {
                config.maximized = given.0.maximized;
                config.fullscreen = given.0.fullscreen;
            }
            self.events.push_back(Event::ToplevelState {
                id,
                state: given.0,
                capabilities: given.1,
            });
        }
        self.apply_floating_frame(id, qh);
        let (width, height) = self.floating_surface_size(id).unwrap_or((width, height));
        self.events
            .push_back(Event::ToplevelConfigure { id, width, height });
    }
}
