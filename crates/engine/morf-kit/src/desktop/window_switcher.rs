//! `WindowSwitcher`: Alt+Tab -- opened on the window used before the
//! current one, stepped through while the modifier is held, and committed
//! when it is let go (or on Return), canceled by Escape.
//!
//! Settings: `count` (the windows, most recently used first), `current`
//! (from 1), `wrap`, `columns` (a grid's width for Up and Down; 0 for one
//! row).
//!
//! State: `count`, `current`, `open`, `wrap`, `columns`.
//!
//! Events: the base's, `"open"` (1 forward, -1 backward), `"hover"`
//! (window), `"activate"` (window), `"release"` (the modifier was let
//! go), `"cancel"` (as Escape), `"key"` (Tab and Right step on, Shift+Tab and Left back, Up and
//! Down by a row, Home and End; Return commits, Escape cancels). Signals:
//! `opened`, `current_changed` (window), `activated` (window),
//! `canceled`.

use morf_value::IpcValue;

use super::{count, index, key_of, settle, stepped};
use crate::control::ControlState;
use crate::value::{boolean, number};
use crate::{Archetype, Effects};

pub(crate) struct WindowSwitcher {
    base: ControlState,
    count: usize,
    current: usize,
    open: bool,
    wrap: bool,
    columns: usize,
}

impl WindowSwitcher {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            count: 0,
            current: 0,
            open: false,
            wrap: true,
            columns: 0,
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("count".into(), (self.count as i64).into()),
            ("current".into(), (self.current as i64).into()),
            ("open".into(), self.open.into()),
            ("wrap".into(), self.wrap.into()),
            ("columns".into(), (self.columns as i64).into()),
        ]
    }

    fn go(&mut self, to: usize, effects: &mut Effects) -> bool {
        if to == 0 || to > self.count {
            return false;
        }
        if to != self.current {
            self.current = to;
            effects.raise("current_changed", vec![(to as i64).into()]);
        }
        true
    }

    fn commit(&mut self, effects: &mut Effects) -> bool {
        if !self.open {
            return false;
        }
        self.open = false;
        if self.current > 0 {
            effects.raise("activated", vec![(self.current as i64).into()]);
        }
        true
    }

    fn cancel(&mut self, effects: &mut Effects) -> bool {
        if !self.open {
            return false;
        }
        self.open = false;
        effects.raise("canceled", Vec::new());
        true
    }

    fn key(&mut self, arguments: &[IpcValue], effects: &mut Effects) -> bool {
        let (name, modifiers) = key_of(arguments);
        if !self.open {
            return false;
        }
        let mirrored = self.base.mirrored;
        let row = self.columns.max(1) as i64;
        let step = match name {
            "Tab" if modifiers.contains("shift") => -1,
            "Tab" => 1,
            "ISO_Left_Tab" => -1,
            "Right" => {
                if mirrored {
                    -1
                } else {
                    1
                }
            }
            "Left" => {
                if mirrored {
                    1
                } else {
                    -1
                }
            }
            "Down" if self.columns > 0 => row,
            "Up" if self.columns > 0 => -row,
            "Home" => return self.go(1, effects),
            "End" => return self.go(self.count, effects),
            "Return" | "KP_Enter" => return self.commit(effects),
            "Escape" => return self.cancel(effects),
            _ => return false,
        };
        let to = if step.abs() > 1 {
            let at = self.current as i64 + step;
            if at < 1 || at > self.count as i64 {
                return true;
            }
            at as usize
        } else {
            stepped(self.current, self.count, step, self.wrap)
        };
        self.go(to, effects)
    }
}

impl Archetype for WindowSwitcher {
    fn name(&self) -> &'static str {
        "WindowSwitcher"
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
            "open" if self.count > 0 && self.base.enabled => {
                let backward = number(arguments.first()).unwrap_or(1.0) < 0.0;
                let to = match (backward, self.count) {
                    (true, n) => n,
                    (false, 1) => 1,
                    (false, _) => 2,
                };
                self.open = true;
                effects.raise("opened", Vec::new());
                self.go(to, &mut effects);
            }
            "hover" if self.open => {
                self.go(index(arguments.first()), &mut effects);
            }
            "activate" if self.open => {
                if self.go(index(arguments.first()), &mut effects) {
                    effects.handled = self.commit(&mut effects);
                }
            }
            "release" => effects.handled = self.commit(&mut effects),
            "cancel" => effects.handled = self.cancel(&mut effects),
            "key" => effects.handled = self.key(arguments, &mut effects),
            "open" | "hover" | "activate" | "clicked" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("WindowSwitcher has no event `{event}`"));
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
            "count" => {
                self.count = count(value);
                self.current = self.current.min(self.count);
                if self.count == 0 && self.open {
                    self.open = false;
                    effects.raise("canceled", Vec::new());
                }
            }
            "current" => self.current = index(Some(value)).min(self.count),
            "wrap" => self.wrap = boolean(Some(value)).unwrap_or(true),
            "columns" => self.columns = index(Some(value)),
            _ => return Err(format!("WindowSwitcher has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(w: &mut WindowSwitcher, name: &str, modifiers: &str) -> Effects {
        w.handle("key", &[name.into(), modifiers.into()]).unwrap()
    }

    #[test]
    fn it_opens_on_the_window_before_and_commits_on_release() {
        let mut w = WindowSwitcher::new();
        w.configure("count", &4.into()).unwrap();
        w.handle("open", &[1.into()]).unwrap();
        assert_eq!((w.open, w.current), (true, 2));
        key(&mut w, "Tab", "alt");
        key(&mut w, "Tab", "alt");
        key(&mut w, "Tab", "alt");
        assert_eq!(w.current, 1, "it goes round");
        key(&mut w, "Tab", "alt+shift");
        let effects = w.handle("release", &[]).unwrap();
        assert_eq!(effects.signals, vec![("activated".into(), vec![4.into()])]);
        assert!(!w.open);
        assert!(!key(&mut w, "Tab", "alt").handled, "closed, keys go past");
    }

    #[test]
    fn escape_cancels_and_a_grid_steps_by_rows() {
        let mut w = WindowSwitcher::new();
        w.configure("count", &7.into()).unwrap();
        w.configure("columns", &3.into()).unwrap();
        w.handle("open", &[(-1).into()]).unwrap();
        assert_eq!(w.current, 7);
        key(&mut w, "Up", "");
        assert_eq!(w.current, 4);
        key(&mut w, "Down", "");
        key(&mut w, "Down", "");
        assert_eq!(w.current, 7, "no row below the last");
        let effects = key(&mut w, "Escape", "");
        assert_eq!(effects.signals, vec![("canceled".into(), vec![])]);
        assert!(w.handle("release", &[]).unwrap().signals.is_empty());
        w.handle("open", &[1.into()]).unwrap();
        let effects = w.handle("cancel", &[]).unwrap();
        assert_eq!(effects.signals, vec![("canceled".into(), vec![])]);
        assert!(
            w.handle("cancel", &[]).unwrap().signals.is_empty(),
            "closed, nothing to cancel"
        );
    }
}
