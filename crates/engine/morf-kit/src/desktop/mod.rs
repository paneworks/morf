//! The desktop shell's archetypes: a panel, a dock of applications, a
//! launcher, a workspace indicator, a tray item, a notification and a list
//! of them, an on-screen display, a quick-settings tile, a lock form, a
//! greeter, an on-screen keyboard, a window switcher and a backdrop. What
//! they share is here: hiding by the pointer, a countdown, stepping through
//! items and reading lists of them.

mod app_dock;
mod auth_form;
mod backdrop;
mod greeter;
mod keyboard;
mod launcher;
mod notification;
mod notification_list;
mod osd;
mod panel;
mod quick_tile;
mod tray_item;
mod window_switcher;
mod workspaces;

use morf_value::{IpcTable, IpcValue};

use crate::module::list;
use crate::value::{number, text};
use crate::{Archetype, Effects};

/// Every shell archetype, by name.
pub const ARCHETYPES: &[&str] = &[
    "Panel",
    "AppDock",
    "Launcher",
    "Workspaces",
    "TrayItem",
    "Notification",
    "NotificationList",
    "Osd",
    "QuickTile",
    "AuthForm",
    "Greeter",
    "Keyboard",
    "WindowSwitcher",
    "Backdrop",
];

/// A shell archetype by name, or `None` for one that is not.
pub(crate) fn make(archetype: &str) -> Option<Box<dyn Archetype>> {
    Some(match archetype {
        "Panel" => Box::new(panel::Panel::new()),
        "AppDock" => Box::new(app_dock::AppDock::new()),
        "Launcher" => Box::new(launcher::Launcher::new()),
        "Workspaces" => Box::new(workspaces::Workspaces::new()),
        "TrayItem" => Box::new(tray_item::TrayItem::new()),
        "Notification" => Box::new(notification::Notification::new()),
        "NotificationList" => Box::new(notification_list::NotificationList::new()),
        "Osd" => Box::new(osd::Osd::new()),
        "QuickTile" => Box::new(quick_tile::QuickTile::new()),
        "AuthForm" => Box::new(auth_form::AuthForm::new()),
        "Greeter" => Box::new(greeter::Greeter::new()),
        "Keyboard" => Box::new(keyboard::Keyboard::new()),
        "WindowSwitcher" => Box::new(window_switcher::WindowSwitcher::new()),
        "Backdrop" => Box::new(backdrop::Backdrop::new()),
        _ => return None,
    })
}

/// A shell archetype's slots, lowest first. `item`, `indicator`,
/// `result`, `header`, `user`, `dot`, `key`, `undo`, `section`, `group`
/// and `more` are builders: one item's look.
pub(crate) fn slots_of(archetype: &str) -> Option<&'static [&'static str]> {
    Some(match archetype {
        "Panel" => &["frame", "background", "separator", "handle", "content"],
        "AppDock" => &["background", "item", "indicator", "content"],
        "Launcher" => &[
            "background",
            "caption",
            "field",
            "filters",
            "highlight",
            "result",
            "empty",
            "content",
        ],
        "Workspaces" => &["background", "indicator", "item", "content"],
        "TrayItem" => &["background", "icon", "badge", "content"],
        "Notification" => &[
            "background",
            "urgency",
            "icon",
            "close",
            "progress",
            "content",
        ],
        "NotificationList" => &[
            "background",
            "header",
            "empty",
            "undo",
            "section",
            "group",
            "more",
            "content",
        ],
        "Osd" => &[
            "background",
            "icon",
            "track",
            "fill",
            "value_label",
            "content",
        ],
        "QuickTile" => &[
            "background",
            "indicator",
            "icon",
            "label",
            "detail",
            "content",
        ],
        "AuthForm" => &[
            "background",
            "field",
            "dot",
            "spinner",
            "error",
            "fingerprint",
            "content",
        ],
        "Greeter" => &["background", "user", "session", "content"],
        "Keyboard" => &["background", "key", "preview", "alternates", "content"],
        "WindowSwitcher" => &["background", "highlight", "item", "title", "content"],
        "Backdrop" => &["background", "image", "scrim", "content"],
        _ => return None,
    })
}

/// Records every field in `fields` as changed.
fn settle(effects: &mut Effects, fields: Vec<(String, IpcValue)>) {
    for (field, value) in fields {
        effects.set(&field, value);
    }
}

/// An index from 1 in an argument or a setting; 0 for none.
fn index(value: Option<&IpcValue>) -> usize {
    number(value).unwrap_or(0.0).max(0.0) as usize
}

/// A count in a setting: a number, or the length of a list.
fn count(value: &IpcValue) -> usize {
    match value {
        IpcValue::Table(t) => match t.as_ref() {
            IpcTable::List(items) => items.len(),
            IpcTable::Map(_) => 0,
        },
        other => index(Some(other)),
    }
}

/// The indices a list setting holds (from 1), in order; nothing for nil.
fn indices(value: &IpcValue) -> Vec<usize> {
    let IpcValue::Table(t) = value else {
        return Vec::new();
    };
    let IpcTable::List(items) = t.as_ref() else {
        return Vec::new();
    };
    items
        .iter()
        .map(|v| index(Some(v)))
        .filter(|i| *i > 0)
        .collect()
}

/// A list of indices as a value.
fn index_list(items: &[usize]) -> IpcValue {
    list(items.iter().map(|i| IpcValue::Integer(*i as i64)).collect())
}

/// `current` moved `step` through `count` items from 1, going round with
/// `wrap` or held at the ends; 0 when there are none.
fn stepped(current: usize, count: usize, step: i64, wrap: bool) -> usize {
    if count == 0 {
        return 0;
    }
    let count = count as i64;
    let from = if current == 0 {
        if step > 0 { 0 } else { count + 1 }
    } else {
        current as i64
    };
    let to = from + step;
    let to = if wrap {
        (to - 1).rem_euclid(count) + 1
    } else {
        to.clamp(1, count)
    };
    to as usize
}

/// The step a key takes along an axis: -1, 1 or none. Right to left turns
/// Left and Right round.
fn along(name: &str, vertical: bool, mirrored: bool) -> Option<i64> {
    match (name, vertical) {
        ("Up", true) => Some(-1),
        ("Down", true) => Some(1),
        ("Left", false) => Some(if mirrored { 1 } else { -1 }),
        ("Right", false) => Some(if mirrored { -1 } else { 1 }),
        _ => None,
    }
}

/// The key's name and its modifiers, as `"key"` events carry them.
fn key_of(arguments: &[IpcValue]) -> (&str, &str) {
    (
        text(arguments.first()).unwrap_or(""),
        text(arguments.get(1)).unwrap_or(""),
    )
}

/// One of `allowed` in a setting, or `default` for nil.
fn choice(
    value: &IpcValue,
    allowed: &'static [&'static str],
    default: &'static str,
    what: &str,
) -> Result<&'static str, String> {
    match value {
        IpcValue::Nil => Ok(default),
        IpcValue::String(s) => allowed
            .iter()
            .find(|a| **a == s.as_str())
            .copied()
            .ok_or_else(|| format!("no {what} {s:?}")),
        other => Err(format!("{what} must be a name, not {other:?}")),
    }
}

/// The edges a bar stands along.
const EDGES: &[&str] = &["top", "bottom", "left", "right"];

/// Whether a bar along `edge` runs down the screen.
fn vertical_edge(edge: &str) -> bool {
    matches!(edge, "left" | "right")
}

/// A bar that may hide: shown while the pointer is on it, while something
/// of its own holds it open, or always when it does not hide; gone
/// `delay` ms after the last of those lets go.
#[derive(Clone, Debug, PartialEq)]
struct Reveal {
    autohide: bool,
    delay: f64,
    inside: bool,
    held: bool,
    revealed: bool,
    hide_in: f64,
    serial: i64,
}

impl Reveal {
    fn new() -> Self {
        Self {
            autohide: false,
            delay: 600.0,
            inside: false,
            held: false,
            revealed: true,
            hide_in: -1.0,
            serial: 0,
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("autohide".into(), self.autohide.into()),
            ("revealed".into(), self.revealed.into()),
            ("hide_in".into(), self.hide_in.into()),
            ("serial".into(), self.serial.into()),
        ]
    }

    /// Shows it or starts the countdown to hiding it, as what holds it says.
    fn update(&mut self, effects: &mut Effects) {
        if !self.autohide || self.inside || self.held {
            self.hide_in = -1.0;
            self.show(true, effects);
        } else if self.revealed && self.hide_in < 0.0 {
            if self.delay <= 0.0 {
                self.show(false, effects);
            } else {
                self.hide_in = self.delay;
                self.serial += 1;
            }
        }
    }

    fn show(&mut self, on: bool, effects: &mut Effects) {
        if self.revealed != on {
            self.revealed = on;
            effects.raise("revealed", vec![on.into()]);
        }
    }

    /// The pointer came onto it or left it.
    fn pointer(&mut self, inside: bool, effects: &mut Effects) {
        self.inside = inside;
        self.update(effects);
    }

    /// The pointer reached the screen's edge: it shows, and hides again
    /// unless the pointer comes onto it.
    fn touch(&mut self, effects: &mut Effects) {
        self.show(true, effects);
        self.hide_in = -1.0;
        self.update(effects);
    }

    fn hold(&mut self, on: bool, effects: &mut Effects) {
        self.held = on;
        self.update(effects);
    }

    fn set_autohide(&mut self, on: bool, effects: &mut Effects) {
        self.autohide = on;
        self.hide_in = -1.0;
        self.update(effects);
    }

    /// Time went by: it hides once its countdown ends.
    fn advance(&mut self, ms: f64, effects: &mut Effects) {
        if self.hide_in < 0.0 {
            return;
        }
        self.hide_in -= ms.max(0.0);
        if self.hide_in <= 0.0 {
            self.hide_in = -1.0;
            self.show(false, effects);
        }
    }
}

/// A timeout that runs while nothing holds it and starts again from the
/// whole once let go.
#[derive(Clone, Debug, PartialEq)]
struct Countdown {
    timeout: f64,
    elapsed: f64,
    running: bool,
    serial: i64,
}

impl Countdown {
    fn new(timeout: f64) -> Self {
        Self {
            timeout,
            elapsed: 0.0,
            running: false,
            serial: 0,
        }
    }

    fn start(&mut self) {
        self.running = true;
        self.elapsed = 0.0;
        self.serial += 1;
    }

    fn stop(&mut self) {
        self.running = false;
    }

    /// The ms left, -1 while it is held, stopped or has no timeout.
    fn remaining(&self, held: bool) -> f64 {
        if self.running && !held && self.timeout > 0.0 {
            (self.timeout - self.elapsed).max(0.0)
        } else {
            -1.0
        }
    }

    /// Time went by; whether the timeout ran out now.
    fn advance(&mut self, ms: f64, held: bool) -> bool {
        if !self.running || held || self.timeout <= 0.0 {
            return false;
        }
        self.elapsed += ms.max(0.0);
        if self.elapsed >= self.timeout {
            self.running = false;
            return true;
        }
        false
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stepping_wraps_or_holds_at_the_ends() {
        assert_eq!(stepped(3, 3, 1, true), 1);
        assert_eq!(stepped(3, 3, 1, false), 3);
        assert_eq!(stepped(1, 3, -1, true), 3);
        assert_eq!(stepped(0, 3, 1, false), 1);
        assert_eq!(stepped(0, 3, -1, false), 3);
        assert_eq!(stepped(2, 0, 1, true), 0);
    }

    #[test]
    fn a_bar_hides_after_the_pointer_leaves_unless_held() {
        let mut r = Reveal::new();
        let mut effects = Effects::default();
        r.set_autohide(true, &mut effects);
        assert_eq!(r.hide_in, 600.0);
        r.advance(600.0, &mut effects);
        assert!(!r.revealed);
        assert_eq!(
            effects.signals,
            vec![("revealed".into(), vec![false.into()])]
        );
        r.touch(&mut effects);
        assert!(
            r.revealed && r.hide_in > 0.0,
            "the edge shows it for a while"
        );
        r.pointer(true, &mut effects);
        assert_eq!(r.hide_in, -1.0);
        r.hold(true, &mut effects);
        r.pointer(false, &mut effects);
        r.advance(5000.0, &mut effects);
        assert!(r.revealed, "a popup of its own holds it");
        r.hold(false, &mut effects);
        r.advance(600.0, &mut effects);
        assert!(!r.revealed);
    }

    #[test]
    fn a_countdown_waits_while_held_and_starts_again() {
        let mut c = Countdown::new(1000.0);
        c.start();
        assert!(!c.advance(600.0, false));
        assert_eq!(c.remaining(true), -1.0);
        assert!(!c.advance(5000.0, true));
        assert_eq!(c.remaining(false), 400.0);
        assert!(c.advance(400.0, false));
        assert_eq!(c.remaining(false), -1.0);
    }
}
