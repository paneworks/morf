//! `Toasts`: AdwToastOverlay's queue. One toast shows at a time; a normal
//! one waits its turn, a high-priority one shows at once and sends the
//! shown one back to the head of the queue. The shown toast's timeout runs
//! while nothing holds it: a pointer over it, focus in it, or its window
//! inactive. Let go, the timeout starts again from the whole.
//!
//! Events: the base's, `"add"` (key, priority `"normal"` or `"high"`,
//! timeout in seconds: 0 keeps it until dismissed; adding the shown one
//! again starts its timeout again), `"dismiss"` (key), `"dismiss_all"`,
//! `"button"` (key: its button was pressed, which dismisses it),
//! `"hover"`, `"focus"`, `"active"` (bool), `"advance"` (ms gone by).
//!
//! State: `current` (the shown toast's key, `""` for none), `queue` (the
//! keys waiting, in turn), `count`, `paused`, `remaining` (ms until the
//! shown one goes; -1 while it is held or has no timeout), `serial` (counts
//! the timeout's starts).
//!
//! Signals: `shown` (key), `hidden` (key: sent back to the queue),
//! `dismissed` (key, `"timeout"`, `"button"` or `"dismissed"`),
//! `button_clicked` (key).

use std::collections::VecDeque;
use std::sync::Arc;

use morf_value::{IpcTable, IpcValue};

use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

#[derive(Clone, Debug, PartialEq)]
struct Toast {
    key: String,
    high: bool,
    timeout: f64,
}

pub(crate) struct Toasts {
    base: ControlState,
    current: Option<Toast>,
    queue: VecDeque<Toast>,
    hovered: bool,
    focused: bool,
    inactive: bool,
    elapsed: f64,
    serial: i64,
}

impl Toasts {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            current: None,
            queue: VecDeque::new(),
            hovered: false,
            focused: false,
            inactive: false,
            elapsed: 0.0,
            serial: 0,
        }
    }

    fn paused(&self) -> bool {
        self.hovered || self.focused || self.inactive
    }

    fn remaining(&self) -> f64 {
        match &self.current {
            Some(t) if t.timeout > 0.0 && !self.paused() => (t.timeout - self.elapsed).max(0.0),
            _ => -1.0,
        }
    }

    fn restart(&mut self) {
        self.elapsed = 0.0;
        self.serial += 1;
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let queue: Vec<IpcValue> = self.queue.iter().map(|t| t.key.as_str().into()).collect();
        vec![
            (
                "current".into(),
                self.current.as_ref().map_or("", |t| t.key.as_str()).into(),
            ),
            (
                "queue".into(),
                IpcValue::Table(Arc::new(IpcTable::List(queue))),
            ),
            (
                "count".into(),
                ((self.queue.len() + usize::from(self.current.is_some())) as i64).into(),
            ),
            ("paused".into(), self.paused().into()),
            ("remaining".into(), self.remaining().into()),
            ("serial".into(), self.serial.into()),
        ]
    }

    fn show(&mut self, toast: Toast, effects: &mut Effects) {
        effects.raise("shown", vec![toast.key.as_str().into()]);
        self.current = Some(toast);
        self.restart();
    }

    fn next(&mut self, effects: &mut Effects) {
        self.current = None;
        if let Some(toast) = self.queue.pop_front() {
            self.show(toast, effects);
        }
    }

    fn add(&mut self, toast: Toast, effects: &mut Effects) {
        if self.current.as_ref().is_some_and(|t| t.key == toast.key) {
            self.restart();
            return;
        }
        if self.queue.iter().any(|t| t.key == toast.key) {
            return;
        }
        match self.current.take() {
            None => self.show(toast, effects),
            Some(shown) if toast.high => {
                effects.raise("hidden", vec![shown.key.as_str().into()]);
                self.queue.push_front(shown);
                self.show(toast, effects);
            }
            shown => {
                self.current = shown;
                self.queue.push_back(toast);
            }
        }
    }

    fn dismiss(&mut self, key: &str, reason: &str, effects: &mut Effects) -> bool {
        if self.current.as_ref().is_some_and(|t| t.key == key) {
            effects.raise("dismissed", vec![key.into(), reason.into()]);
            self.next(effects);
            return true;
        }
        let Some(at) = self.queue.iter().position(|t| t.key == key) else {
            return false;
        };
        self.queue.remove(at);
        effects.raise("dismissed", vec![key.into(), reason.into()]);
        true
    }

    fn hold(&mut self, change: impl FnOnce(&mut Self)) {
        let was = self.paused();
        change(self);
        if was && !self.paused() {
            self.restart();
        }
    }
}

impl Archetype for Toasts {
    fn name(&self) -> &'static str {
        "Toasts"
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
        let mut effects = Effects::default();
        let key = text(arguments.first()).unwrap_or("").to_owned();
        let on = boolean(arguments.first()).unwrap_or(false);
        match event {
            "add" => {
                if key.is_empty() {
                    return Err("a toast needs a key".into());
                }
                let high = match text(arguments.get(1)) {
                    Some("high") => true,
                    Some("normal") | None => false,
                    Some(other) => return Err(format!("no toast priority {other:?}")),
                };
                let timeout = number(arguments.get(2)).unwrap_or(5.0).max(0.0) * 1000.0;
                self.add(Toast { key, high, timeout }, &mut effects);
            }
            "dismiss" => effects.handled = self.dismiss(&key, "dismissed", &mut effects),
            "button" => {
                if self.current.as_ref().is_some_and(|t| t.key == key) {
                    effects.raise("button_clicked", vec![key.as_str().into()]);
                    effects.handled = self.dismiss(&key, "button", &mut effects);
                }
            }
            "dismiss_all" => {
                let mut keys: Vec<String> = self.current.iter().map(|t| t.key.clone()).collect();
                keys.extend(self.queue.iter().map(|t| t.key.clone()));
                self.current = None;
                self.queue.clear();
                for key in keys {
                    effects.raise("dismissed", vec![key.into(), "dismissed".into()]);
                }
            }
            "hover" => self.hold(|s| s.hovered = on),
            "focus" => self.hold(|s| s.focused = on),
            "active" => self.hold(|s| s.inactive = !on),
            "advance" => {
                let ms = number(arguments.first()).unwrap_or(0.0).max(0.0);
                if let Some(t) = self.current.clone()
                    && t.timeout > 0.0
                    && !self.paused()
                {
                    self.elapsed += ms;
                    if self.elapsed >= t.timeout {
                        self.dismiss(&t.key, "timeout", &mut effects);
                    }
                }
            }
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Toasts has no event `{event}`"));
            }
        }
        for (field, value) in self.fields() {
            effects.set(&field, value);
        }
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        self.base
            .configure(field, value)
            .unwrap_or_else(|| Err(format!("Toasts has no setting `{field}`")))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn add(t: &mut Toasts, key: &str, priority: &str, seconds: f64) -> Effects {
        t.handle("add", &[key.into(), priority.into(), seconds.into()])
            .unwrap()
    }

    fn keys(t: &Toasts) -> (String, Vec<String>) {
        (
            t.current.as_ref().map_or(String::new(), |c| c.key.clone()),
            t.queue.iter().map(|c| c.key.clone()).collect(),
        )
    }

    fn raised(effects: &Effects, signal: &str) -> Vec<String> {
        effects
            .signals
            .iter()
            .filter(|(n, _)| n == signal)
            .map(|(_, a)| text(a.first()).unwrap_or("").to_owned())
            .collect()
    }

    #[test]
    fn normal_toasts_wait_their_turn() {
        let mut t = Toasts::new();
        assert_eq!(raised(&add(&mut t, "a", "normal", 5.0), "shown"), ["a"]);
        assert!(raised(&add(&mut t, "b", "normal", 5.0), "shown").is_empty());
        add(&mut t, "c", "normal", 5.0);
        assert_eq!(keys(&t), ("a".into(), vec!["b".into(), "c".into()]));
        let effects = t.handle("dismiss", &["a".into()]).unwrap();
        assert_eq!(raised(&effects, "dismissed"), ["a"]);
        assert_eq!(raised(&effects, "shown"), ["b"]);
        assert_eq!(keys(&t), ("b".into(), vec!["c".into()]));
    }

    #[test]
    fn a_high_priority_toast_sends_the_shown_one_back_to_the_head() {
        let mut t = Toasts::new();
        add(&mut t, "a", "normal", 5.0);
        add(&mut t, "b", "normal", 5.0);
        let effects = add(&mut t, "urgent", "high", 5.0);
        assert_eq!(raised(&effects, "hidden"), ["a"]);
        assert_eq!(raised(&effects, "shown"), ["urgent"]);
        assert_eq!(keys(&t), ("urgent".into(), vec!["a".into(), "b".into()]));
        add(&mut t, "later", "normal", 5.0);
        t.handle("dismiss", &["urgent".into()]).unwrap();
        assert_eq!(keys(&t), ("a".into(), vec!["b".into(), "later".into()]));
        assert!(
            add(&mut t, "b", "high", 5.0).signals.is_empty(),
            "a queued toast added again stays put"
        );
    }

    #[test]
    fn the_timeout_runs_only_while_nothing_holds_it() {
        let mut t = Toasts::new();
        add(&mut t, "a", "normal", 2.0);
        add(&mut t, "forever", "normal", 0.0);
        t.handle("advance", &[1500.0.into()]).unwrap();
        t.handle("hover", &[true.into()]).unwrap();
        assert_eq!(t.remaining(), -1.0);
        t.handle("advance", &[5000.0.into()]).unwrap();
        assert_eq!(keys(&t).0, "a", "held, it stays");
        t.handle("hover", &[false.into()]).unwrap();
        assert_eq!(t.remaining(), 2000.0, "let go, the whole timeout again");
        let effects = t.handle("advance", &[2000.0.into()]).unwrap();
        assert!(
            effects
                .signals
                .iter()
                .any(|(n, a)| n == "dismissed" && a[1] == IpcValue::from("timeout"))
        );
        assert_eq!(keys(&t).0, "forever");
        assert_eq!(t.remaining(), -1.0);
        t.handle("advance", &[60000.0.into()]).unwrap();
        assert_eq!(keys(&t).0, "forever", "no timeout, until dismissed");
    }

    #[test]
    fn the_button_and_dismiss_all() {
        let mut t = Toasts::new();
        add(&mut t, "a", "normal", 5.0);
        add(&mut t, "b", "normal", 5.0);
        add(&mut t, "c", "normal", 5.0);
        let effects = t.handle("button", &["a".into()]).unwrap();
        assert_eq!(raised(&effects, "button_clicked"), ["a"]);
        assert_eq!(keys(&t).0, "b");
        let effects = t.handle("dismiss_all", &[]).unwrap();
        assert_eq!(raised(&effects, "dismissed"), ["b", "c"]);
        assert_eq!(keys(&t), (String::new(), vec![]));
        assert!(t.handle("add", &["x".into(), "urgent".into()]).is_err());
    }
}
