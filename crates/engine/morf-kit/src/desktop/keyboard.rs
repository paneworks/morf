//! `Keyboard`: an on-screen keyboard's state (lib.shell.osk lays out and
//! draws its keys): its mode and page, Shift and the sticky modifiers --
//! once for the next key, locked by two taps close together -- and what a
//! struck key types.
//!
//! Settings: `mode` (`"full"`, `"dev"`, `"letters"`, `"numbers"`,
//! `"phone"`, `"pattern"`, `"pin"`), `numbers` (a number row over the letters),
//! `lock_within` (ms two taps must fall within to lock).
//!
//! State: `mode`, `page` (`"letters"`, `"symbols"`, `"symbols2"`),
//! `numbers`, `shift`, `ctrl`, `alt`, `super` (each `"off"`, `"once"`
//! or `"lock"`).
//!
//! Events: the base's, `"action"` (`"shift"`, `"page:<page>"` or
//! `"mod:<ctrl|alt|super>"`, and the time in ms), `"strike"` (`"text"`
//! and the text, or `"key"` and the key's name), `"reset"`. Signals:
//! `struck` (the text, shifted, or the key's name; `"text"` or `"key"`;
//! the modifiers held, a list).

use morf_value::IpcValue;

use super::{choice, settle};
use crate::control::ControlState;
use crate::module::list;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

const MODES: &[&str] = &[
    "full", "dev", "letters", "numbers", "phone", "pattern", "pin",
];
const PAGES: &[&str] = &["letters", "symbols", "symbols2"];
const MODIFIERS: [&str; 3] = ["ctrl", "alt", "super"];

/// A key that sticks: off, for the next key, or locked.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Latch {
    state: &'static str,
    tapped: f64,
}

impl Latch {
    const OFF: Latch = Latch {
        state: "off",
        tapped: f64::NEG_INFINITY,
    };

    fn tap(&mut self, now: f64, within: f64) {
        self.state = match self.state {
            "off" => "once",
            "once" if now - self.tapped < within => "lock",
            _ => "off",
        };
        self.tapped = now;
    }

    fn held(&self) -> bool {
        self.state != "off"
    }

    fn spend(&mut self) {
        if self.state == "once" {
            self.state = "off";
        }
    }
}

pub(crate) struct Keyboard {
    base: ControlState,
    mode: &'static str,
    page: &'static str,
    numbers: bool,
    within: f64,
    shift: Latch,
    modifiers: [Latch; 3],
}

impl Keyboard {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            mode: "full",
            page: "letters",
            numbers: false,
            within: 400.0,
            shift: Latch::OFF,
            modifiers: [Latch::OFF; 3],
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let mut fields = vec![
            ("mode".into(), self.mode.into()),
            ("page".into(), self.page.into()),
            ("numbers".into(), self.numbers.into()),
            ("shift".into(), self.shift.state.into()),
        ];
        for (name, latch) in MODIFIERS.iter().zip(&self.modifiers) {
            fields.push(((*name).into(), latch.state.into()));
        }
        fields
    }

    fn act(&mut self, action: &str, now: f64) -> Result<(), String> {
        if action == "shift" {
            self.shift.tap(now, self.within);
        } else if let Some(page) = action.strip_prefix("page:") {
            self.page = choice(&IpcValue::from(page), PAGES, "letters", "keyboard page")?;
            self.shift = Latch::OFF;
        } else if let Some(name) = action.strip_prefix("mod:") {
            let at = MODIFIERS
                .iter()
                .position(|m| *m == name)
                .ok_or_else(|| format!("no modifier {name:?}"))?;
            self.modifiers[at].tap(now, self.within);
        } else {
            return Err(format!("no keyboard action {action:?}"));
        }
        Ok(())
    }

    fn strike(&mut self, kind: &str, value: &str, effects: &mut Effects) -> Result<(), String> {
        let mut held: Vec<IpcValue> = MODIFIERS
            .iter()
            .zip(&self.modifiers)
            .filter(|(_, latch)| latch.held())
            .map(|(name, _)| (*name).into())
            .collect();
        let struck = match kind {
            "text" if self.shift.held() => value.to_uppercase(),
            "text" => value.to_owned(),
            "key" => {
                if self.shift.held() {
                    held.push("shift".into());
                }
                value.to_owned()
            }
            other => return Err(format!("no kind of strike {other:?}")),
        };
        effects.raise("struck", vec![struck.into(), kind.into(), list(held)]);
        self.shift.spend();
        for latch in &mut self.modifiers {
            latch.spend();
        }
        Ok(())
    }
}

impl Archetype for Keyboard {
    fn name(&self) -> &'static str {
        "Keyboard"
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
        if !self.base.enabled && matches!(event, "action" | "strike") {
            return Ok(effects);
        }
        match event {
            "action" => {
                let action = text(arguments.first()).unwrap_or("");
                self.act(action, number(arguments.get(1)).unwrap_or(0.0))?;
            }
            "strike" => {
                let kind = text(arguments.first()).unwrap_or("text");
                self.strike(kind, text(arguments.get(1)).unwrap_or(""), &mut effects)?;
            }
            "reset" => {
                self.page = "letters";
                self.shift = Latch::OFF;
                self.modifiers = [Latch::OFF; 3];
            }
            "clicked" | "key" => return Ok(effects),
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Keyboard has no event `{event}`"));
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
            "mode" => self.mode = choice(value, MODES, "full", "keyboard mode")?,
            "numbers" => self.numbers = boolean(Some(value)).unwrap_or(false),
            "lock_within" => self.within = number(Some(value)).unwrap_or(400.0).max(0.0),
            _ => return Err(format!("Keyboard has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn act(k: &mut Keyboard, action: &str, at: f64) {
        k.handle("action", &[action.into(), at.into()]).unwrap();
    }

    fn strike(k: &mut Keyboard, kind: &str, value: &str) -> Vec<IpcValue> {
        let effects = k.handle("strike", &[kind.into(), value.into()]).unwrap();
        effects.signals[0].1.clone()
    }

    #[test]
    fn shift_once_then_locked_by_two_quick_taps() {
        let mut k = Keyboard::new();
        act(&mut k, "shift", 0.0);
        assert_eq!(strike(&mut k, "text", "é")[0], IpcValue::from("É"));
        assert_eq!(
            strike(&mut k, "text", "a")[0],
            IpcValue::from("a"),
            "once is spent"
        );
        act(&mut k, "shift", 1000.0);
        act(&mut k, "shift", 1200.0);
        assert_eq!(k.shift.state, "lock");
        strike(&mut k, "text", "a");
        assert_eq!(k.shift.state, "lock");
        act(&mut k, "shift", 5000.0);
        assert_eq!(k.shift.state, "off");
    }

    #[test]
    fn a_key_carries_the_modifiers_held() {
        let mut k = Keyboard::new();
        act(&mut k, "mod:ctrl", 0.0);
        act(&mut k, "shift", 0.0);
        let struck = strike(&mut k, "key", "left");
        let modifiers = IpcValue::Table(std::sync::Arc::new(morf_value::IpcTable::List(vec![
            "ctrl".into(),
            "shift".into(),
        ])));
        assert_eq!(struck, vec!["left".into(), "key".into(), modifiers]);
        assert_eq!((k.shift.state, k.modifiers[0].state), ("off", "off"));
    }

    #[test]
    fn a_page_drops_shift_and_reset_goes_back_to_letters() {
        let mut k = Keyboard::new();
        act(&mut k, "shift", 0.0);
        act(&mut k, "page:symbols", 10.0);
        assert_eq!((k.page, k.shift.state), ("symbols", "off"));
        assert!(k.handle("action", &["page:emoji".into()]).is_err());
        k.handle("reset", &[]).unwrap();
        assert_eq!(k.page, "letters");
    }

    #[test]
    fn a_pin_pad_is_a_mode() {
        let mut k = Keyboard::new();
        k.configure("mode", &"pin".into()).unwrap();
        assert_eq!(k.mode, "pin");
        assert_eq!(strike(&mut k, "text", "7")[0], IpcValue::from("7"));
        assert!(k.configure("mode", &"abacus".into()).is_err());
    }
}
