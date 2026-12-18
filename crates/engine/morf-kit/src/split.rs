//! `SplitButton`: AdwSplitButton's two halves -- the action and the arrow
//! that opens its menu -- as one control's focus and keys. Each half is a
//! press of its own (Return and Space press it); this is what goes between
//! them.
//!
//! Settings: `direction` (`"down"`, `"up"`, `"left"`, `"right"`: where the
//! menu opens and the arrow points).
//!
//! State: `focus` (`"main"` or `"arrow"`), `open`, `direction`,
//! `arrow_icon`, `placement` (the menu's, as the overlay's).
//!
//! Events: the base's, `"focus"` (part), `"click"` (part), `"key"` (part,
//! name, modifiers: Left and Right move between the halves, mirrored when
//! the base is; Alt+Down, or the arrow's own direction on the arrow, opens
//! the menu; Escape shuts it), `"opened"`, `"closed"`. Signals: `clicked`,
//! `toggle_menu` (open), `focus_part` (part).

use morf_value::IpcValue;

use crate::control::ControlState;
use crate::value::text;
use crate::{Archetype, Effects};

pub(crate) struct SplitButton {
    base: ControlState,
    focus: &'static str,
    open: bool,
    direction: &'static str,
}

impl SplitButton {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            focus: "main",
            open: false,
            direction: "down",
        }
    }

    fn arrow_icon(&self) -> &'static str {
        let flip = self.base.mirrored;
        match self.direction {
            "up" => "expand_less",
            "left" if flip => "chevron_right",
            "left" => "chevron_left",
            "right" if flip => "chevron_left",
            "right" => "chevron_right",
            _ => "expand_more",
        }
    }

    fn placement(&self) -> &'static str {
        match self.direction {
            "up" => "top-end",
            "left" => "left",
            "right" => "right",
            _ => "bottom-end",
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("focus".into(), self.focus.into()),
            ("open".into(), self.open.into()),
            ("direction".into(), self.direction.into()),
            ("arrow_icon".into(), self.arrow_icon().into()),
            ("placement".into(), self.placement().into()),
        ]
    }

    fn focus_on(&mut self, part: &'static str, effects: &mut Effects) {
        self.focus = part;
        effects.set("focus", part);
        effects.raise("focus_part", vec![part.into()]);
        effects.handled = true;
    }

    fn toggle(&mut self, open: bool, effects: &mut Effects) {
        effects.raise("toggle_menu", vec![open.into()]);
        effects.handled = true;
    }

    fn key(&mut self, part: &str, name: &str, modifiers: &str) -> Effects {
        let mut effects = Effects::default();
        if !self.base.enabled {
            return effects;
        }
        let (towards_arrow, towards_main) = if self.base.mirrored {
            ("Left", "Right")
        } else {
            ("Right", "Left")
        };
        let alt = modifiers.contains("alt");
        let opens = match self.direction {
            "up" => "Up",
            "left" => "Left",
            "right" => "Right",
            _ => "Down",
        };
        match name {
            "Escape" if self.open => self.toggle(false, &mut effects),
            "Down" | "Up" if alt => self.toggle(!self.open, &mut effects),
            n if part == "arrow" && n == opens && !self.open => self.toggle(true, &mut effects),
            n if n == towards_arrow && part == "main" => self.focus_on("arrow", &mut effects),
            n if n == towards_main && part == "arrow" => self.focus_on("main", &mut effects),
            _ => {}
        }
        effects
    }
}

impl Archetype for SplitButton {
    fn name(&self) -> &'static str {
        "SplitButton"
    }

    fn base(&self) -> Option<&crate::ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.extend(self.fields());
        fields
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let part = text(arguments.first()).unwrap_or("main");
        let mut effects = Effects::default();
        match event {
            "focus" => self.focus = if part == "arrow" { "arrow" } else { "main" },
            "click" if self.base.enabled => {
                if part == "arrow" {
                    self.toggle(!self.open, &mut effects);
                } else {
                    effects.raise("clicked", Vec::new());
                }
            }
            "click" => {}
            "key" => {
                let name = text(arguments.get(1)).unwrap_or("");
                let modifiers = text(arguments.get(2)).unwrap_or("");
                effects = self.key(part, name, modifiers);
            }
            "opened" => self.open = true,
            "closed" => self.open = false,
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("SplitButton has no event `{event}`"));
            }
        }
        for (field, value) in self.fields() {
            effects.set(&field, value);
        }
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            let mut effects = result?;
            for (field, value) in self.fields() {
                effects.set(&field, value);
            }
            return Ok(effects);
        }
        match field {
            "direction" => {
                self.direction = match text(Some(value)) {
                    Some("down") => "down",
                    Some("up") => "up",
                    Some("left") => "left",
                    Some("right") => "right",
                    _ => return Err("direction is down, up, left or right".into()),
                }
            }
            _ => return Err(format!("SplitButton has no setting `{field}`")),
        }
        let mut effects = Effects::default();
        for (field, value) in self.fields() {
            effects.set(&field, value);
        }
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(s: &mut SplitButton, part: &str, name: &str, modifiers: &str) -> Effects {
        s.handle("key", &[part.into(), name.into(), modifiers.into()])
            .unwrap()
    }

    fn raised<'a>(effects: &'a Effects, name: &str) -> Option<&'a Vec<IpcValue>> {
        effects
            .signals
            .iter()
            .find(|(n, _)| n == name)
            .map(|(_, a)| a)
    }

    #[test]
    fn the_arrows_move_between_the_halves_mirrored_too() {
        let mut s = SplitButton::new();
        let e = key(&mut s, "main", "Right", "");
        assert_eq!(raised(&e, "focus_part"), Some(&vec!["arrow".into()]));
        assert!(e.handled && s.focus == "arrow");
        assert!(
            !key(&mut s, "arrow", "Right", "").handled,
            "nothing past the arrow"
        );
        key(&mut s, "arrow", "Left", "");
        assert_eq!(s.focus, "main");
        s.configure("mirrored", &true.into()).unwrap();
        assert!(!key(&mut s, "main", "Right", "").handled);
        assert!(
            key(&mut s, "main", "Left", "").handled,
            "right to left: the arrow is on the left"
        );
    }

    #[test]
    fn the_menu_opens_by_alt_down_and_the_arrow_and_shuts_by_escape() {
        let mut s = SplitButton::new();
        assert_eq!(
            raised(&key(&mut s, "main", "Down", "alt"), "toggle_menu"),
            Some(&vec![true.into()])
        );
        assert!(
            !key(&mut s, "main", "Down", "").handled,
            "plain Down on the action does nothing"
        );
        assert!(
            key(&mut s, "arrow", "Down", "").handled,
            "Down on the arrow opens"
        );
        s.handle("opened", &[]).unwrap();
        assert_eq!(
            raised(&key(&mut s, "main", "Escape", ""), "toggle_menu"),
            Some(&vec![false.into()])
        );
        s.handle("closed", &[]).unwrap();
        assert!(!key(&mut s, "main", "Escape", "").handled);
    }

    #[test]
    fn a_click_is_the_action_or_the_menu_and_direction_sets_the_arrow() {
        let mut s = SplitButton::new();
        assert!(raised(&s.handle("click", &["main".into()]).unwrap(), "clicked").is_some());
        assert_eq!(
            raised(
                &s.handle("click", &["arrow".into()]).unwrap(),
                "toggle_menu"
            ),
            Some(&vec![true.into()])
        );
        s.configure("direction", &"up".into()).unwrap();
        assert_eq!((s.arrow_icon(), s.placement()), ("expand_less", "top-end"));
        assert!(key(&mut s, "arrow", "Up", "").handled);
        s.configure("enabled", &false.into()).unwrap();
        assert!(
            s.handle("click", &["main".into()])
                .unwrap()
                .signals
                .is_empty()
        );
        assert!(s.configure("direction", &"inward".into()).is_err());
    }
}
