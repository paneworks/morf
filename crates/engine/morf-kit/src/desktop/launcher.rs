//! `Launcher`: a query and the results it finds -- an application
//! launcher, a run prompt. Typing goes to its query field; the arrows walk
//! the results, Return opens the current one, Escape clears the query and,
//! when it is empty, closes.
//!
//! Settings: `query`, `count` (the results found, or a list of them),
//! `current` (from 1), `wrap`, `page` (results a Page Up or Down moves),
//! `skip` (the results the keys pass over: headings, separators),
//! `stepping` (a step key asks the configuration where to go).
//!
//! State: `query`, `count`, `current` (0 with none), `empty` (nothing
//! found), `wrap`, `page`, `skip`, `stepping`.
//!
//! Events: the base's, `"query"` (the field's text), `"hover"` (result),
//! `"activate"` (result), `"walk"` (a step), `"key"` (Up, Down, Tab,
//! Shift+Tab, Ctrl+N and Ctrl+P step, Page Up and Page Down by a page;
//! Return activates; Escape clears, then closes). A skipped result is never
//! current. Signals: `query_changed` (text), `current_changed` (result),
//! `activated` (result), `dismissed`, `step_requested` (current, step:
//! a step key while `stepping`).

use morf_value::IpcValue;

use super::{count, index, index_list, indices, key_of, settle, stepped};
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
    skip: Vec<usize>,
    stepping: bool,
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
            skip: Vec::new(),
            stepping: false,
        }
    }

    fn skipped(&self, result: usize) -> bool {
        self.skip.contains(&result)
    }

    /// The first result from `from` going `way` (1 or -1) the keys stop
    /// on, `from` included; 0 for none.
    fn landing(&self, from: usize, way: i64) -> usize {
        let mut at = from as i64;
        while at >= 1 && at <= self.count as i64 {
            if !self.skipped(at as usize) {
                return at as usize;
            }
            at += way;
        }
        0
    }

    /// Where `step` from the current result lands, past those skipped: one
    /// at a time goes round with `wrap`, a page stops at the ends.
    fn walked(&self, step: i64) -> usize {
        if step.abs() > 1 {
            let to = (self.current.max(1) as i64 + step).clamp(1, self.count as i64) as usize;
            let found = self.landing(to, step.signum());
            return if found > 0 {
                found
            } else {
                self.landing(to, -step.signum())
            };
        }
        let mut at = self.current;
        for _ in 0..self.count {
            let next = stepped(at, self.count, step, self.wrap);
            if next == at {
                break;
            }
            if !self.skipped(next) {
                return next;
            }
            at = next;
        }
        self.current
    }

    fn walk(&mut self, step: i64, effects: &mut Effects) -> bool {
        if self.count == 0 {
            return false;
        }
        let to = self.walked(step);
        self.go(to, effects)
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("query".into(), self.query.as_str().into()),
            ("count".into(), (self.count as i64).into()),
            ("current".into(), (self.current as i64).into()),
            ("empty".into(), (self.count == 0).into()),
            ("wrap".into(), self.wrap.into()),
            ("page".into(), (self.page as i64).into()),
            ("skip".into(), index_list(&self.skip)),
            ("stepping".into(), self.stepping.into()),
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
        if result == 0 || result > self.count || !self.base.enabled || self.skipped(result) {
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
        let first = self.landing(1, 1);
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
        if self.stepping {
            effects.raise(
                "step_requested",
                vec![(self.current as i64).into(), step.into()],
            );
            return true;
        }
        self.walk(step, effects)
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
                if to > 0 && !self.skipped(to) {
                    self.go(to, &mut effects);
                }
            }
            "activate" => {
                let result = index(arguments.first());
                if !self.skipped(result) {
                    self.go(result, &mut effects);
                    effects.handled = self.activate(result, &mut effects);
                }
            }
            "walk" => {
                let step = number(arguments.first()).unwrap_or(0.0) as i64;
                effects.handled = step != 0 && self.walk(step, &mut effects);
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
                let keep =
                    if self.current == 0 || self.current > self.count || self.skipped(self.current)
                    {
                        self.landing(1, 1)
                    } else {
                        self.current
                    };
                self.go(keep, &mut effects);
            }
            "skip" => {
                self.skip = indices(value);
                if self.skipped(self.current) {
                    let on = self.landing(self.current, 1);
                    let to = if on > 0 {
                        on
                    } else {
                        self.landing(self.current, -1)
                    };
                    self.go(to, &mut effects);
                }
            }
            "stepping" => self.stepping = boolean(Some(value)).unwrap_or(false),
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
    fn the_keys_pass_over_skipped_results_and_a_stepping_launcher_asks() {
        let mut l = Launcher::new();
        l.configure("count", &6.into()).unwrap();
        l.configure("skip", &crate::module::list(vec![1.into(), 4.into()]))
            .unwrap();
        assert_eq!(l.current, 2, "a heading is never current");
        key(&mut l, "Down", "");
        assert_eq!(l.current, 3);
        key(&mut l, "Down", "");
        assert_eq!(l.current, 5, "past the heading");
        key(&mut l, "Down", "");
        key(&mut l, "Down", "");
        assert_eq!(l.current, 2, "round, past the first heading");
        l.handle("hover", &[4.into()]).unwrap();
        assert_eq!(l.current, 2);
        assert!(!l.handle("activate", &[1.into()]).unwrap().handled);
        l.handle("walk", &[2.into()]).unwrap();
        assert_eq!(l.current, 5, "a page lands past a heading");
        l.configure("stepping", &true.into()).unwrap();
        let effects = key(&mut l, "Up", "");
        assert_eq!(
            effects.signals,
            vec![(
                "step_requested".into(),
                vec![IpcValue::Integer(5), IpcValue::Integer(-1)]
            )]
        );
        assert_eq!(l.current, 5, "the configuration says where");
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
