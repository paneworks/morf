use smithay_client_toolkit::shell::WaylandSurface;
use smithay_client_toolkit::shell::xdg::window::{Window, WindowDecorations};
use wayland_client::Proxy;
use wayland_client::protocol::wl_surface;

use crate::backend::wayland::{state_types::*, surface_types::*};

impl LayerClient {
    /// Creates an undecorated xdg toplevel surface.
    pub fn open_floating(
        &mut self,
        id: u64,
        parent: Option<u64>,
        config: ToplevelConfig,
    ) -> Result<(), WaylandError> {
        self.close_floating(id);
        let qh = self.queue.handle();
        let surface = self.state.compositor.create_surface(&qh);
        surface.set_buffer_scale(1);
        let window = self
            .state
            .xdg_shell
            .create_window(surface, WindowDecorations::None, &qh);
        if let Some(parent) = parent {
            let parent = self
                .state
                .floatings
                .get(&parent)
                .ok_or_else(|| WaylandError("floating parent is not open".into()))?;
            window.set_parent(Some(parent));
        }
        window.set_title(config.title.clone());
        window.set_app_id(config.app_id.clone());
        window.set_min_size(Some((config.minimum_width, config.minimum_height)));
        if config.maximum_width.is_some() || config.maximum_height.is_some() {
            window.set_max_size(Some((
                config.maximum_width.unwrap_or_default(),
                config.maximum_height.unwrap_or_default(),
            )));
        }
        if config.maximized {
            window.set_maximized();
        }
        if config.fullscreen {
            window.set_fullscreen(None);
        }
        if config.minimized {
            window.set_minimized();
        }
        self.state
            .floating_sizes
            .insert(id, (config.width.max(1), config.height.max(1)));
        self.state.floating_configs.insert(id, config);
        let qh = self.queue.handle();
        self.state.track_aux_scale(
            WindowId::Toplevel(id),
            window.wl_surface(),
            parent.map(WindowId::Toplevel),
            &qh,
        );
        let surface = window.wl_surface().clone();
        self.state
            .inhibit_surface_shortcuts(WindowId::Toplevel(id), &surface, &qh);
        window.wl_surface().commit();
        self.state.floatings.insert(id, window);
        self.connection
            .flush()
            .map_err(|error| WaylandError(format!("Wayland flush failed: {error}")))
    }

    /// Updates metadata and window state on a live floating toplevel.
    pub fn update_floating(
        &mut self,
        id: u64,
        config: &ToplevelConfig,
    ) -> Result<bool, WaylandError> {
        let Some(window) = self.state.floatings.get(&id) else {
            return Ok(false);
        };
        let prev = self.state.floating_configs.get(&id);
        if prev.is_none_or(|p| p.title != config.title) {
            window.set_title(config.title.clone());
        }
        if prev.is_none_or(|p| p.app_id != config.app_id) {
            window.set_app_id(config.app_id.clone());
        }
        if prev.is_none_or(|p| {
            p.minimum_width != config.minimum_width || p.minimum_height != config.minimum_height
        }) {
            window.set_min_size(Some((config.minimum_width, config.minimum_height)));
        }
        if prev.is_none_or(|p| {
            p.maximum_width != config.maximum_width || p.maximum_height != config.maximum_height
        }) {
            let max =
                (config.maximum_width.is_some() || config.maximum_height.is_some()).then(|| {
                    (
                        config.maximum_width.unwrap_or_default(),
                        config.maximum_height.unwrap_or_default(),
                    )
                });
            window.set_max_size(max);
        }
        if prev.is_none_or(|p| p.maximized != config.maximized) {
            if config.maximized {
                window.set_maximized();
            } else {
                window.unset_maximized();
            }
        }
        if prev.is_none_or(|p| p.fullscreen != config.fullscreen) {
            if config.fullscreen {
                window.set_fullscreen(None);
            } else {
                window.unset_fullscreen();
            }
        }
        if config.minimized && prev.is_none_or(|p| !p.minimized) {
            window.set_minimized();
        }
        self.state.floating_configs.insert(id, config.clone());
        self.connection
            .flush()
            .map_err(|error| WaylandError(format!("Wayland flush failed: {error}")))?;
        Ok(true)
    }

    /// Destroys the current floating window when present.
    pub fn close_floating(&mut self, id: u64) {
        self.state.release_surface_shortcuts(WindowId::Toplevel(id));
        if let Some(window) = self.state.floatings.remove(&id) {
            self.state
                .frames_outstanding
                .borrow_mut()
                .remove(&window.wl_surface().id());
        }
        self.state.aux_scales.remove(&WindowId::Toplevel(id));
        self.state.floating_sizes.remove(&id);
        self.state.floating_configs.remove(&id);
        self.forget_surface(WindowId::Toplevel(id));
    }

    pub fn start_floating_move(&self, id: u64) -> bool {
        let (Some(window), Some(seat), Some(serial)) = (
            self.state.floatings.get(&id),
            self.state.pointer_seat.as_ref(),
            self.state.latest_input_serial,
        ) else {
            return false;
        };
        window.move_(seat, serial);
        self.connection.flush().is_ok()
    }

    pub fn start_floating_resize(&self, id: u64, edge: Edge) -> bool {
        let (Some(window), Some(seat), Some(serial)) = (
            self.state.floatings.get(&id),
            self.state.pointer_seat.as_ref(),
            self.state.latest_input_serial,
        ) else {
            return false;
        };
        window.resize(seat, serial, edge.protocol());
        self.connection.flush().is_ok()
    }

    /// Returns the floating-window surface used to attach buffers.
    pub fn floating_surface(&self, id: u64) -> Option<&wl_surface::WlSurface> {
        self.state.floatings.get(&id).map(Window::wl_surface)
    }

    /// Requests a compositor callback for the next floating-window frame.
    pub fn request_floating_frame(&self, id: u64) {
        let Some(surface) = self.floating_surface(id) else {
            return;
        };
        self.request_frame_on(surface);
    }

    /// Returns an owned raw-window target for the current floating window.
    pub fn floating_window_target(&self, id: u64) -> Option<WaylandWindowTarget> {
        self.state
            .floatings
            .get(&id)
            .map(|window| self.window_target_for(window.wl_surface()))
    }
}
