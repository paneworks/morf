//! `Sidebar`: AdwSidebar's choice over sections of items, and its
//! SidebarMode.
//!
//! Settings: `items` (every item in order across the sections, each
//! `{ section, enabled, visible }`), `mode` (`"sidebar"`: an item is chosen
//! and stays chosen; `"page"`: an item is activated and nothing stays
//! chosen), `selected` (from 1; 0 for none).
//!
//! State: `selected`, `cursor` (the item the keys are on), `section` (the
//! cursor's), `mode`.
//!
//! Events: the base's, `"select"` (index), `"activate"` (index), `"key"`
//! (Up and Down walk the items that are enabled and shown, across the
//! sections; Home and End; Return and space activate). Signals: `selected`
//! (index), `activated` (index).

use morf_value::{IpcTable, IpcValue};

use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

#[derive(Clone, Copy, Debug, PartialEq)]
struct Item {
    section: i64,
    enabled: bool,
    visible: bool,
}

pub(crate) struct Sidebar {
    base: ControlState,
    items: Vec<Item>,
    page: bool,
    selected: usize,
    cursor: usize,
}

impl Sidebar {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            items: Vec::new(),
            page: false,
            selected: 0,
            cursor: 0,
        }
    }

    fn usable(&self, index: usize) -> bool {
        index >= 1
            && self
                .items
                .get(index - 1)
                .is_some_and(|i| i.enabled && i.visible)
    }

    fn walk(&self, from: usize, step: i64) -> Option<usize> {
        let mut at = from as i64;
        loop {
            at += step;
            if at < 1 || at as usize > self.items.len() {
                return None;
            }
            if self.usable(at as usize) {
                return Some(at as usize);
            }
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let section = self
            .cursor
            .checked_sub(1)
            .and_then(|i| self.items.get(i))
            .map_or(0, |i| i.section);
        vec![
            ("selected".into(), (self.selected as i64).into()),
            ("cursor".into(), (self.cursor as i64).into()),
            ("section".into(), section.into()),
            (
                "mode".into(),
                if self.page { "page" } else { "sidebar" }.into(),
            ),
        ]
    }

    fn settle(&self, effects: &mut Effects) {
        for (field, value) in self.fields() {
            effects.set(&field, value);
        }
    }

    fn select(&mut self, index: usize, effects: &mut Effects) -> bool {
        if !self.usable(index) {
            return false;
        }
        self.cursor = index;
        if !self.page && self.selected != index {
            self.selected = index;
            effects.raise("selected", vec![(index as i64).into()]);
        }
        self.settle(effects);
        true
    }

    fn activate(&mut self, index: usize, effects: &mut Effects) -> bool {
        if !self.select(index, effects) {
            return false;
        }
        effects.raise("activated", vec![(index as i64).into()]);
        true
    }
}

fn items_of(value: &IpcValue) -> Vec<Item> {
    let IpcValue::Table(t) = value else {
        return Vec::new();
    };
    let IpcTable::List(list) = t.as_ref() else {
        return Vec::new();
    };
    list.iter()
        .map(|entry| {
            let field = |k: &str| match entry {
                IpcValue::Table(t) => match t.as_ref() {
                    IpcTable::Map(m) => m.get(k).cloned(),
                    _ => None,
                },
                _ => None,
            };
            Item {
                section: field("section")
                    .and_then(|v| number(Some(&v)))
                    .unwrap_or(1.0) as i64,
                enabled: field("enabled")
                    .and_then(|v| boolean(Some(&v)))
                    .unwrap_or(true),
                visible: field("visible")
                    .and_then(|v| boolean(Some(&v)))
                    .unwrap_or(true),
            }
        })
        .collect()
}

impl Archetype for Sidebar {
    fn name(&self) -> &'static str {
        "Sidebar"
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
        let index = number(arguments.first()).unwrap_or(0.0).max(0.0) as usize;
        match event {
            "select" if self.base.enabled => effects.handled = self.select(index, &mut effects),
            "activate" if self.base.enabled => effects.handled = self.activate(index, &mut effects),
            "key" if self.base.enabled => {
                let name = text(arguments.first()).unwrap_or("");
                let target = match name {
                    "Down" => self.walk(self.cursor, 1),
                    "Up" if self.cursor == 0 => self.walk(self.items.len() + 1, -1),
                    "Up" => self.walk(self.cursor, -1),
                    "Home" => self.walk(0, 1),
                    "End" => self.walk(self.items.len() + 1, -1),
                    "Return" | "KP_Enter" | "space" => {
                        let at = self.cursor;
                        effects.handled = self.activate(at, &mut effects);
                        return Ok(effects);
                    }
                    _ => None,
                };
                if let Some(at) = target {
                    effects.handled = self.select(at, &mut effects);
                }
            }
            "select" | "activate" | "key" | "clicked" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Sidebar has no event `{event}`"));
            }
        }
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        let mut effects = Effects::default();
        match field {
            "items" => {
                self.items = items_of(value);
                if !self.usable(self.selected) {
                    self.selected = 0;
                }
                if !self.usable(self.cursor) {
                    self.cursor = self.selected;
                }
            }
            "mode" => {
                self.page = match text(Some(value)) {
                    Some("page") => true,
                    Some("sidebar") | None => false,
                    Some(other) => return Err(format!("no sidebar mode {other:?}")),
                };
                if self.page {
                    self.selected = 0;
                }
            }
            "selected" => {
                let index = number(Some(value)).unwrap_or(0.0).max(0.0) as usize;
                if index == 0 || !self.page && self.usable(index) {
                    self.selected = index;
                    self.cursor = index;
                }
            }
            _ => return Err(format!("Sidebar has no setting `{field}`")),
        }
        self.settle(&mut effects);
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;
    use std::sync::Arc;

    use super::*;

    fn sidebar(items: &[(i64, bool, bool)]) -> Sidebar {
        let list = items
            .iter()
            .map(|(section, enabled, visible)| {
                let mut m = BTreeMap::new();
                m.insert("section".to_owned(), IpcValue::Integer(*section));
                m.insert("enabled".to_owned(), IpcValue::Boolean(*enabled));
                m.insert("visible".to_owned(), IpcValue::Boolean(*visible));
                IpcValue::Table(Arc::new(IpcTable::Map(m)))
            })
            .collect();
        let mut s = Sidebar::new();
        s.configure("items", &IpcValue::Table(Arc::new(IpcTable::List(list))))
            .unwrap();
        s
    }

    fn key(s: &mut Sidebar, name: &str) -> Effects {
        s.handle("key", &[name.into(), "".into()]).unwrap()
    }

    #[test]
    fn the_arrows_walk_across_sections_past_what_cannot_be_chosen() {
        let mut s = sidebar(&[
            (1, true, true),
            (1, false, true),
            (2, true, false),
            (2, true, true),
        ]);
        s.configure("selected", &1.into()).unwrap();
        let effects = key(&mut s, "Down");
        assert!(effects.handled);
        assert_eq!(
            (s.selected, s.cursor),
            (4, 4),
            "the disabled and the hidden are passed"
        );
        assert!(
            effects
                .signals
                .iter()
                .any(|(n, a)| n == "selected" && a[0] == IpcValue::Integer(4))
        );
        assert!(!key(&mut s, "Down").handled, "nothing after the last");
        key(&mut s, "Home");
        assert_eq!(s.selected, 1);
        key(&mut s, "End");
        assert_eq!(s.selected, 4);
    }

    #[test]
    fn page_mode_activates_and_keeps_nothing_chosen() {
        let mut s = sidebar(&[(1, true, true), (1, true, true)]);
        s.configure("selected", &2.into()).unwrap();
        s.configure("mode", &"page".into()).unwrap();
        assert_eq!(s.selected, 0);
        let effects = s.handle("activate", &[2.into()]).unwrap();
        assert!(effects.signals.iter().any(|(n, _)| n == "activated"));
        assert!(!effects.signals.iter().any(|(n, _)| n == "selected"));
        assert_eq!((s.selected, s.cursor), (0, 2));
        key(&mut s, "Up");
        let effects = key(&mut s, "Return");
        assert!(
            effects
                .signals
                .iter()
                .any(|(n, a)| n == "activated" && a[0] == IpcValue::Integer(1))
        );
        assert!(s.configure("mode", &"rail".into()).is_err());
    }

    #[test]
    fn a_disabled_item_cannot_be_chosen_by_a_press() {
        let mut s = sidebar(&[(1, true, true), (1, false, true)]);
        assert!(!s.handle("select", &[2.into()]).unwrap().handled);
        assert_eq!(s.selected, 0);
    }
}
