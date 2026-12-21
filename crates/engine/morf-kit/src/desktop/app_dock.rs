//! `AppDock`: a desktop's dock of applications -- launchers and running
//! apps along an edge, those near the pointer magnified, hiding like a
//! panel. (The editor's dock of panes is `Dock`.)
//!
//! Settings: `items` (one per app, `{ running, attention }`, or how many),
//! `focused` (the app with focus, from 1; 0 for none; kept for items
//! that come after it), `edge`,
//! `autohide`, `hide_delay`, `magnify` (how much the app under the
//! pointer grows: 1 for none), `reach` (how many items away the growth
//! fades out).
//!
//! State: `count`, `edge`, `orientation`, `focused`, `running`,
//! `attention` (lists of items), `hovered_item` (0 for none), `cursor`
//! (the item the keys are on), `pointer` (where the pointer is along the
//! dock, in items from its start; -1 off it), `magnify`, `reach`, and the
//! hiding's `autohide`, `revealed`, `hide_in`, `serial`.
//!
//! Events: the base's, `"hover"` (item, 0 off), `"pointer"` (items
//! along, or -1), `"activate"` (item, button: `"middle"` opens another
//! window), `"context"` (item), `"key"` (the arrows along the dock move
//! the cursor, Home and End; Return and space activate, Menu and Shift+F10
//! ask for its menu), `"edge"`, `"hold"`, `"advance"`. Signals:
//! `activated` (item), `launched` (item: a new window), `context`
//! (item), `revealed` (bool).

use morf_value::{IpcTable, IpcValue};

use super::{
    EDGES, Reveal, along, choice, count, index, index_list, key_of, settle, stepped, vertical_edge,
};
use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

pub(crate) struct AppDock {
    base: ControlState,
    count: usize,
    running: Vec<usize>,
    attention: Vec<usize>,
    focused: usize,
    asked: usize,
    edge: &'static str,
    hovered: usize,
    cursor: usize,
    pointer: f64,
    magnify: f64,
    reach: f64,
    reveal: Reveal,
}

impl AppDock {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            count: 0,
            running: Vec::new(),
            attention: Vec::new(),
            focused: 0,
            asked: 0,
            edge: "bottom",
            hovered: 0,
            cursor: 0,
            pointer: -1.0,
            magnify: 1.0,
            reach: 2.0,
            reveal: Reveal::new(),
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let orientation = if vertical_edge(self.edge) {
            "vertical"
        } else {
            "horizontal"
        };
        let mut fields = vec![
            ("count".into(), (self.count as i64).into()),
            ("edge".into(), self.edge.into()),
            ("orientation".into(), orientation.into()),
            ("focused".into(), (self.focused as i64).into()),
            ("running".into(), index_list(&self.running)),
            ("attention".into(), index_list(&self.attention)),
            ("hovered_item".into(), (self.hovered as i64).into()),
            ("cursor".into(), (self.cursor as i64).into()),
            ("pointer".into(), self.pointer.into()),
            ("magnify".into(), self.magnify.into()),
            ("reach".into(), self.reach.into()),
        ];
        fields.extend(self.reveal.fields());
        fields
    }

    fn take_items(&mut self, value: &IpcValue) {
        self.running.clear();
        self.attention.clear();
        self.count = count(value);
        if let IpcValue::Table(t) = value
            && let IpcTable::List(items) = t.as_ref()
        {
            for (i, item) in items.iter().enumerate() {
                let flag = |k: &str| match item {
                    IpcValue::Table(t) => match t.as_ref() {
                        IpcTable::Map(m) => boolean(m.get(k)).unwrap_or(false),
                        IpcTable::List(_) => false,
                    },
                    _ => false,
                };
                if flag("running") {
                    self.running.push(i + 1);
                }
                if flag("attention") {
                    self.attention.push(i + 1);
                }
            }
        }
        for at in [&mut self.hovered, &mut self.cursor] {
            if *at > self.count {
                *at = 0;
            }
        }
        // The focus asked for before its app came.
        self.focused = if self.asked > self.count {
            0
        } else {
            self.asked
        };
    }

    fn activate(&self, item: usize, button: &str, effects: &mut Effects) -> bool {
        if item == 0 || item > self.count || !self.base.enabled {
            return false;
        }
        let signal = if button == "middle" {
            "launched"
        } else {
            "activated"
        };
        effects.raise(signal, vec![(item as i64).into()]);
        true
    }

    fn key(&mut self, arguments: &[IpcValue], effects: &mut Effects) -> bool {
        let (name, modifiers) = key_of(arguments);
        let vertical = vertical_edge(self.edge);
        if let Some(step) = along(name, vertical, self.base.mirrored) {
            self.cursor = stepped(self.cursor, self.count, step, false);
            return self.cursor > 0;
        }
        match name {
            "Home" | "End" if self.count > 0 => {
                self.cursor = if name == "Home" { 1 } else { self.count };
                true
            }
            "Return" | "KP_Enter" | "space" => self.activate(self.cursor, "left", effects),
            "Menu" => self.context(self.cursor, effects),
            "F10" if modifiers.contains("shift") => self.context(self.cursor, effects),
            _ => false,
        }
    }

    fn context(&self, item: usize, effects: &mut Effects) -> bool {
        if item == 0 || item > self.count {
            return false;
        }
        effects.raise("context", vec![(item as i64).into()]);
        true
    }
}

impl Archetype for AppDock {
    fn name(&self) -> &'static str {
        "AppDock"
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
        let item = index(arguments.first());
        match event {
            "entered" | "exited" => {
                effects = self.base.handle(event, arguments).unwrap_or_default();
                if event == "exited" {
                    self.hovered = 0;
                    self.pointer = -1.0;
                }
                self.reveal.pointer(event == "entered", &mut effects);
            }
            "hover" => self.hovered = item.min(self.count),
            "pointer" => self.pointer = number(arguments.first()).unwrap_or(-1.0),
            "activate" => {
                let button = text(arguments.get(1)).unwrap_or("left");
                effects.handled = self.activate(item, button, &mut effects);
            }
            "context" => effects.handled = self.context(item, &mut effects),
            "key" => effects.handled = self.key(arguments, &mut effects),
            "edge" => self.reveal.touch(&mut effects),
            "hold" => self
                .reveal
                .hold(boolean(arguments.first()).unwrap_or(false), &mut effects),
            "advance" => self
                .reveal
                .advance(number(arguments.first()).unwrap_or(0.0), &mut effects),
            "clicked" => return Ok(effects),
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("AppDock has no event `{event}`"));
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
            "items" => self.take_items(value),
            "focused" => {
                self.asked = index(Some(value));
                self.focused = self.asked.min(self.count);
            }
            "edge" => self.edge = choice(value, EDGES, "bottom", "dock edge")?,
            "magnify" => self.magnify = number(Some(value)).unwrap_or(1.0).max(1.0),
            "reach" => self.reach = number(Some(value)).unwrap_or(2.0).max(0.5),
            "hide_delay" => self.reveal.delay = number(Some(value)).unwrap_or(600.0).max(0.0),
            "autohide" => self
                .reveal
                .set_autohide(boolean(Some(value)).unwrap_or(false), &mut effects),
            _ => return Err(format!("AppDock has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;
    use std::sync::Arc;

    use super::*;

    fn app(running: bool) -> IpcValue {
        let mut m = BTreeMap::new();
        m.insert("running".to_owned(), IpcValue::Boolean(running));
        IpcValue::Table(Arc::new(IpcTable::Map(m)))
    }

    fn dock() -> AppDock {
        let mut d = AppDock::new();
        let items = IpcValue::Table(Arc::new(IpcTable::List(vec![
            app(true),
            app(false),
            app(true),
        ])));
        d.configure("items", &items).unwrap();
        d
    }

    fn raised(effects: &Effects) -> Vec<(String, IpcValue)> {
        effects
            .signals
            .iter()
            .map(|(n, a)| (n.clone(), a.first().cloned().unwrap_or(IpcValue::Nil)))
            .collect()
    }

    #[test]
    fn the_keys_walk_the_apps_and_open_one() {
        let mut d = dock();
        assert_eq!(d.running, vec![1, 3]);
        let key =
            |d: &mut AppDock, k: &str, m: &str| d.handle("key", &[k.into(), m.into()]).unwrap();
        key(&mut d, "Right", "");
        key(&mut d, "Right", "");
        assert_eq!(d.cursor, 2);
        let effects = key(&mut d, "Return", "");
        assert_eq!(
            raised(&effects),
            vec![("activated".into(), IpcValue::Integer(2))]
        );
        let effects = key(&mut d, "F10", "shift");
        assert_eq!(
            raised(&effects),
            vec![("context".into(), IpcValue::Integer(2))]
        );
        key(&mut d, "End", "");
        assert_eq!(d.cursor, 3);
        assert!(!key(&mut d, "Up", "").handled, "across a bottom dock");
    }

    #[test]
    fn a_middle_press_opens_another_window() {
        let mut d = dock();
        let effects = d.handle("activate", &[1.into(), "middle".into()]).unwrap();
        assert_eq!(
            raised(&effects),
            vec![("launched".into(), IpcValue::Integer(1))]
        );
        assert!(!d.handle("activate", &[9.into()]).unwrap().handled);
    }

    #[test]
    fn the_focus_waits_for_its_app() {
        let mut d = AppDock::new();
        d.configure("focused", &3.into()).unwrap();
        assert_eq!(d.focused, 0);
        let items = IpcValue::Table(Arc::new(IpcTable::List(vec![app(true); 3])));
        d.configure("items", &items).unwrap();
        assert_eq!(d.focused, 3);
    }

    #[test]
    fn leaving_forgets_the_pointer() {
        let mut d = dock();
        d.handle("entered", &[]).unwrap();
        d.handle("hover", &[2.into()]).unwrap();
        d.handle("pointer", &[1.5.into()]).unwrap();
        d.handle("exited", &[]).unwrap();
        assert_eq!((d.hovered, d.pointer), (0, -1.0));
    }
}
