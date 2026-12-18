//! `Navigation`: pages that change with transitions -- a navigation view's
//! push and pop, a view stack, a carousel, a wizard.
//!
//! Settings: `mode` (`"stack"`, `"switcher"`, `"carousel"`, `"wizard"`),
//! `pages` (the page names, for a switcher, carousel or wizard), `current`
//! (a page name: the root of a stack, the shown one otherwise), `wrap`,
//! `records` (by page: `title`, `can_pop`, `visible`), `next_page`
//! (whether `get_next_page` is answered).
//!
//! State: `current`, `previous` (the page under it in a stack), `depth`
//! (how deep a stack is), `stack` (its pages, root first), `can_pop` (a
//! person may go back), `title`, `previous_title`, `can_go_back`,
//! `can_go_forward`, `direction` (1 forward, -1 back: which way the last
//! change went, for a skin's transition).
//!
//! Events: the base's, `"push"` (page), `"pop"`, `"back"` (a pop a person
//! asked for: refused when the page cannot pop), `"pop_to"` (page),
//! `"replace"` (pages), `"forward"`, `"go"` (page), `"next"`, `"previous"`,
//! `"key"` (Escape, Alt+Left and the back key go back; Alt+Right and the
//! forward key ask for the next page; Ctrl+Tab and Ctrl+Shift+Tab cycle a
//! switcher; the arrows walk a carousel). Signals: `pushed` (page),
//! `popped` (page), `replaced`, `get_next_page`, `current_changed` (page,
//! direction).

use std::collections::BTreeMap;
use std::sync::Arc;

use morf_value::{IpcTable, IpcValue};

use crate::control::ControlState;
use crate::value::{boolean, expect_boolean, text};
use crate::{Archetype, Effects};

pub(crate) struct Navigation {
    pub(crate) base: ControlState,
    mode: String,
    pages: Vec<String>,
    /// A stack's pages, root first; the shown page of the others.
    history: Vec<String>,
    wrap: bool,
    direction: i64,
    records: BTreeMap<String, Record>,
    next_page: bool,
}

/// A page's own fields: AdwNavigationPage's and AdwViewStackPage's.
#[derive(Clone, Debug, PartialEq)]
struct Record {
    title: String,
    can_pop: bool,
    visible: bool,
}

impl Default for Record {
    fn default() -> Self {
        Self {
            title: String::new(),
            can_pop: true,
            visible: true,
        }
    }
}

fn names(value: &IpcValue) -> Vec<String> {
    match value {
        IpcValue::Table(t) => match t.as_ref() {
            IpcTable::List(items) => items
                .iter()
                .filter_map(|v| text(Some(v)).map(str::to_owned))
                .collect(),
            _ => Vec::new(),
        },
        _ => Vec::new(),
    }
}

impl Navigation {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            mode: "stack".into(),
            pages: Vec::new(),
            history: Vec::new(),
            wrap: false,
            direction: 1,
            records: BTreeMap::new(),
            next_page: false,
        }
    }

    fn record(&self, page: &str) -> Record {
        self.records.get(page).cloned().unwrap_or_default()
    }

    fn title(&self, page: &str) -> String {
        let title = self.record(page).title;
        if title.is_empty() {
            page.to_owned()
        } else {
            title
        }
    }

    fn can_pop(&self) -> bool {
        self.mode == "stack" && self.history.len() > 1 && self.record(&self.current()).can_pop
    }

    /// A pop a person asked for: the back key, Escape, the back button.
    fn back(&mut self, effects: &mut Effects) -> bool {
        if self.mode == "stack" && !self.can_pop() {
            return false;
        }
        self.pop(effects)
    }

    fn pop_to(&mut self, page: &str, effects: &mut Effects) -> bool {
        let Some(at) = self.history.iter().position(|p| p == page) else {
            return false;
        };
        if at + 1 == self.history.len() {
            return false;
        }
        let gone: Vec<String> = self.history.drain(at + 1..).collect();
        self.direction = -1;
        self.fields_into(effects);
        for page in gone.into_iter().rev() {
            effects.raise("popped", vec![page.into()]);
        }
        effects.raise(
            "current_changed",
            vec![self.current().into(), IpcValue::Integer(-1)],
        );
        true
    }

    fn replace(&mut self, pages: Vec<String>, effects: &mut Effects) {
        let before = self.current();
        let mut stack: Vec<String> = Vec::new();
        for page in pages {
            if !stack.contains(&page) {
                stack.push(page);
            }
        }
        let back = stack
            .last()
            .is_some_and(|top| *top != before && self.history.contains(top));
        self.history = stack;
        self.direction = if back { -1 } else { 1 };
        self.fields_into(effects);
        effects.raise("replaced", Vec::new());
        if self.current() != before {
            effects.raise(
                "current_changed",
                vec![self.current().into(), self.direction.into()],
            );
        }
    }

    fn current(&self) -> String {
        self.history.last().cloned().unwrap_or_default()
    }

    fn fields_into(&self, effects: &mut Effects) {
        for (field, value) in self.nav_fields() {
            effects.set(&field, value);
        }
    }

    fn nav_fields(&self) -> Vec<(String, IpcValue)> {
        let index = self.pages.iter().position(|p| *p == self.current());
        let (back, forward) = match self.mode.as_str() {
            "stack" => (self.history.len() > 1, false),
            _ => (
                index.is_some_and(|i| i > 0) || (self.wrap && self.pages.len() > 1),
                index.is_some_and(|i| i + 1 < self.pages.len())
                    || (self.wrap && self.pages.len() > 1),
            ),
        };
        let previous = match self.mode.as_str() {
            "stack" if self.history.len() > 1 => self.history[self.history.len() - 2].clone(),
            _ => String::new(),
        };
        let stack = self
            .history
            .iter()
            .map(|p| IpcValue::from(p.as_str()))
            .collect();
        vec![
            ("current".into(), self.current().into()),
            ("previous".into(), previous.clone().into()),
            (
                "stack".into(),
                IpcValue::Table(Arc::new(IpcTable::List(stack))),
            ),
            ("can_pop".into(), self.can_pop().into()),
            ("title".into(), self.title(&self.current()).into()),
            (
                "previous_title".into(),
                if previous.is_empty() {
                    String::new()
                } else {
                    self.title(&previous)
                }
                .into(),
            ),
            ("depth".into(), (self.history.len() as i64).into()),
            ("can_go_back".into(), back.into()),
            ("can_go_forward".into(), forward.into()),
            ("direction".into(), self.direction.into()),
        ]
    }

    fn show(&mut self, page: String, direction: i64, effects: &mut Effects) {
        if page == self.current() {
            return;
        }
        self.direction = direction;
        if self.mode == "stack" {
            self.history.push(page.clone());
        } else {
            self.history = vec![page.clone()];
        }
        self.fields_into(effects);
        effects.raise("current_changed", vec![page.into(), direction.into()]);
    }

    fn step(&mut self, by: i64, effects: &mut Effects) -> bool {
        let count = self.pages.len() as i64;
        let Some(at) = self.pages.iter().position(|p| *p == self.current()) else {
            return false;
        };
        let mut next = at as i64;
        loop {
            next += by;
            if next < 0 || next >= count {
                if !self.wrap {
                    return false;
                }
                next = next.rem_euclid(count);
            }
            if next == at as i64 {
                return false;
            }
            if self.record(&self.pages[next as usize]).visible {
                break;
            }
        }
        let page = self.pages[next as usize].clone();
        self.show(page, by.signum(), effects);
        true
    }

    fn pop(&mut self, effects: &mut Effects) -> bool {
        if self.mode != "stack" {
            return self.step(-1, effects);
        }
        if self.history.len() <= 1 {
            return false;
        }
        let gone = self.history.pop().unwrap_or_default();
        self.direction = -1;
        self.fields_into(effects);
        effects.raise("popped", vec![gone.into()]);
        effects.raise(
            "current_changed",
            vec![self.current().into(), IpcValue::Integer(-1)],
        );
        true
    }
}

impl Archetype for Navigation {
    fn name(&self) -> &'static str {
        "Navigation"
    }

    fn base(&self) -> Option<&crate::ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.extend(self.nav_fields());
        fields
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let mut effects = Effects::default();
        match event {
            "push" => {
                let page = text(arguments.first())
                    .ok_or("push wants a page name")?
                    .to_owned();
                if self.mode == "stack" {
                    if page != self.current() {
                        self.direction = 1;
                        self.history.push(page.clone());
                        self.fields_into(&mut effects);
                        effects.raise("pushed", vec![page.clone().into()]);
                        effects.raise("current_changed", vec![page.into(), IpcValue::Integer(1)]);
                    }
                } else {
                    let forward = self.pages.iter().position(|p| *p == page)
                        >= self.pages.iter().position(|p| *p == self.current());
                    self.show(page, if forward { 1 } else { -1 }, &mut effects);
                }
            }
            "go" => {
                let page = text(arguments.first())
                    .ok_or("go wants a page name")?
                    .to_owned();
                if self.mode == "stack" {
                    // Back to a page already in the stack, or a new root.
                    if let Some(at) = self.history.iter().position(|p| *p == page) {
                        while self.history.len() > at + 1 {
                            self.pop(&mut effects);
                        }
                    } else {
                        self.history = vec![page.clone()];
                        self.direction = 1;
                        self.fields_into(&mut effects);
                        effects.raise("current_changed", vec![page.into(), IpcValue::Integer(1)]);
                    }
                } else {
                    let forward = self.pages.iter().position(|p| *p == page)
                        >= self.pages.iter().position(|p| *p == self.current());
                    self.show(page, if forward { 1 } else { -1 }, &mut effects);
                }
            }
            "pop" => {
                self.pop(&mut effects);
            }
            "back" => {
                effects.handled = self.back(&mut effects);
            }
            "pop_to" => {
                let page = text(arguments.first())
                    .ok_or("pop_to wants a page name")?
                    .to_owned();
                self.pop_to(&page, &mut effects);
            }
            "replace" if self.mode == "stack" => {
                let pages = arguments.first().map(names).unwrap_or_default();
                self.replace(pages, &mut effects);
            }
            "forward" if self.mode == "stack" && self.next_page => {
                effects.raise("get_next_page", Vec::new());
                effects.handled = true;
            }
            "next" => {
                self.step(1, &mut effects);
            }
            "previous" => {
                self.step(-1, &mut effects);
            }
            "key" if self.base.enabled => {
                let name = text(arguments.first()).unwrap_or("");
                let modifiers = text(arguments.get(1)).unwrap_or("");
                let alt = modifiers.contains("alt");
                let ctrl = modifiers.contains("ctrl");
                let (back_key, forward_key) = if self.base.mirrored {
                    ("Right", "Left")
                } else {
                    ("Left", "Right")
                };
                let asks = self.mode == "stack" && self.next_page;
                let handled = match name {
                    "XF86Back" => self.back(&mut effects),
                    n if n == back_key && alt => self.back(&mut effects),
                    "Escape" if self.mode == "stack" => self.back(&mut effects),
                    n if (n == forward_key && alt || n == "XF86Forward") && asks => {
                        effects.raise("get_next_page", Vec::new());
                        true
                    }
                    "Tab" | "ISO_Left_Tab" if ctrl && self.mode == "switcher" => {
                        let back = name == "ISO_Left_Tab" || modifiers.contains("shift");
                        self.step(if back { -1 } else { 1 }, &mut effects)
                    }
                    "Left" | "Right" if self.mode == "carousel" && !alt => {
                        let forward = (name == "Right") != self.base.mirrored;
                        self.step(if forward { 1 } else { -1 }, &mut effects)
                    }
                    _ => false,
                };
                effects.handled = handled;
            }
            "clicked" | "key" | "replace" | "forward" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Navigation has no event `{event}`"));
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
            "mode" => {
                let mode = text(Some(value)).unwrap_or("stack");
                if !matches!(mode, "stack" | "switcher" | "carousel" | "wizard") {
                    return Err("mode is stack, switcher, carousel or wizard".into());
                }
                self.mode = mode.into();
            }
            "pages" => {
                self.pages = names(value);
                if self.history.is_empty()
                    && let Some(first) = self.pages.first()
                {
                    self.history = vec![first.clone()];
                }
            }
            "current" => {
                let page = text(Some(value)).unwrap_or("").to_owned();
                let before = self.current();
                let had = !self.history.is_empty();
                // An empty stack takes the page as its root, "" included.
                if page != self.current() || self.history.is_empty() {
                    if self.mode == "stack" {
                        if let Some(at) = self.history.iter().position(|p| *p == page) {
                            self.history.truncate(at + 1);
                        } else {
                            self.history = vec![page];
                        }
                    } else {
                        self.history = vec![page];
                    }
                }
                // A binding that moves the page shows it, as `go` would.
                if had && self.current() != before {
                    let forward = self.pages.iter().position(|p| *p == self.current())
                        >= self.pages.iter().position(|p| *p == before);
                    self.direction = if forward { 1 } else { -1 };
                    self.fields_into(&mut effects);
                    effects.raise(
                        "current_changed",
                        vec![self.current().into(), self.direction.into()],
                    );
                }
            }
            "wrap" => self.wrap = expect_boolean(Some(value), field)?,
            "next_page" => self.next_page = expect_boolean(Some(value), field)?,
            "records" => {
                let IpcValue::Table(table) = value else {
                    return Err("records are a table of pages".into());
                };
                let pages = match table.as_ref() {
                    IpcTable::Map(pages) => pages.clone(),
                    IpcTable::List(items) if items.is_empty() => BTreeMap::new(),
                    IpcTable::List(_) => return Err("records are a table of pages".into()),
                };
                self.records = pages
                    .iter()
                    .map(|(page, fields)| {
                        let field = |k: &str| match fields {
                            IpcValue::Table(t) => match t.as_ref() {
                                IpcTable::Map(m) => m.get(k).cloned(),
                                _ => None,
                            },
                            _ => None,
                        };
                        let record = Record {
                            title: field("title")
                                .and_then(|v| text(Some(&v)).map(str::to_owned))
                                .unwrap_or_default(),
                            can_pop: field("can_pop")
                                .and_then(|v| boolean(Some(&v)))
                                .unwrap_or(true),
                            visible: field("visible")
                                .and_then(|v| boolean(Some(&v)))
                                .unwrap_or(true),
                        };
                        (page.clone(), record)
                    })
                    .collect();
            }
            _ => return Err(format!("Navigation has no setting `{field}`")),
        }
        self.fields_into(&mut effects);
        Ok(effects)
    }
}

#[cfg(test)]
#[path = "navigation_tests.rs"]
mod tests;
