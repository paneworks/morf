//! `Tabs`: AdwTabView's page model. Pinned pages come first and a page
//! moves only within its part; closing asks first (`close_page`) and goes
//! on when told (`close_finish`); a closed or detached selected page
//! leaves its parent selected, else the next page, else the one before.
//!
//! Settings: `shortcuts` (AdwTabViewShortcuts by name: `control_tab`,
//! `control_shift_tab`, `control_page_up`, `control_page_down`,
//! `control_home`, `control_end`, `control_shift_page_up`,
//! `control_shift_page_down`, `control_shift_home`, `control_shift_end`,
//! `alt_digits`, `alt_zero`; or `"all"`, `"none"`), `confirm_close`
//! (whether `close_page` waits for an answer; without, a page closes unless
//! pinned).
//!
//! State: `pages` (keys in order), `n_pages`, `n_pinned_pages`,
//! `selected` (from 1; 0 for none), `selected_key`, `attention` (how many
//! need it), `closing` (keys asked about), `shortcuts`.
//!
//! Events: the base's, `"append"`, `"prepend"` (key, pinned, parent),
//! `"insert"` (key, position from 1, pinned, parent), `"select"` (index),
//! `"select_key"`, `"pin"` (key, bool), `"attention"` (key, bool),
//! `"reorder"` (key, position), `"reorder_forward"`, `"reorder_backward"`,
//! `"reorder_first"`, `"reorder_last"` (key), `"close"`, `"close_other"`,
//! `"close_before"`, `"close_after"` (key), `"close_finish"` (key,
//! confirm), `"detach"` (key), `"key"`. Signals: `close_page` (key),
//! `closed` (key), `detached` (key), `attached` (key, position),
//! `reordered` (key, position), `selected` (key).

use std::sync::Arc;

use morf_value::{IpcTable, IpcValue};

use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

const SHORTCUTS: [&str; 12] = [
    "control_tab",
    "control_shift_tab",
    "control_page_up",
    "control_page_down",
    "control_home",
    "control_end",
    "control_shift_page_up",
    "control_shift_page_down",
    "control_shift_home",
    "control_shift_end",
    "alt_digits",
    "alt_zero",
];

#[derive(Clone, Debug)]
struct Page {
    key: String,
    pinned: bool,
    attention: bool,
    parent: Option<String>,
}

pub(crate) struct Tabs {
    base: ControlState,
    pages: Vec<Page>,
    selected: Option<usize>,
    closing: Vec<String>,
    confirm_close: bool,
    shortcuts: u32,
}

fn list(items: impl Iterator<Item = String>) -> IpcValue {
    IpcValue::Table(Arc::new(IpcTable::List(
        items.map(IpcValue::from).collect(),
    )))
}

impl Tabs {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            pages: Vec::new(),
            selected: None,
            closing: Vec::new(),
            confirm_close: false,
            shortcuts: (1 << SHORTCUTS.len()) - 1,
        }
    }

    fn n_pinned(&self) -> usize {
        self.pages.iter().take_while(|p| p.pinned).count()
    }

    fn at(&self, key: &str) -> Option<usize> {
        self.pages.iter().position(|p| p.key == key)
    }

    /// The positions a page may stand at: its part of the strip.
    fn part(&self, pinned: bool) -> (usize, usize) {
        let n = self.n_pinned();
        if pinned {
            (0, n)
        } else {
            (n, self.pages.len())
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let selected = self.selected.and_then(|i| self.pages.get(i));
        let shortcuts = SHORTCUTS
            .iter()
            .enumerate()
            .filter(|(i, _)| self.shortcuts & (1 << i) != 0)
            .map(|(_, n)| n.to_string());
        vec![
            (
                "pages".into(),
                list(self.pages.iter().map(|p| p.key.clone())),
            ),
            ("n_pages".into(), (self.pages.len() as i64).into()),
            ("n_pinned_pages".into(), (self.n_pinned() as i64).into()),
            (
                "selected".into(),
                self.selected.map_or(0, |i| i as i64 + 1).into(),
            ),
            (
                "selected_key".into(),
                selected.map_or("", |p| p.key.as_str()).into(),
            ),
            (
                "attention".into(),
                (self.pages.iter().filter(|p| p.attention).count() as i64).into(),
            ),
            ("closing".into(), list(self.closing.iter().cloned())),
            ("shortcuts".into(), list(shortcuts)),
        ]
    }

    fn select(&mut self, index: usize, effects: &mut Effects) -> bool {
        if index >= self.pages.len() {
            return false;
        }
        if self.selected != Some(index) {
            self.selected = Some(index);
            effects.raise("selected", vec![self.pages[index].key.as_str().into()]);
        }
        true
    }

    fn add(
        &mut self,
        key: String,
        position: Option<usize>,
        pinned: bool,
        parent: Option<String>,
        effects: &mut Effects,
    ) {
        if key.is_empty() || self.at(&key).is_some() {
            return;
        }
        let (lo, hi) = self.part(pinned);
        let at = position.unwrap_or(hi).clamp(lo, hi);
        let kept = self.selected.map(|i| self.pages[i].key.clone());
        self.pages.insert(
            at,
            Page {
                key: key.clone(),
                pinned,
                attention: false,
                parent,
            },
        );
        self.selected = kept.and_then(|k| self.at(&k));
        effects.raise("attached", vec![key.into(), (at as i64 + 1).into()]);
        if self.selected.is_none() {
            self.select(at, effects);
        }
    }

    /// Takes a page out; a selected one leaves its parent, the next or the
    /// one before selected.
    fn take(&mut self, key: &str, effects: &mut Effects) -> Option<Page> {
        let at = self.at(key)?;
        let was_selected = self.selected == Some(at);
        let kept = self.selected.map(|i| self.pages[i].key.clone());
        let page = self.pages.remove(at);
        self.closing.retain(|k| k != key);
        self.selected = kept.and_then(|k| self.at(&k));
        if was_selected && !self.pages.is_empty() {
            let parent = page.parent.as_deref().and_then(|p| self.at(p));
            let next = parent.unwrap_or(if at < self.pages.len() { at } else { at - 1 });
            self.select(next, effects);
        }
        Some(page)
    }

    fn move_to(&mut self, key: &str, position: usize, effects: &mut Effects) -> bool {
        let Some(from) = self.at(key) else {
            return false;
        };
        let (lo, hi) = self.part(self.pages[from].pinned);
        let to = position.clamp(lo, hi.saturating_sub(1).max(lo));
        if to == from {
            return false;
        }
        let kept = self.selected.map(|i| self.pages[i].key.clone());
        let page = self.pages.remove(from);
        self.pages.insert(to, page);
        self.selected = kept.and_then(|k| self.at(&k));
        effects.raise("reordered", vec![key.into(), (to as i64 + 1).into()]);
        true
    }

    fn pin(&mut self, key: &str, on: bool, effects: &mut Effects) {
        let Some(at) = self.at(key) else { return };
        if self.pages[at].pinned == on {
            return;
        }
        let kept = self.selected.map(|i| self.pages[i].key.clone());
        let mut page = self.pages.remove(at);
        page.pinned = on;
        let to = self.n_pinned();
        self.pages.insert(to, page);
        self.selected = kept.and_then(|k| self.at(&k));
        effects.raise("reordered", vec![key.into(), (to as i64 + 1).into()]);
    }

    fn close(&mut self, key: &str, effects: &mut Effects) {
        let Some(at) = self.at(key) else { return };
        if self.closing.iter().any(|k| k == key) {
            return;
        }
        self.closing.push(key.to_owned());
        effects.raise("close_page", vec![key.into()]);
        if !self.confirm_close {
            let confirm = !self.pages[at].pinned;
            self.finish(key, confirm, effects);
        }
    }

    fn finish(&mut self, key: &str, confirm: bool, effects: &mut Effects) {
        if !self.closing.iter().any(|k| k == key) {
            return;
        }
        if confirm {
            if self.take(key, effects).is_some() {
                effects.raise("closed", vec![key.into()]);
            }
        } else {
            self.closing.retain(|k| k != key);
        }
    }

    fn close_many(&mut self, key: &str, which: &str, effects: &mut Effects) {
        let Some(at) = self.at(key) else { return };
        let keys: Vec<String> = self
            .pages
            .iter()
            .enumerate()
            .filter(|(i, _)| match which {
                "close_before" => *i < at,
                "close_after" => *i > at,
                _ => *i != at,
            })
            .map(|(_, p)| p.key.clone())
            .collect();
        for k in keys {
            self.close(&k, effects);
        }
    }

    fn allowed(&self, name: &str) -> bool {
        SHORTCUTS
            .iter()
            .position(|n| *n == name)
            .is_some_and(|i| self.shortcuts & (1 << i) != 0)
    }

    fn shortcut(&mut self, name: &str, modifiers: &str, effects: &mut Effects) -> bool {
        let (ctrl, shift, alt) = (
            modifiers.contains("ctrl"),
            modifiers.contains("shift"),
            modifiers.contains("alt"),
        );
        let Some(at) = self.selected else {
            return false;
        };
        let n = self.pages.len();
        let key = self.pages[at].key.clone();
        let wanted = match (name, ctrl, shift, alt) {
            ("Tab", true, false, false) => "control_tab",
            ("Tab" | "ISO_Left_Tab", true, true, false) => "control_shift_tab",
            ("Page_Up", true, false, false) => "control_page_up",
            ("Page_Down", true, false, false) => "control_page_down",
            ("Home", true, false, false) => "control_home",
            ("End", true, false, false) => "control_end",
            ("Page_Up", true, true, false) => "control_shift_page_up",
            ("Page_Down", true, true, false) => "control_shift_page_down",
            ("Home", true, true, false) => "control_shift_home",
            ("End", true, true, false) => "control_shift_end",
            ("0", false, false, true) => "alt_zero",
            (d, false, false, true) if d.len() == 1 && d.as_bytes()[0].is_ascii_digit() => {
                "alt_digits"
            }
            _ => return false,
        };
        if !self.allowed(wanted) {
            return false;
        }
        match wanted {
            "control_tab" => self.select((at + 1) % n, effects),
            "control_shift_tab" => self.select((at + n - 1) % n, effects),
            "control_page_up" => at > 0 && self.select(at - 1, effects),
            "control_page_down" => self.select(at + 1, effects),
            "control_home" => self.select(0, effects),
            "control_end" => self.select(n - 1, effects),
            "control_shift_page_up" => at > 0 && self.move_to(&key, at - 1, effects),
            "control_shift_page_down" => self.move_to(&key, at + 1, effects),
            "control_shift_home" => self.move_to(&key, 0, effects),
            "control_shift_end" => self.move_to(&key, n, effects),
            "alt_zero" => self.select(9, effects),
            _ => self.select(name.parse::<usize>().unwrap_or(1) - 1, effects),
        }
    }
}

fn shortcuts_of(value: &IpcValue) -> Result<u32, String> {
    match text(Some(value)) {
        Some("all") => return Ok((1 << SHORTCUTS.len()) - 1),
        Some("none") => return Ok(0),
        _ => {}
    }
    let IpcValue::Table(t) = value else {
        return Err("shortcuts are a list of names".into());
    };
    let IpcTable::List(items) = t.as_ref() else {
        return Ok(0);
    };
    let mut mask = 0;
    for item in items {
        let name = text(Some(item)).unwrap_or("");
        let at = SHORTCUTS
            .iter()
            .position(|n| *n == name)
            .ok_or_else(|| format!("no tab view shortcut {name:?}"))?;
        mask |= 1 << at;
    }
    Ok(mask)
}

impl Archetype for Tabs {
    fn name(&self) -> &'static str {
        "Tabs"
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
        let flag = |i: usize| boolean(arguments.get(i)).unwrap_or(false);
        let parent = |i: usize| {
            text(arguments.get(i))
                .filter(|p| !p.is_empty())
                .map(str::to_owned)
        };
        let position = |i: usize| number(arguments.get(i)).map(|p| (p.max(1.0) as usize) - 1);
        match event {
            "append" => self.add(key, None, flag(1), parent(2), &mut effects),
            "prepend" => self.add(key, Some(0), flag(1), parent(2), &mut effects),
            "insert" => self.add(key, position(1), flag(2), parent(3), &mut effects),
            "select" => {
                effects.handled = position(0).is_some_and(|i| self.select(i, &mut effects));
            }
            "select_key" => {
                effects.handled = self.at(&key).is_some_and(|i| self.select(i, &mut effects))
            }
            "pin" => self.pin(&key, flag(1), &mut effects),
            "attention" => {
                if let Some(i) = self.at(&key) {
                    self.pages[i].attention = flag(1);
                }
            }
            "reorder" => {
                effects.handled = self.move_to(&key, position(1).unwrap_or(0), &mut effects)
            }
            "reorder_forward" | "reorder_backward" | "reorder_first" | "reorder_last" => {
                let at = self.at(&key).unwrap_or(0);
                let to = match event {
                    "reorder_forward" => at + 1,
                    "reorder_backward" => at.saturating_sub(1),
                    "reorder_first" => 0,
                    _ => self.pages.len(),
                };
                effects.handled = self.move_to(&key, to, &mut effects);
            }
            "close" => self.close(&key, &mut effects),
            "close_other" | "close_before" | "close_after" => {
                self.close_many(&key, event, &mut effects)
            }
            "close_finish" => self.finish(&key, flag(1), &mut effects),
            "detach" => {
                if self.take(&key, &mut effects).is_some() {
                    effects.raise("detached", vec![key.into()]);
                }
            }
            "key" if self.base.enabled => {
                let modifiers = text(arguments.get(1)).unwrap_or("").to_owned();
                effects.handled = self.shortcut(&key, &modifiers, &mut effects);
            }
            "key" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Tabs has no event `{event}`"));
            }
        }
        for (field, value) in self.fields() {
            effects.set(&field, value);
        }
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        match field {
            "shortcuts" => self.shortcuts = shortcuts_of(value)?,
            "confirm_close" => self.confirm_close = boolean(Some(value)).unwrap_or(false),
            _ => return Err(format!("Tabs has no setting `{field}`")),
        }
        let mut effects = Effects::default();
        for (field, value) in self.fields() {
            effects.set(&field, value);
        }
        Ok(effects)
    }
}

#[cfg(test)]
#[path = "tabs_tests.rs"]
mod tests;
