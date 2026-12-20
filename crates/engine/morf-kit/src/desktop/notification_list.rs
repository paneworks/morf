//! `NotificationList`: a notification centre -- notifications grouped by
//! their app, the group with the newest first; a group of several shows
//! its newest few under a header until expanded; each is dismissed alone,
//! a group at once or all together, and the keys walk the rows.
//!
//! Notifications and groups are numbers the caller gives (from 1).
//!
//! Settings: `grouped` (by app, or one flat list), `peek` (how many a
//! collapsed group shows).
//!
//! State: `count`, `groups`, `rows` (what shows, in order: a group's
//! header as minus its number, a notification as its number), `cursor`
//! (the row the keys are on, 0 for none), `expanded` (the groups
//! expanded), `grouped`, `peek`, `serial` (counts changes to `rows`).
//!
//! Events: the base's, `"add"` (notification, group: it goes first in its
//! group, the group first), `"remove"` (notification: closed from
//! elsewhere, no signal), `"dismiss"` (notification), `"dismiss_group"`
//! (group), `"clear"`, `"expand"` (group, bool or nothing to toggle),
//! `"activate"` (notification), `"hover"` (row), `"key"` (Up and Down
//! walk the rows, Home and End; Delete and BackSpace dismiss the row's
//! notification or group; Return activates a notification; Return, space
//! and Right expand a group, Left collapses it). Signals: `dismissed`
//! (notification, reason `"dismissed"` or `"cleared"`), `activated`
//! (notification), `group_toggled` (group, expanded).

use morf_value::IpcValue;

use super::{index_list, key_of, settle};
use crate::control::ControlState;
use crate::module::list;
use crate::value::{boolean, number};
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
        }
    }

    fn count(&self) -> usize {
        self.groups.iter().map(|g| g.notes.len()).sum()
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
        ]
    }

    /// Lays the rows out again, keeping the cursor on its row or the one
    /// now where it was.
    fn layout(&mut self) {
        let at = self.rows.iter().position(|r| *r == self.cursor);
        let mut rows = Vec::new();
        for group in &self.groups {
            let header = self.grouped && group.notes.len() > 1;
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
        if !self.take(note) {
            return false;
        }
        effects.raise("dismissed", vec![note.into(), reason.into()]);
        true
    }

    fn dismiss_group(&mut self, group: i64, effects: &mut Effects) -> bool {
        let Some(at) = self.groups.iter().position(|g| g.id == group) else {
            return false;
        };
        for note in self.groups.remove(at).notes {
            effects.raise("dismissed", vec![note.into(), "dismissed".into()]);
        }
        true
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
            "clear" => {
                for group in std::mem::take(&mut self.groups) {
                    for note in group.notes {
                        effects.raise("dismissed", vec![note.into(), "cleared".into()]);
                    }
                }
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
            _ => return Err(format!("NotificationList has no setting `{field}`")),
        }
        self.layout();
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn add(l: &mut NotificationList, note: i64, group: i64) {
        l.handle("add", &[note.into(), group.into()]).unwrap();
    }

    fn key(l: &mut NotificationList, name: &str) -> Effects {
        l.handle("key", &[name.into(), "".into()]).unwrap()
    }

    #[test]
    fn a_group_of_several_shows_its_newest_under_a_header() {
        let mut l = NotificationList::new();
        add(&mut l, 1, 1);
        add(&mut l, 2, 2);
        add(&mut l, 3, 1);
        assert_eq!(l.rows, vec![-1, 3, 2], "the group with the newest first");
        l.handle("expand", &[1.into()]).unwrap();
        assert_eq!(l.rows, vec![-1, 3, 1, 2]);
        l.configure("grouped", &false.into()).unwrap();
        assert_eq!(l.rows, vec![3, 1, 2]);
    }

    #[test]
    fn the_keys_walk_rows_and_dismiss_a_whole_group() {
        let mut l = NotificationList::new();
        add(&mut l, 1, 7);
        add(&mut l, 2, 7);
        add(&mut l, 3, 8);
        assert_eq!(l.rows, vec![3, -7, 2]);
        key(&mut l, "Down");
        key(&mut l, "Down");
        assert_eq!(l.cursor, -7);
        let effects = key(&mut l, "Right");
        assert_eq!(
            effects.signals,
            vec![("group_toggled".into(), vec![7.into(), true.into()])]
        );
        let effects = key(&mut l, "Delete");
        let dismissed: Vec<_> = effects.signals.iter().map(|(_, a)| a[0].clone()).collect();
        assert_eq!(dismissed, vec![IpcValue::Integer(2), IpcValue::Integer(1)]);
        assert_eq!(
            (l.rows.clone(), l.cursor),
            (vec![3], 3),
            "the cursor stays near"
        );
        let effects = key(&mut l, "Return");
        assert_eq!(effects.signals, vec![("activated".into(), vec![3.into()])]);
    }

    #[test]
    fn clear_dismisses_every_one_and_remove_says_nothing() {
        let mut l = NotificationList::new();
        add(&mut l, 1, 1);
        add(&mut l, 2, 2);
        assert!(l.handle("remove", &[1.into()]).unwrap().signals.is_empty());
        let effects = l.handle("clear", &[]).unwrap();
        assert_eq!(
            effects.signals,
            vec![("dismissed".into(), vec![2.into(), "cleared".into()])]
        );
        assert_eq!(l.count(), 0);
        assert!(l.handle("add", &[0.into(), 1.into()]).is_err());
    }
}
