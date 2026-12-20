//! `TrayItem`: a StatusNotifierItem in a bar. A primary press activates it
//! (or asks for its menu when the item is only a menu), a middle press is
//! its secondary activation, a secondary press asks for its menu, and the
//! wheel scrolls it.
//!
//! Settings: `status` (`"passive"`, `"active"`, `"needs_attention"`),
//! `item_is_menu`, `has_menu`.
//!
//! State: `status`, `attention`, `item_is_menu`, `has_menu`,
//! `menu_open`.
//!
//! Events: the base's (a press says its button), `"clicked"`, `"wheel"`
//! (dx, dy), `"menu"` (bool: its menu opened or closed), `"key"` (Return
//! and space activate, Menu and Shift+F10 ask for the menu). Signals:
//! `activated`, `secondary_activated`, `menu_requested`, `scrolled`
//! (delta, `"vertical"` or `"horizontal"`).

use morf_value::IpcValue;

use super::{choice, key_of, settle};
use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

const STATUSES: &[&str] = &["passive", "active", "needs_attention"];

pub(crate) struct TrayItem {
    base: ControlState,
    status: &'static str,
    item_is_menu: bool,
    has_menu: bool,
    menu_open: bool,
    /// The last press was not the primary button's: its click does nothing.
    secondary: bool,
}

impl TrayItem {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            status: "active",
            item_is_menu: false,
            has_menu: false,
            menu_open: false,
            secondary: false,
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("status".into(), self.status.into()),
            (
                "attention".into(),
                (self.status == "needs_attention").into(),
            ),
            ("item_is_menu".into(), self.item_is_menu.into()),
            ("has_menu".into(), self.has_menu.into()),
            ("menu_open".into(), self.menu_open.into()),
        ]
    }

    fn menu(&self, effects: &mut Effects) -> bool {
        if !self.has_menu {
            return false;
        }
        effects.raise("menu_requested", Vec::new());
        true
    }

    fn primary(&self, effects: &mut Effects) -> bool {
        if self.item_is_menu {
            return self.menu(effects);
        }
        effects.raise("activated", Vec::new());
        true
    }
}

impl Archetype for TrayItem {
    fn name(&self) -> &'static str {
        "TrayItem"
    }

    fn base(&self) -> Option<&ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.extend(self.fields());
        fields
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let mut effects = Effects::default();
        if !self.base.enabled && matches!(event, "pressed" | "clicked" | "wheel" | "key") {
            return Ok(effects);
        }
        match event {
            "pressed" => {
                effects = self.base.handle(event, arguments).unwrap_or_default();
                let button = text(arguments.get(4)).unwrap_or("left");
                self.secondary = button != "left";
                match button {
                    "right" => effects.handled = self.menu(&mut effects),
                    "middle" => {
                        effects.raise("secondary_activated", Vec::new());
                        effects.handled = true;
                    }
                    _ => {}
                }
            }
            "clicked" if self.secondary => {}
            "clicked" => effects.handled = self.primary(&mut effects),
            "wheel" => {
                let dx = number(arguments.first()).unwrap_or(0.0);
                let dy = number(arguments.get(1)).unwrap_or(0.0);
                if dy != 0.0 {
                    effects.raise("scrolled", vec![dy.into(), "vertical".into()]);
                } else if dx != 0.0 {
                    effects.raise("scrolled", vec![dx.into(), "horizontal".into()]);
                }
            }
            "menu" => self.menu_open = boolean(arguments.first()).unwrap_or(false),
            "key" => {
                let (name, modifiers) = key_of(arguments);
                effects.handled = match name {
                    "Return" | "KP_Enter" | "space" => self.primary(&mut effects),
                    "Menu" => self.menu(&mut effects),
                    "F10" if modifiers.contains("shift") => self.menu(&mut effects),
                    _ => false,
                };
            }
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("TrayItem has no event `{event}`"));
            }
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        let mut effects = Effects::default();
        match field {
            "status" => self.status = choice(value, STATUSES, "active", "tray status")?,
            "item_is_menu" => self.item_is_menu = boolean(Some(value)).unwrap_or(false),
            "has_menu" => self.has_menu = boolean(Some(value)).unwrap_or(false),
            _ => return Err(format!("TrayItem has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn press(t: &mut TrayItem, button: &str) -> Effects {
        let args = [
            0.into(),
            0.into(),
            24.into(),
            24.into(),
            button.into(),
            "".into(),
        ];
        t.handle("pressed", &args).unwrap()
    }

    fn signals(effects: &Effects) -> Vec<&str> {
        effects.signals.iter().map(|(n, _)| n.as_str()).collect()
    }

    #[test]
    fn each_button_does_its_own() {
        let mut t = TrayItem::new();
        t.configure("has_menu", &true.into()).unwrap();
        assert_eq!(
            signals(&press(&mut t, "right")),
            ["pressed", "menu_requested"]
        );
        assert_eq!(
            signals(&press(&mut t, "middle")),
            ["pressed", "secondary_activated"]
        );
        assert!(
            t.handle("clicked", &[]).unwrap().signals.is_empty(),
            "its click is the press's"
        );
        press(&mut t, "left");
        assert_eq!(signals(&t.handle("clicked", &[]).unwrap()), ["activated"]);
        t.configure("item_is_menu", &true.into()).unwrap();
        assert_eq!(
            signals(&t.handle("clicked", &[]).unwrap()),
            ["menu_requested"]
        );
    }

    #[test]
    fn the_wheel_scrolls_and_attention_is_its_status() {
        let mut t = TrayItem::new();
        let effects = t.handle("wheel", &[0.into(), (-1.0).into()]).unwrap();
        assert_eq!(
            effects.signals,
            vec![("scrolled".into(), vec![(-1.0).into(), "vertical".into()])]
        );
        let effects = t.configure("status", &"needs_attention".into()).unwrap();
        assert!(effects.changed.contains(&("attention".into(), true.into())));
        assert!(!t.handle("key", &["F10".into(), "".into()]).unwrap().handled);
    }
}
