//! `NotificationList`: a notification centre -- notifications grouped by
//! their app, the group with the newest first; a group of several shows
//! its newest few under a header until expanded; each is dismissed alone,
//! a group at once or all together, and the keys walk the rows.
//!
//! Notifications and groups are numbers the caller gives (from 1); group 0
//! has no header.
//!
//! Settings: `grouped` (by app, or one flat list), `peek` (how many a
//! collapsed group shows), `owned` (a dismissal takes the notification
//! out; false when the caller keeps the list and sends `"set"`),
//! `headers` (`"several"`: over a group of more than one; `"always"`),
//! `has_more` (the caller has more to give), `undo` (how many the caller
//! can bring back: once given, the count is always the caller's).
//!
//! State: `count`, `groups`, `rows` (what shows, in order: a group's
//! header as minus its number, a notification as its number), `cursor`
//! (the row the keys are on, 0 for none), `expanded` (the groups
//! expanded), `grouped`, `peek`, `serial` (counts changes to `rows`),
//! `has_more`, `undo` (how many the last dismissal took, or the caller's),
//! `taken` (the notifications `"undo"` brings back).
//!
//! Events: the base's, `"add"` (notification, group: it goes first in its
//! group, the group first), `"remove"` (notification: closed from
//! elsewhere, no signal), `"dismiss"` (notification), `"dismiss_group"`
//! (group), `"clear"`, `"expand"` (group, bool or nothing to toggle),
//! `"activate"` (notification), `"hover"` (row), `"key"` (Up and Down
//! walk the rows, Home and End; Delete and BackSpace dismiss the row's
//! notification or group; Return activates a notification; Return, space
//! and Right expand a group, Left collapses it), `"set"` (notifications
//! and their groups, in order, and how many the centre holds), `"undo"`,
//! `"load_more"` (group, or nothing for the list), `"section_action"`,
//! `"section_toggled"` and `"group_action"` (raised as they come).
//! Signals: `dismissed` (notification, reason `"dismissed"` or
//! `"cleared"`), `cleared` (the notifications a clear took),
//! `activated` (notification), `group_toggled` (group, expanded), `undo`
//! (the notifications brought back), `load_more`, `section_action`,
//! `section_toggled`, `group_action`.

use morf_value::{IpcTable, IpcValue};

use super::{index_list, key_of, settle};
use crate::control::ControlState;
use crate::module::list;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

struct Group {
    id: i64,
    /// Newest first.
    notes: Vec<i64>,
    expanded: bool,
}

pub(crate) struct NotificationList {
    base: ControlState,
    groups: Vec<Group>,
    grouped: bool,
    peek: usize,
    rows: Vec<i64>,
    cursor: i64,
    serial: i64,
    owned: bool,
    always: bool,
    has_more: bool,
    /// The last dismissal's notifications, with their groups.
    taken: Vec<(i64, i64)>,
    undo: i64,
    /// The caller says how many can come back.
    told: bool,
    total: Option<usize>,
}

/// The numbers a list argument holds.
fn numbers(value: Option<&IpcValue>) -> Vec<i64> {
    match value {
        Some(IpcValue::Table(t)) => match t.as_ref() {
            IpcTable::List(items) => items
                .iter()
                .map(|v| number(Some(v)).unwrap_or(0.0) as i64)
                .collect(),
            IpcTable::Map(_) => Vec::new(),
        },
        _ => Vec::new(),
    }
}

impl NotificationList {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            groups: Vec::new(),
            grouped: true,
            peek: 1,
            rows: Vec::new(),
            cursor: 0,
            serial: 0,
            owned: true,
            always: false,
            has_more: false,
            taken: Vec::new(),
            undo: 0,
            told: false,
            total: None,
        }
    }

    fn count(&self) -> usize {
        let shown = self.groups.iter().map(|g| g.notes.len()).sum();
        self.total.unwrap_or(shown)
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let expanded: Vec<usize> = self
            .groups
            .iter()
            .filter(|g| g.expanded)
            .map(|g| g.id as usize)
            .collect();
        vec![
            ("count".into(), (self.count() as i64).into()),
            ("groups".into(), (self.groups.len() as i64).into()),
            (
                "rows".into(),
                list(self.rows.iter().map(|r| IpcValue::Integer(*r)).collect()),
            ),
            ("cursor".into(), self.cursor.into()),
            ("expanded".into(), index_list(&expanded)),
            ("grouped".into(), self.grouped.into()),
            ("peek".into(), (self.peek as i64).into()),
            ("serial".into(), self.serial.into()),
            ("has_more".into(), self.has_more.into()),
            ("undo".into(), self.undo.into()),
            (
                "taken".into(),
                list(
                    self.taken
                        .iter()
                        .map(|(n, _)| IpcValue::Integer(*n))
                        .collect(),
                ),
            ),
        ]
    }

    /// Lays the rows out again, keeping the cursor on its row or the one
    /// now where it was.
    fn layout(&mut self) {
        let at = self.rows.iter().position(|r| *r == self.cursor);
        let mut rows = Vec::new();
        for group in &self.groups {
            let header = self.grouped && group.id != 0 && (self.always || group.notes.len() > 1);
            if header {
                rows.push(-group.id);
            }
            let shown = if !header || group.expanded {
                group.notes.len()
            } else {
                self.peek.min(group.notes.len())
            };
            rows.extend(&group.notes[..shown]);
        }
        if rows != self.rows {
            self.rows = rows;
            self.serial += 1;
        }
        if self.cursor != 0 && !self.rows.contains(&self.cursor) {
            self.cursor = at
                .map(|i| self.rows[i.min(self.rows.len().saturating_sub(1))])
                .filter(|_| !self.rows.is_empty())
                .unwrap_or(0);
        }
    }

    fn group_of(&self, note: i64) -> Option<usize> {
        self.groups.iter().position(|g| g.notes.contains(&note))
    }

    fn add(&mut self, note: i64, group: i64) {
        self.take(note);
        let at = match self.groups.iter().position(|g| g.id == group) {
            Some(at) => at,
            None => {
                self.groups.push(Group {
                    id: group,
                    notes: Vec::new(),
                    expanded: false,
                });
                self.groups.len() - 1
            }
        };
        let mut moved = self.groups.remove(at);
        moved.notes.insert(0, note);
        self.groups.insert(0, moved);
    }

    /// Puts `notes` in, in order, each in the group at its place in
    /// `groups`: a run of one group is that group.
    fn set(&mut self, notes: &[i64], groups: &[i64]) {
        let open: Vec<i64> = self
            .groups
            .iter()
            .filter(|g| g.expanded)
            .map(|g| g.id)
            .collect();
        self.groups.clear();
        for (at, note) in notes.iter().enumerate() {
            let id = if self.grouped {
                groups.get(at).copied().unwrap_or(0)
            } else {
                0
            };
            match self.groups.last_mut() {
                Some(g) if g.id == id => g.notes.push(*note),
                _ => self.groups.push(Group {
                    id,
                    notes: vec![*note],
                    expanded: open.contains(&id),
                }),
            }
        }
    }

    /// Remembers a dismissal, for `"undo"`.
    fn keep(&mut self, taken: Vec<(i64, i64)>) {
        if !self.told {
            self.undo = taken.len() as i64;
        }
        self.taken = taken;
    }

    /// Brings the last dismissal back (when the centre owns its list).
    fn restore(&mut self, effects: &mut Effects) -> bool {
        if self.undo == 0 {
            return false;
        }
        let taken = std::mem::take(&mut self.taken);
        self.undo = 0;
        if self.owned {
            for (note, group) in taken.iter().rev() {
                self.add(*note, *group);
            }
        }
        let notes = taken.iter().map(|(n, _)| IpcValue::Integer(*n)).collect();
        effects.raise("undo", vec![list(notes)]);
        true
    }

    /// Takes a notification out; whether it was there.
    fn take(&mut self, note: i64) -> bool {
        let Some(at) = self.group_of(note) else {
            return false;
        };
        self.groups[at].notes.retain(|n| *n != note);
        if self.groups[at].notes.is_empty() {
            self.groups.remove(at);
        }
        true
    }

    fn dismiss(&mut self, note: i64, reason: &str, effects: &mut Effects) -> bool {
        let Some(at) = self.group_of(note) else {
            return false;
        };
        self.keep(vec![(note, self.groups[at].id)]);
        if self.owned {
            self.take(note);
        }
        effects.raise("dismissed", vec![note.into(), reason.into()]);
        true
    }

    fn dismiss_group(&mut self, group: i64, effects: &mut Effects) -> bool {
        let Some(at) = self.groups.iter().position(|g| g.id == group) else {
            return false;
        };
        let notes = self.groups[at].notes.clone();
        if self.owned {
            self.groups.remove(at);
        }
        self.keep(notes.iter().map(|n| (*n, group)).collect());
        for note in notes {
            effects.raise("dismissed", vec![note.into(), "dismissed".into()]);
        }
        true
    }

    fn clear(&mut self, effects: &mut Effects) {
        let taken: Vec<(i64, i64)> = self
            .groups
            .iter()
            .flat_map(|g| g.notes.iter().map(move |n| (*n, g.id)))
            .collect();
        if taken.is_empty() {
            return;
        }
        if self.owned {
            self.groups.clear();
        }
        for (note, _) in &taken {
            effects.raise("dismissed", vec![(*note).into(), "cleared".into()]);
        }
        let notes = taken.iter().map(|(n, _)| IpcValue::Integer(*n)).collect();
        effects.raise("cleared", vec![list(notes)]);
        self.keep(taken);
    }

    fn expand(&mut self, group: i64, on: Option<bool>, effects: &mut Effects) -> bool {
        let Some(g) = self.groups.iter_mut().find(|g| g.id == group) else {
            return false;
        };
        let on = on.unwrap_or(!g.expanded);
        if g.expanded != on {
            g.expanded = on;
            effects.raise("group_toggled", vec![group.into(), on.into()]);
        }
        true
    }

    fn key(&mut self, arguments: &[IpcValue], effects: &mut Effects) -> bool {
        let at = self.rows.iter().position(|r| *r == self.cursor);
        let row = self.cursor;
        let walk = |to: Option<usize>, rows: &[i64]| to.and_then(|i| rows.get(i).copied());
        let target = match key_of(arguments).0 {
            "Down" => walk(Some(at.map_or(0, |i| i + 1)), &self.rows),
            "Up" => walk(
                at.map_or(self.rows.len().checked_sub(1), |i| i.checked_sub(1)),
                &self.rows,
            ),
            "Home" => self.rows.first().copied(),
            "End" => self.rows.last().copied(),
            "Delete" | "BackSpace" if row > 0 => return self.dismiss(row, "dismissed", effects),
            "Delete" | "BackSpace" if row < 0 => return self.dismiss_group(-row, effects),
            "Return" | "KP_Enter" if row > 0 => {
                effects.raise("activated", vec![row.into()]);
                return true;
            }
            "Return" | "KP_Enter" | "space" if row < 0 => return self.expand(-row, None, effects),
            "Right" if row < 0 => return self.expand(-row, Some(true), effects),
            "Left" if row < 0 => return self.expand(-row, Some(false), effects),
            _ => return false,
        };
        match target {
            Some(to) => {
                self.cursor = to;
                true
            }
            None => false,
        }
    }
}

impl Archetype for NotificationList {
    fn name(&self) -> &'static str {
        "NotificationList"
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
        let id = number(arguments.first()).unwrap_or(0.0) as i64;
        match event {
            "add" => {
                if id <= 0 {
                    return Err("a notification is a number from 1".into());
                }
                let group = number(arguments.get(1)).unwrap_or(0.0) as i64;
                self.add(id, if self.grouped { group.max(0) } else { 0 });
            }
            "remove" => effects.handled = self.take(id),
            "dismiss" => effects.handled = self.dismiss(id, "dismissed", &mut effects),
            "dismiss_group" => effects.handled = self.dismiss_group(id, &mut effects),
            "clear" => self.clear(&mut effects),
            "set" => {
                self.set(&numbers(arguments.first()), &numbers(arguments.get(1)));
                self.total = number(arguments.get(2)).map(|n| n.max(0.0) as usize);
            }
            "undo" => effects.handled = self.restore(&mut effects),
            "load_more" if id != 0 => effects.raise("load_more", vec![id.into()]),
            "load_more" if self.has_more => effects.raise("load_more", vec![]),
            "load_more" => effects.handled = false,
            "section_action" | "section_toggled" | "group_action" => {
                effects.raise(event, arguments.to_vec());
            }
            "expand" => {
                let on = boolean(arguments.get(1));
                effects.handled = self.expand(id, on, &mut effects);
            }
            "activate" if self.group_of(id).is_some() => {
                self.cursor = id;
                effects.raise("activated", vec![id.into()]);
            }
            "hover" if self.rows.contains(&id) => self.cursor = id,
            "key" => effects.handled = self.key(arguments, &mut effects),
            "activate" | "hover" | "clicked" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("NotificationList has no event `{event}`"));
            }
        }
        self.layout();
        settle(&mut effects, self.fields());
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        let mut effects = Effects::default();
        match field {
            "grouped" => self.grouped = boolean(Some(value)).unwrap_or(true),
            "peek" => self.peek = number(Some(value)).unwrap_or(1.0).max(1.0) as usize,
            "owned" => self.owned = boolean(Some(value)).unwrap_or(true),
            "headers" => self.always = text(Some(value)) == Some("always"),
            "has_more" => self.has_more = boolean(Some(value)).unwrap_or(false),
            "undo" => {
                self.undo = number(Some(value)).unwrap_or(0.0).max(0.0) as i64;
                self.told = true;
            }
            _ => return Err(format!("NotificationList has no setting `{field}`")),
        }
        self.layout();
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
#[path = "notification_list_tests.rs"]
mod tests;
