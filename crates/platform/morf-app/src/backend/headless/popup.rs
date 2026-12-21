//! Where a headless compositor puts a popup: against its parent's anchor
//! rectangle, flipped and slid as its positioner allows to stay on the
//! output; and the keyboard it gives a popup that grabs it, back to the
//! parent when the popup goes.

use super::HeadlessBackend;
use crate::{Event, InputRect, PopupConfig, WindowId};

/// One popup as the headless compositor keeps it.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct HeadlessPopup {
    parent: WindowId,
    /// Its top left, from its parent's.
    at: (i32, i32),
    grabbed: bool,
}

impl HeadlessBackend {
    /// Where window `id`'s top left sits on the output.
    fn origin(&self, id: WindowId) -> (i32, i32) {
        match id {
            WindowId::Popup(popup) => self.popups.get(&popup).map_or((0, 0), |popup| {
                let parent = self.origin(popup.parent);
                (parent.0 + popup.at.0, parent.1 + popup.at.1)
            }),
            other => self.origins.get(&other.into()).copied().unwrap_or_default(),
        }
    }

    /// Places popup `id` on `parent` as `config` asks and configures it;
    /// one that grabs takes the keyboard, and one opened again without its
    /// grab gives the keyboard it held back to its parent.
    pub(super) fn place_popup(&mut self, id: u64, parent: WindowId, config: &PopupConfig) {
        let origin = self.origin(parent);
        let output = self.output_size();
        let config = PopupConfig {
            width: config.width.max(1),
            height: config.height.max(1),
            ..*config
        };
        let bounds = InputRect {
            x: -origin.0,
            y: -origin.1,
            width: output.0 as i32,
            height: output.1 as i32,
        };
        let at = config.place(bounds);
        let grabbed = self
            .popups
            .insert(
                id,
                HeadlessPopup {
                    parent,
                    at,
                    grabbed: config.grab_focus,
                },
            )
            .is_some_and(|popup| popup.grabbed);
        self.configure(WindowId::Popup(id), (config.width, config.height));
        if config.grab_focus && !grabbed {
            self.give_keyboard(WindowId::Popup(id), parent);
        } else if grabbed && !config.grab_focus && self.seat.keyboard == Some(WindowId::Popup(id)) {
            self.give_keyboard(parent, WindowId::Popup(id));
        }
    }

    /// The popup holding the keyboard by its grab, if one is: a press
    /// elsewhere leaves the keyboard with it until it goes.
    pub(super) fn grabbing_keyboard(&self) -> Option<WindowId> {
        self.seat.keyboard.filter(|held| match held {
            WindowId::Popup(id) => self.popups.get(id).is_some_and(|popup| popup.grabbed),
            _ => false,
        })
    }

    /// The window popup `id` hangs from.
    pub fn popup_parent(&self, id: u64) -> Option<WindowId> {
        self.popups.get(&id).map(|popup| popup.parent)
    }

    /// Where popup `id` was put, from its parent's top left.
    pub fn popup_position(&self, id: u64) -> Option<(i32, i32)> {
        self.popups.get(&id).map(|popup| popup.at)
    }

    /// Forgets popup `id`: the keyboard it held goes back to its parent.
    pub(super) fn forget_popup(&mut self, id: u64) {
        let Some(popup) = self.popups.remove(&id) else {
            return;
        };
        if popup.grabbed && self.seat.keyboard == Some(WindowId::Popup(id)) {
            self.give_keyboard(popup.parent, WindowId::Popup(id));
        }
    }

    /// Moves the keyboard to `to` from where it is, `held` when no
    /// window has been given it yet.
    fn give_keyboard(&mut self, to: WindowId, held: WindowId) {
        if let Some(from) = Some(self.seat.keyboard.unwrap_or(held)).filter(|from| *from != to) {
            self.events.push_back(Event::SurfaceKeyboard {
                surface: from,
                focused: false,
            });
        }
        self.seat.keyboard = Some(to);
        self.events.push_back(Event::SurfaceKeyboard {
            surface: to,
            focused: true,
        });
    }
}

#[cfg(test)]
mod tests {
    use crate::backend::headless::{HeadlessBackend, VirtualSeat, virtual_outputs};
    use crate::backend::{Backend, WindowKind};
    use crate::{
        Event, InputRect, PopupAnchor, PopupConfig, PopupGravity, ToplevelConfig, WindowId,
    };

    fn with_window() -> HeadlessBackend {
        let mut backend = HeadlessBackend::new(virtual_outputs(1, (800, 600), 1));
        let config = ToplevelConfig {
            width: 800,
            height: 600,
            minimum_width: 1,
            minimum_height: 1,
            maximum_width: None,
            maximum_height: None,
            title: String::new(),
            app_id: String::new(),
            minimized: false,
            maximized: false,
            fullscreen: false,
            frame: Default::default(),
        };
        let kind = WindowKind::Toplevel {
            parent: None,
            config,
        };
        backend.open(WindowId::Toplevel(1), kind).unwrap();
        std::iter::from_fn(|| backend.next_event()).for_each(drop);
        backend
    }

    fn menu(y: i32, grab_focus: bool) -> WindowKind {
        WindowKind::Popup {
            parent: WindowId::Toplevel(1),
            config: PopupConfig {
                anchor: InputRect {
                    x: 100,
                    y,
                    width: 80,
                    height: 30,
                },
                width: 200,
                height: 150,
                anchor_edge: PopupAnchor::Bottom,
                gravity: PopupGravity::Bottom,
                offset_y: 4,
                grab_focus,
                ..PopupConfig::default()
            },
        }
    }

    #[test]
    fn a_popup_near_the_foot_of_the_screen_is_configured_above_its_anchor() {
        let mut backend = with_window();
        backend.open(WindowId::Popup(2), menu(500, false)).unwrap();
        assert_eq!(
            backend.next_event(),
            Some(Event::PopupConfigure {
                id: 2,
                x: 40,
                y: 346,
                width: 200,
                height: 150
            })
        );
        assert_eq!(backend.popup_position(2), Some((40, 346)));
    }

    #[test]
    fn a_grabbing_popup_holds_the_keyboard_until_it_goes() {
        let mut backend = with_window();
        backend.open(WindowId::Popup(2), menu(100, true)).unwrap();
        let events: Vec<_> = std::iter::from_fn(|| backend.next_event()).collect();
        assert!(events.contains(&Event::SurfaceKeyboard {
            surface: WindowId::Toplevel(1),
            focused: false,
        }));
        assert_eq!(backend.seat().keyboard, Some(WindowId::Popup(2)));
        backend.close(WindowId::Popup(2));
        assert_eq!(backend.seat().keyboard, Some(WindowId::Toplevel(1)));
    }

    #[test]
    fn a_popup_opened_again_without_its_grab_gives_the_keyboard_back() {
        let mut backend = with_window();
        backend.open(WindowId::Popup(2), menu(100, true)).unwrap();
        std::iter::from_fn(|| backend.next_event()).for_each(drop);
        backend.open(WindowId::Popup(2), menu(100, false)).unwrap();
        let events: Vec<_> = std::iter::from_fn(|| backend.next_event()).collect();
        assert!(events.contains(&Event::SurfaceKeyboard {
            surface: WindowId::Toplevel(1),
            focused: true,
        }));
        assert_eq!(backend.seat().keyboard, Some(WindowId::Toplevel(1)));
    }

    #[test]
    fn a_press_on_its_parent_leaves_the_keyboard_with_a_grabbing_popup() {
        let mut backend = with_window();
        backend.open(WindowId::Popup(2), menu(100, true)).unwrap();
        std::iter::from_fn(|| backend.next_event()).for_each(drop);
        for event in
            VirtualSeat::click(WindowId::Toplevel(1), (10.0, 10.0), 272, Default::default())
        {
            backend.inject(event);
        }
        assert_eq!(backend.seat().keyboard, Some(WindowId::Popup(2)));
        std::iter::from_fn(|| backend.next_event()).for_each(drop);
        backend.close(WindowId::Popup(2));
        let events: Vec<_> = std::iter::from_fn(|| backend.next_event()).collect();
        assert!(events.contains(&Event::SurfaceKeyboard {
            surface: WindowId::Toplevel(1),
            focused: true,
        }));
    }
}
