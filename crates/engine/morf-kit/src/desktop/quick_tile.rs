//! `QuickTile`: a quick-settings tile -- a toggle (Wi-Fi, Bluetooth, Do
//! Not Disturb) with, when it has details, an arrow that opens them.
//!
//! Settings: `active`, `toggleable` (false: a press opens the details
//! instead of toggling), `has_detail`, `detail_open`.
//!
//! State: `active`, `toggleable`, `has_detail`, `detail_open`.
//!
//! Events: the base's, `"clicked"` (toggles), `"detail"` (the arrow:
//! opens or closes the details), `"long_pressed"`, `"key"` (space and
//! Return toggle; Right opens the details, Left closes them, turned round
//! right to left). Signals: `toggled` (active), `detail_toggled` (open),
//! `long_pressed` (while enabled).

use morf_value::IpcValue;

use super::{key_of, settle};
use crate::control::ControlState;
use crate::value::boolean;
use crate::{Archetype, Effects};

pub(crate) struct QuickTile {
    base: ControlState,
    active: bool,
    toggleable: bool,
    has_detail: bool,
    detail_open: bool,
}

impl QuickTile {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            active: false,
            toggleable: true,
            has_detail: false,
            detail_open: false,
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("active".into(), self.active.into()),
            ("toggleable".into(), self.toggleable.into()),
            ("has_detail".into(), self.has_detail.into()),
            ("detail_open".into(), self.detail_open.into()),
        ]
    }

    fn press(&mut self, effects: &mut Effects) -> bool {
        if !self.base.enabled {
            return false;
        }
        if !self.toggleable {
            return self.detail(!self.detail_open, effects);
        }
        self.active = !self.active;
        effects.raise("toggled", vec![self.active.into()]);
        true
    }

    fn detail(&mut self, open: bool, effects: &mut Effects) -> bool {
        if !self.has_detail || !self.base.enabled {
            return false;
        }
        if self.detail_open != open {
            self.detail_open = open;
            effects.raise("detail_toggled", vec![open.into()]);
        }
        true
    }
}

impl Archetype for QuickTile {
    fn name(&self) -> &'static str {
        "QuickTile"
    }

    fn base(&self) -> Option<&ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.extend(self.fields());
        fields
    }

    fn accessible_states(&self, _role: &str) -> Vec<(&'static str, IpcValue)> {
        let mut states = vec![
            ("disabled", (!self.base.enabled).into()),
            ("checked", self.active.into()),
        ];
        if self.has_detail {
            states.push(("expanded", self.detail_open.into()));
        }
        states
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let mut effects = Effects::default();
        match event {
            "clicked" => effects.handled = self.press(&mut effects),
            "long_pressed" => {
                if self.base.enabled {
                    effects.raise("long_pressed", Vec::new());
                    effects.handled = true;
                }
            }
            "detail" => {
                let open = boolean(arguments.first()).unwrap_or(!self.detail_open);
                effects.handled = self.detail(open, &mut effects);
            }
            "key" => {
                let (name, _) = key_of(arguments);
                let mirrored = self.base.mirrored;
                effects.handled = match name {
                    "space" | "Return" | "KP_Enter" => self.press(&mut effects),
                    "Right" | "Left" => self.detail((name == "Right") != mirrored, &mut effects),
                    _ => false,
                };
            }
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("QuickTile has no event `{event}`"));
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
        let on = boolean(Some(value)).unwrap_or(false);
        match field {
            "active" => self.active = on,
            "toggleable" => self.toggleable = boolean(Some(value)).unwrap_or(true),
            "has_detail" => self.has_detail = on,
            "detail_open" => self.detail_open = on && self.has_detail,
            _ => return Err(format!("QuickTile has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_press_toggles_and_the_arrow_opens_the_details() {
        let mut q = QuickTile::new();
        let effects = q.handle("clicked", &[]).unwrap();
        assert_eq!(effects.signals, vec![("toggled".into(), vec![true.into()])]);
        assert!(
            !q.handle("detail", &[]).unwrap().handled,
            "no details to open"
        );
        q.configure("has_detail", &true.into()).unwrap();
        let effects = q.handle("key", &["Right".into(), "".into()]).unwrap();
        assert_eq!(
            effects.signals,
            vec![("detail_toggled".into(), vec![true.into()])]
        );
        q.configure("mirrored", &true.into()).unwrap();
        q.handle("key", &["Right".into(), "".into()]).unwrap();
        assert!(!q.detail_open, "right to left, Right closes");
    }

    #[test]
    fn a_long_press_is_told_while_the_tile_is_enabled() {
        let mut q = QuickTile::new();
        let effects = q.handle("long_pressed", &[]).unwrap();
        assert_eq!(effects.signals, vec![("long_pressed".into(), Vec::new())]);
        assert!(!q.active, "a long press does not toggle");
        q.configure("enabled", &false.into()).unwrap();
        assert!(q.handle("long_pressed", &[]).unwrap().signals.is_empty());
    }

    #[test]
    fn a_tile_that_does_not_toggle_opens_its_details() {
        let mut q = QuickTile::new();
        q.configure("has_detail", &true.into()).unwrap();
        q.configure("toggleable", &false.into()).unwrap();
        q.handle("key", &["space".into(), "".into()]).unwrap();
        assert!(q.detail_open && !q.active);
        let states = q.accessible_states("toggle_button");
        assert!(states.contains(&("expanded", true.into())));
    }
}
