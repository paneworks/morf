//! What a headless compositor does with a toplevel: the states it gives it
//! -- maximized and fullscreen when it asks and may be, tiled or suspended
//! when a script says so -- what it lets it do, and the frame round it.

use super::HeadlessBackend;
use crate::{
    Event, FrameMargins, InputRect, ToplevelConfig, ToplevelState, WindowId, WmCapabilities,
};

/// One toplevel as the headless compositor keeps it.
#[derive(Clone, Debug, Default, PartialEq)]
pub(super) struct Toplevel {
    state: ToplevelState,
    /// What it last asked for: maximized, fullscreen.
    asked: (bool, bool),
    /// Its window's size while it floats, given back when it floats again.
    floating: (u32, u32),
    /// Its window's size now.
    size: (u32, u32),
    frame: FrameMargins,
}

impl Toplevel {
    fn fills_output(&self) -> bool {
        self.state.maximized || self.state.fullscreen
    }
}

impl HeadlessBackend {
    /// Opens toplevel `id` as `config` asks: maximized or fullscreen when
    /// it asks and the compositor offers it, active, and configured.
    pub(super) fn open_toplevel(&mut self, id: u64, config: &ToplevelConfig) {
        let floating = (config.width.max(1), config.height.max(1));
        let state = ToplevelState {
            maximized: config.maximized && self.capabilities.maximize,
            fullscreen: config.fullscreen && self.capabilities.fullscreen,
            activated: true,
            ..ToplevelState::default()
        };
        self.toplevels.insert(
            id,
            Toplevel {
                state,
                asked: (config.maximized, config.fullscreen),
                floating,
                size: floating,
                frame: config.frame,
            },
        );
        self.events.push_back(Event::ToplevelState {
            id,
            state,
            capabilities: self.capabilities,
        });
        self.fit_toplevel(id);
    }

    /// A live toplevel's new settings: a request to maximize or go
    /// fullscreen answered as the compositor can, a new frame put round it.
    /// Returns whether `id` is open.
    pub(super) fn update_toplevel_request(&mut self, id: u64, config: &ToplevelConfig) -> bool {
        let capabilities = self.capabilities;
        let Some(record) = self.toplevels.get_mut(&id) else {
            return false;
        };
        let mut state = record.state;
        if config.maximized != record.asked.0 && capabilities.maximize {
            state.maximized = config.maximized;
        }
        if config.fullscreen != record.asked.1 && capabilities.fullscreen {
            state.fullscreen = config.fullscreen;
        }
        record.asked = (config.maximized, config.fullscreen);
        let reframed = record.frame != config.frame;
        record.frame = config.frame;
        if state != record.state {
            self.set_toplevel_state(id, state);
        } else if reframed {
            self.fit_toplevel(id);
        }
        true
    }

    /// Gives toplevel `id` the states a compositor would -- a script
    /// tiling it, maximizing it, hiding it -- and configures it for them.
    pub fn set_toplevel_state(&mut self, id: u64, state: ToplevelState) {
        let Some(record) = self.toplevels.get_mut(&id) else {
            return;
        };
        if record.state == state {
            return;
        }
        if !record.fills_output() {
            record.floating = record.size;
        }
        record.state = state;
        record.asked = (state.maximized, state.fullscreen);
        self.events.push_back(Event::ToplevelState {
            id,
            state,
            capabilities: self.capabilities,
        });
        self.fit_toplevel(id);
    }

    /// What the compositor lets every toplevel do from now on, told to each.
    pub fn set_wm_capabilities(&mut self, capabilities: WmCapabilities) {
        if self.capabilities == capabilities {
            return;
        }
        self.capabilities = capabilities;
        let ids: Vec<u64> = self.toplevels.keys().copied().collect();
        for id in ids {
            let state = self.toplevels[&id].state;
            self.events.push_back(Event::ToplevelState {
                id,
                state,
                capabilities,
            });
            self.fit_toplevel(id);
        }
    }

    /// The states toplevel `id` was last given.
    pub fn toplevel_state(&self, id: u64) -> Option<ToplevelState> {
        self.toplevels.get(&id).map(|record| record.state)
    }

    /// Toplevel `id`'s window on its surface: what a compositor takes as
    /// the window, its frame aside.
    pub fn window_geometry(&self, id: u64) -> Option<InputRect> {
        let record = self.toplevels.get(&id)?;
        Some(record.frame.geometry(record.size, &record.state))
    }

    /// The window menu last asked for: the toplevel, and where on its
    /// window.
    pub fn window_menu(&self) -> Option<(u64, i32, i32)> {
        self.window_menu.get()
    }

    /// Records a window menu asked for on a toplevel that may show one, at
    /// `(x, y)` on its surface: where that is on the window.
    pub(super) fn ask_window_menu(&self, id: u64, x: i32, y: i32) -> bool {
        let Some(record) = self.toplevels.get(&id) else {
            return false;
        };
        if !self.capabilities.window_menu {
            return false;
        }
        let [left, top, _, _] = record.frame.shown(&record.state);
        self.window_menu
            .set(Some((id, x - left as i32, y - top as i32)));
        true
    }

    /// A compositor resizing toplevel `id`'s window to `size`.
    pub(super) fn resize_toplevel(&mut self, id: u64, size: (u32, u32)) {
        let Some(record) = self.toplevels.get_mut(&id) else {
            return;
        };
        record.size = size;
        if !record.fills_output() {
            record.floating = size;
        }
        self.fit_toplevel(id);
    }

    /// Configures toplevel `id` for its states: the output's size when it
    /// fills it, its own otherwise, its frame round it, its input inside.
    fn fit_toplevel(&mut self, id: u64) {
        let output = self.output_size();
        let Some(record) = self.toplevels.get_mut(&id) else {
            return;
        };
        record.size = if record.fills_output() {
            output
        } else {
            record.floating
        };
        let surface = record.frame.surface_size(record.size, &record.state);
        let input = record.frame.input(record.size, &record.state);
        let window = WindowId::Toplevel(id);
        self.configure(window, surface);
        let mut regions = self.input_regions.borrow_mut();
        match input {
            Some(rect) => regions.insert(window.into(), vec![rect]),
            None => regions.remove(&window.into()),
        };
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::backend::headless::virtual_outputs;
    use crate::backend::{Backend, WindowKind};

    fn config(maximized: bool) -> ToplevelConfig {
        ToplevelConfig {
            width: 400,
            height: 300,
            minimum_width: 1,
            minimum_height: 1,
            maximum_width: None,
            maximum_height: None,
            title: "app".to_owned(),
            app_id: "app".to_owned(),
            minimized: false,
            maximized,
            fullscreen: false,
            frame: FrameMargins::default(),
        }
    }

    fn opened(config: ToplevelConfig) -> HeadlessBackend {
        let mut backend = HeadlessBackend::new(virtual_outputs(1, (1280, 800), 1));
        let kind = WindowKind::Toplevel {
            parent: None,
            config,
        };
        backend.open(WindowId::Toplevel(1), kind).unwrap();
        backend
    }

    fn drain(backend: &mut HeadlessBackend) -> Vec<Event> {
        std::iter::from_fn(|| backend.next_event()).collect()
    }

    #[test]
    fn a_window_asked_open_maximized_is_told_so_and_fills_the_output() {
        let mut backend = opened(config(true));
        let events = drain(&mut backend);
        let Event::ToplevelState { state, .. } = events[0] else {
            panic!("{events:?}");
        };
        assert!(state.maximized && state.activated);
        assert_eq!(
            events[1],
            Event::ToplevelConfigure {
                id: 1,
                width: 1280,
                height: 800
            }
        );
    }

    #[test]
    fn maximizing_fills_the_output_and_restoring_gives_the_size_back() {
        let mut backend = opened(config(false));
        drain(&mut backend);
        assert!(backend.update_toplevel(1, &config(true)).unwrap());
        assert!(backend.toplevel_state(1).unwrap().maximized);
        assert_eq!(
            backend.logical_size(WindowId::Toplevel(1)),
            Some((1280, 800))
        );
        backend.update_toplevel(1, &config(false)).unwrap();
        assert_eq!(
            backend.logical_size(WindowId::Toplevel(1)),
            Some((400, 300))
        );
    }

    #[test]
    fn a_compositor_that_cannot_maximize_ignores_the_request() {
        let mut backend = opened(config(false));
        backend.set_wm_capabilities(WmCapabilities {
            maximize: false,
            ..WmCapabilities::default()
        });
        drain(&mut backend);
        backend.update_toplevel(1, &config(true)).unwrap();
        assert!(drain(&mut backend).is_empty());
        assert!(!backend.toplevel_state(1).unwrap().maximized);
    }

    #[test]
    fn the_frame_wraps_a_floating_window_and_leaves_a_tiled_edge() {
        let frame = FrameMargins {
            left: 16,
            top: 16,
            right: 16,
            bottom: 16,
            grip: 4,
        };
        let mut backend = opened(ToplevelConfig {
            frame,
            ..config(false)
        });
        assert_eq!(
            backend.logical_size(WindowId::Toplevel(1)),
            Some((432, 332))
        );
        assert_eq!(
            backend.input_region(WindowId::Toplevel(1)),
            Some(vec![InputRect {
                x: 12,
                y: 12,
                width: 408,
                height: 308
            }])
        );
        backend.set_toplevel_state(
            1,
            ToplevelState {
                tiled_left: true,
                ..ToplevelState::default()
            },
        );
        assert_eq!(
            backend.logical_size(WindowId::Toplevel(1)),
            Some((416, 332))
        );
        assert_eq!(backend.window_geometry(1).map(|rect| rect.x), Some(0));
    }

    #[test]
    fn a_window_menu_is_shown_only_where_the_compositor_offers_one() {
        let mut backend = opened(config(false));
        assert!(backend.show_window_menu(WindowId::Toplevel(1), 10, 20));
        assert_eq!(backend.window_menu(), Some((1, 10, 20)));
        backend.set_wm_capabilities(WmCapabilities {
            window_menu: false,
            ..WmCapabilities::default()
        });
        assert!(!backend.show_window_menu(WindowId::Toplevel(1), 0, 0));
    }
}
