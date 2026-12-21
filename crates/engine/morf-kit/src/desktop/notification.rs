//! `Notification`: one desktop notification -- its urgency, its timeout
//! (held while the pointer or focus is on it; a critical one stays), its
//! actions, expanding to its whole body, and its dismissal by its close
//! button, a swipe, a key or the timeout.
//!
//! Settings: `urgency` (`"low"`, `"normal"`, `"critical"`), `timeout`
//! (ms; 0 stays), `actions` (their keys), `resident` (an action leaves it
//! shown), `expanded`.
//!
//! State: `urgency`, `timeout`, `actions`, `resident`, `expanded`,
//! `dismissed`, `paused`, `remaining` (ms until it goes, -1 while held or
//! with no timeout), `serial` (counts the timeout's starts).
//!
//! Events: the base's, `"clicked"` (the press on the card), `"action"`
//! (key), `"dismiss"` (reason, default `"dismissed"`), `"expand"` (bool,
//! or nothing to toggle), `"show"` (starts its timeout again: it was
//! replaced), `"advance"` (ms), `"key"` (Delete, BackSpace and Escape
//! dismiss, Return activates, space expands or collapses),
//! `"long_pressed"`. Signals: `activated`, `action_invoked` (key),
//! `dismissed` (reason: `"timeout"`, `"dismissed"`, `"action"` or the one
//! given), `toggled` (expanded), `long_pressed`.

use morf_value::{IpcTable, IpcValue};

use super::{Countdown, choice, key_of, settle};
use crate::control::ControlState;
use crate::module::list;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

const URGENCIES: &[&str] = &["low", "normal", "critical"];

pub(crate) struct Notification {
    base: ControlState,
    urgency: &'static str,
    actions: Vec<String>,
    resident: bool,
    expanded: bool,
    dismissed: bool,
    clock: Countdown,
}

impl Notification {
    pub(crate) fn new() -> Self {
        let mut clock = Countdown::new(6000.0);
        clock.start();
        Self {
            base: ControlState::default(),
            urgency: "normal",
            actions: Vec::new(),
            resident: false,
            expanded: false,
            dismissed: false,
            clock,
        }
    }

    fn held(&self) -> bool {
        self.base.hovered || self.base.focused || self.urgency == "critical"
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let actions = self
            .actions
            .iter()
            .map(|a| IpcValue::from(a.as_str()))
            .collect();
        vec![
            ("urgency".into(), self.urgency.into()),
            ("timeout".into(), self.clock.timeout.into()),
            ("actions".into(), list(actions)),
            ("resident".into(), self.resident.into()),
            ("expanded".into(), self.expanded.into()),
            ("dismissed".into(), self.dismissed.into()),
            ("paused".into(), self.held().into()),
            ("remaining".into(), self.clock.remaining(self.held()).into()),
            ("serial".into(), self.clock.serial.into()),
        ]
    }

    fn dismiss(&mut self, reason: &str, effects: &mut Effects) -> bool {
        if self.dismissed {
            return false;
        }
        self.dismissed = true;
        self.clock.stop();
        effects.raise("dismissed", vec![reason.into()]);
        true
    }

    fn expand(&mut self, on: bool, effects: &mut Effects) {
        if self.expanded != on {
            self.expanded = on;
            effects.raise("toggled", vec![on.into()]);
        }
    }

    fn act(&mut self, key: &str, effects: &mut Effects) -> bool {
        if self.dismissed || !self.actions.iter().any(|a| a == key) {
            return false;
        }
        effects.raise("action_invoked", vec![key.into()]);
        if !self.resident {
            self.dismiss("action", effects);
        }
        true
    }

    /// Takes a change to what holds the timeout: let go, it starts again.
    fn hold(&mut self, change: impl FnOnce(&mut Self) -> Effects) -> Effects {
        let was = self.held();
        let effects = change(self);
        if was && !self.held() && !self.dismissed {
            self.clock.start();
        }
        effects
    }

    fn key(&mut self, arguments: &[IpcValue], effects: &mut Effects) -> bool {
        match key_of(arguments).0 {
            "Delete" | "BackSpace" | "Escape" => self.dismiss("dismissed", effects),
            "Return" | "KP_Enter" => {
                effects.raise("activated", Vec::new());
                true
            }
            "space" => {
                let on = !self.expanded;
                self.expand(on, effects);
                true
            }
            _ => false,
        }
    }
}

impl Archetype for Notification {
    fn name(&self) -> &'static str {
        "Notification"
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
        match event {
            "entered" | "exited" | "focus" => {
                effects = self.hold(|s| s.base.handle(event, arguments).unwrap_or_default());
            }
            "clicked" if !self.dismissed && self.base.enabled => {
                effects.raise("activated", Vec::new());
            }
            "action" => {
                effects.handled = self.act(text(arguments.first()).unwrap_or(""), &mut effects)
            }
            "dismiss" => {
                let reason = text(arguments.first()).unwrap_or("dismissed");
                effects.handled = self.dismiss(reason, &mut effects);
            }
            "expand" => {
                let on = boolean(arguments.first()).unwrap_or(!self.expanded);
                self.expand(on, &mut effects);
            }
            "show" => {
                self.dismissed = false;
                self.clock.start();
            }
            "advance" => {
                let ms = number(arguments.first()).unwrap_or(0.0);
                if self.clock.advance(ms, self.held()) {
                    self.dismiss("timeout", &mut effects);
                }
            }
            "key" => effects.handled = self.key(arguments, &mut effects),
            "long_pressed" => {
                if !self.dismissed && self.base.enabled {
                    effects.raise("long_pressed", Vec::new());
                    effects.handled = true;
                }
            }
            "clicked" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Notification has no event `{event}`"));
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
            "urgency" => {
                let urgency = choice(value, URGENCIES, "normal", "urgency")?;
                effects = self.hold(|s| {
                    s.urgency = urgency;
                    Effects::default()
                });
            }
            "timeout" => {
                self.clock.timeout = number(Some(value)).unwrap_or(6000.0).max(0.0);
                self.clock.start();
            }
            "actions" => {
                self.actions = match value {
                    IpcValue::Table(t) => match t.as_ref() {
                        IpcTable::List(items) => items
                            .iter()
                            .filter_map(|v| text(Some(v)).map(str::to_owned))
                            .collect(),
                        IpcTable::Map(_) => Vec::new(),
                    },
                    _ => Vec::new(),
                };
            }
            "resident" => self.resident = boolean(Some(value)).unwrap_or(false),
            "expanded" => self.expanded = boolean(Some(value)).unwrap_or(false),
            _ => return Err(format!("Notification has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use super::*;

    fn reasons(effects: &Effects) -> Vec<IpcValue> {
        effects
            .signals
            .iter()
            .filter(|(n, _)| n == "dismissed")
            .map(|(_, a)| a[0].clone())
            .collect()
    }

    #[test]
    fn it_goes_when_its_time_is_up_unless_held() {
        let mut n = Notification::new();
        n.configure("timeout", &1000.into()).unwrap();
        n.handle("advance", &[600.0.into()]).unwrap();
        n.handle("entered", &[]).unwrap();
        assert!(
            n.handle("advance", &[5000.0.into()])
                .unwrap()
                .signals
                .is_empty()
        );
        n.handle("exited", &[]).unwrap();
        assert_eq!(
            n.clock.remaining(false),
            1000.0,
            "let go, the whole timeout"
        );
        let effects = n.handle("advance", &[1000.0.into()]).unwrap();
        assert_eq!(reasons(&effects), vec![IpcValue::from("timeout")]);
        assert!(n.handle("dismiss", &[]).unwrap().signals.is_empty(), "once");
    }

    #[test]
    fn a_critical_one_stays() {
        let mut n = Notification::new();
        n.configure("urgency", &"critical".into()).unwrap();
        assert!(
            n.handle("advance", &[60000.0.into()])
                .unwrap()
                .signals
                .is_empty()
        );
        assert!(n.configure("urgency", &"urgent".into()).is_err());
    }

    #[test]
    fn an_action_dismisses_it_unless_resident() {
        let mut n = Notification::new();
        let actions = IpcValue::Table(Arc::new(IpcTable::List(vec!["reply".into()])));
        n.configure("actions", &actions).unwrap();
        n.configure("resident", &true.into()).unwrap();
        let effects = n.handle("action", &["reply".into()]).unwrap();
        assert_eq!(effects.signals.len(), 1);
        n.configure("resident", &false.into()).unwrap();
        let effects = n.handle("action", &["reply".into()]).unwrap();
        assert_eq!(reasons(&effects), vec![IpcValue::from("action")]);
        assert!(!n.handle("action", &["nope".into()]).unwrap().handled);
    }

    #[test]
    fn the_keys_dismiss_activate_and_expand() {
        let mut n = Notification::new();
        let key = |n: &mut Notification, k: &str| n.handle("key", &[k.into(), "".into()]).unwrap();
        assert_eq!(
            key(&mut n, "space").signals,
            vec![("toggled".into(), vec![true.into()])]
        );
        assert_eq!(key(&mut n, "Return").signals[0].0, "activated");
        assert_eq!(
            reasons(&key(&mut n, "Delete")),
            vec![IpcValue::from("dismissed")]
        );
    }

    #[test]
    fn a_long_press_is_told_until_it_is_dismissed() {
        let mut n = Notification::new();
        let effects = n.handle("long_pressed", &[]).unwrap();
        assert_eq!(effects.signals, vec![("long_pressed".into(), Vec::new())]);
        n.handle("dismiss", &[]).unwrap();
        assert!(n.handle("long_pressed", &[]).unwrap().signals.is_empty());
    }
}
