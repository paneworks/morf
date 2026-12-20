//! `Launcher`: a query and the results it finds -- an application
//! launcher, a run prompt. Typing goes to its query field; the arrows walk
//! the results, Return opens the current one, Escape clears the query and,
//! when it is empty, closes.
//!
//! Settings: `query`, `count` (the results found, or a list of them),
//! `current` (from 1), `wrap`, `page` (results a Page Up or Down moves).
//!
//! State: `query`, `count`, `current` (0 with none), `empty` (nothing
//! found), `wrap`, `page`.
//!
//! Events: the base's, `"query"` (the field's text), `"hover"` (result),
//! `"activate"` (result), `"key"` (Up, Down, Tab, Shift+Tab, Ctrl+N and
//! Ctrl+P step, Page Up and Page Down by a page; Return activates; Escape
//! clears, then closes). Signals: `query_changed` (text),
//! `current_changed` (result), `activated` (result), `dismissed`.

use morf_value::IpcValue;

use super::{count, index, key_of, settle, stepped};
use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

pub(crate) struct Launcher {
    base: ControlState,
    query: String,
    count: usize,
    current: usize,
    wrap: bool,
    page: usize,
}

impl Launcher {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            query: String::new(),
            count: 0,
            current: 0,
            wrap: true,
            page: 8,
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("query".into(), self.query.as_str().into()),
            ("count".into(), (self.count as i64).into()),
            ("current".into(), (self.current as i64).into()),
            ("empty".into(), (self.count == 0).into()),
            ("wrap".into(), self.wrap.into()),
            ("page".into(), (self.page as i64).into()),
        ]
    }

    fn go(&mut self, to: usize, effects: &mut Effects) -> bool {
        let to = to.min(self.count);
        if to == self.current {
            return to > 0;
        }
        self.current = to;
        effects.raise("current_changed", vec![(to as i64).into()]);
        true
    }

    fn activate(&self, result: usize, effects: &mut Effects) -> bool {
        if result == 0 || result > self.count || !self.base.enabled {
            return false;
        }
        effects.raise("activated", vec![(result as i64).into()]);
        true
    }

    fn set_query(&mut self, query: &str, effects: &mut Effects) {
        if query == self.query {
            return;
        }
        self.query = query.to_owned();
        effects.raise("query_changed", vec![query.into()]);
        let first = usize::from(self.count > 0);
        self.go(first, effects);
    }

    fn key(&mut self, arguments: &[IpcValue], effects: &mut Effects) -> bool {
        let (name, modifiers) = key_of(arguments);
        let ctrl = modifiers.contains("ctrl");
        let step = match name {
            "Down" => 1,
            "Up" => -1,
            "Tab" if !modifiers.contains("shift") => 1,
            "Tab" | "ISO_Left_Tab" => -1,
            "n" if ctrl => 1,
            "p" if ctrl => -1,
            "Page_Down" => self.page as i64,
            "Page_Up" => -(self.page as i64),
            "Return" | "KP_Enter" => return self.activate(self.current, effects),
            "Escape" => {
                if self.query.is_empty() {
                    effects.raise("dismissed", Vec::new());
                } else {
                    self.set_query("", effects);
                }
                return true;
            }
            _ => return false,
        };
        if self.count == 0 {
            return false;
        }
        let paged = step.abs() > 1;
        let to = if paged {
            (self.current.max(1) as i64 + step).clamp(1, self.count as i64) as usize
        } else {
            stepped(self.current, self.count, step, self.wrap)
        };
        self.go(to, effects)
    }
}

impl Archetype for Launcher {
    fn name(&self) -> &'static str {
        "Launcher"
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
            "query" => self.set_query(text(arguments.first()).unwrap_or(""), &mut effects),
            "hover" => {
                let to = index(arguments.first());
                if to > 0 {
                    self.go(to, &mut effects);
                }
            }
            "activate" => {
                let result = index(arguments.first());
                self.go(result, &mut effects);
                effects.handled = self.activate(result, &mut effects);
            }
            "key" => effects.handled = self.key(arguments, &mut effects),
            "clicked" => return Ok(effects),
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Launcher has no event `{event}`"));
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
            "query" => self.query = text(Some(value)).unwrap_or("").to_owned(),
            "count" => {
                self.count = count(value);
                let keep = if self.current == 0 || self.current > self.count {
                    usize::from(self.count > 0)
                } else {
                    self.current
                };
                self.go(keep, &mut effects);
            }
            "current" => {
                let to = index(Some(value));
                self.go(to, &mut effects);
            }
            "wrap" => self.wrap = boolean(Some(value)).unwrap_or(true),
            "page" => self.page = number(Some(value)).unwrap_or(8.0).max(1.0) as usize,
            _ => return Err(format!("Launcher has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(l: &mut Launcher, name: &str, modifiers: &str) -> Effects {
        l.handle("key", &[name.into(), modifiers.into()]).unwrap()
    }

    fn signals(effects: &Effects) -> Vec<&str> {
        effects.signals.iter().map(|(n, _)| n.as_str()).collect()
    }

    #[test]
    fn a_query_finds_results_and_the_first_is_current() {
        let mut l = Launcher::new();
        let effects = l.handle("query", &["fi".into()]).unwrap();
        assert_eq!(signals(&effects), ["query_changed"]);
        l.configure("count", &3.into()).unwrap();
        assert_eq!(l.current, 1);
        key(&mut l, "Down", "");
        key(&mut l, "n", "ctrl");
        assert_eq!(l.current, 3);
        key(&mut l, "Down", "");
        assert_eq!(l.current, 1, "it goes round");
        key(&mut l, "Tab", "shift");
        assert_eq!(l.current, 3);
        let effects = key(&mut l, "Return", "");
        assert_eq!(
            effects.signals,
            vec![("activated".into(), vec![IpcValue::Integer(3)])]
        );
        l.configure("count", &2.into()).unwrap();
        assert_eq!(l.current, 1, "past the results, back to the first");
    }

    #[test]
    fn escape_clears_the_query_then_closes() {
        let mut l = Launcher::new();
        l.handle("query", &["term".into()]).unwrap();
        let effects = key(&mut l, "Escape", "");
        assert_eq!(signals(&effects), ["query_changed"]);
        assert_eq!(l.query, "");
        let effects = key(&mut l, "Escape", "");
        assert_eq!(signals(&effects), ["dismissed"]);
    }

    #[test]
    fn a_page_moves_by_its_size_and_stops_at_the_ends() {
        let mut l = Launcher::new();
        l.configure("count", &20.into()).unwrap();
        l.configure("page", &5.into()).unwrap();
        key(&mut l, "Page_Down", "");
        assert_eq!(l.current, 6);
        key(&mut l, "Page_Up", "");
        key(&mut l, "Page_Up", "");
        assert_eq!(l.current, 1);
        assert!(
            !Launcher::new()
                .handle("key", &["Down".into(), "".into()])
                .unwrap()
                .handled
        );
    }
}
