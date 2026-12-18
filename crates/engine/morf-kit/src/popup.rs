//! `Popup`: what floats over a surface in its overlay layer -- menus,
//! tooltips, dialogs, toasts, sheets, and a shell's drawers.
//!
//! The engine's overlay layer does the floating: the stack, placement,
//! Escape, a press outside, the scrim, focus in and back. The archetype
//! keeps whether it is open and its policy, and says what opening and
//! closing do.
//!
//! Settings: `modal`, `dim`, `close_policy` (`"escape"`, `"outside"`,
//! both joined by `+`, or `"none"`), `placement` (as the overlay's:
//! `"bottom-start"`, `"center"`, ...), `focus_on_open`, `restore_focus`,
//! `presentation` (AdwDialogPresentationMode: `"floating"`,
//! `"bottom_sheet"`, or `"auto"`: a sheet while the window is at most
//! 450sp wide or 360sp tall, as `adw-dialog.c`), `can_close`.
//!
//! State: `open`, `modal`, `dim`, `escape` and `outside` (the policy,
//! split), `placement`, `focus_on_open`, `presented` (`"floating"` or
//! `"bottom_sheet"`), `can_close`.
//!
//! Events: `"open"`, `"close"` (reason: `"escape"`, `"outside"`,
//! `"closed"`, `"gone"`), `"key"`, `"resize"` (the window's width,
//! height, text scale), `"request_close"` (handled when it may close).
//! Signals: `opened`, `closed` (reason), `close_attempt`.

use morf_value::IpcValue;

use crate::breakpoint::Condition;
use crate::control::ControlState;
use crate::value::{expect_boolean, number, text};

const SHEET_WHEN: &str = "max-width: 450sp or max-height: 360sp";
use crate::{Archetype, Effects};

pub(crate) struct Popup {
    pub(crate) base: ControlState,
    open: bool,
    modal: bool,
    dim: bool,
    escape: bool,
    outside: bool,
    placement: String,
    focus_on_open: bool,
    restore_focus: bool,
    presentation: String,
    window: Option<(f64, f64, f64)>,
    can_close: bool,
}

impl Popup {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            open: false,
            modal: false,
            dim: false,
            escape: true,
            outside: true,
            placement: "bottom-start".into(),
            focus_on_open: true,
            restore_focus: true,
            presentation: "floating".into(),
            window: None,
            can_close: true,
        }
    }

    /// How it shows: as asked, or for `"auto"` by the window's size.
    fn presented(&self) -> &'static str {
        match self.presentation.as_str() {
            "bottom_sheet" => "bottom_sheet",
            "auto" => match (self.window, Condition::parse(SHEET_WHEN)) {
                (Some((w, h, scale)), Ok(c)) if c.matches(w, h, scale) => "bottom_sheet",
                _ => "floating",
            },
            _ => "floating",
        }
    }
}

impl Archetype for Popup {
    fn name(&self) -> &'static str {
        "Popup"
    }

    fn base(&self) -> Option<&ControlState> {
        Some(&self.base)
    }

    fn accessible_states(&self, _role: &str) -> Vec<(&'static str, IpcValue)> {
        vec![
            ("disabled", (!self.base.enabled).into()),
            ("modal", self.modal.into()),
        ]
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.extend([
            ("open".into(), self.open.into()),
            ("modal".into(), self.modal.into()),
            ("dim".into(), self.dim.into()),
            ("escape".into(), self.escape.into()),
            ("outside".into(), self.outside.into()),
            ("placement".into(), self.placement.clone().into()),
            ("focus_on_open".into(), self.focus_on_open.into()),
            ("restore_focus".into(), self.restore_focus.into()),
            ("presented".into(), self.presented().into()),
            ("can_close".into(), self.can_close.into()),
        ]);
        fields
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let mut effects = Effects::default();
        match event {
            "open" if !self.open => {
                self.open = true;
                effects.set("open", true);
                effects.raise("opened", Vec::new());
            }
            "close" if self.open => {
                self.open = false;
                effects.set("open", false);
                let reason = text(arguments.first()).unwrap_or("closed").to_owned();
                effects.raise("closed", vec![reason.into()]);
            }
            "resize" => {
                let n = |i: usize| number(arguments.get(i));
                self.window = Some((
                    n(0).unwrap_or(0.0),
                    n(1).unwrap_or(0.0),
                    n(2).unwrap_or(1.0),
                ));
                effects.set("presented", self.presented());
            }
            "request_close" => {
                effects.handled = self.can_close;
                if !self.can_close {
                    effects.raise("close_attempt", Vec::new());
                }
            }
            "open" | "close" | "clicked" | "key" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Popup has no event `{event}`"));
            }
        }
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        let mut effects = Effects::default();
        let flag = || expect_boolean(Some(value), field);
        match field {
            "modal" => self.modal = flag()?,
            "dim" => self.dim = flag()?,
            "focus_on_open" => self.focus_on_open = flag()?,
            "restore_focus" => self.restore_focus = flag()?,
            "can_close" => self.can_close = flag()?,
            "presentation" => {
                let mode = text(Some(value)).unwrap_or("auto");
                if !matches!(mode, "auto" | "floating" | "bottom_sheet") {
                    return Err("presentation is auto, floating or bottom_sheet".into());
                }
                self.presentation = mode.into();
            }
            "placement" => {
                self.placement = text(Some(value))
                    .ok_or("placement must be a name")?
                    .to_owned()
            }
            "close_policy" => {
                let policy = text(Some(value)).ok_or("close_policy must be a name")?;
                self.escape = policy.split('+').any(|p| p == "escape");
                self.outside = policy
                    .split('+')
                    .any(|p| p == "outside" || p == "outside_press");
                if !(self.escape || self.outside || policy == "none") {
                    return Err("close_policy is escape, outside, escape+outside or none".into());
                }
                effects.set("escape", self.escape);
                effects.set("outside", self.outside);
                return Ok(effects);
            }
            "open" => {
                let on = flag()?;
                return self.handle(if on { "open" } else { "close" }, &["closed".into()]);
            }
            _ => return Err(format!("Popup has no setting `{field}`")),
        }
        for (f, v) in self.state() {
            if matches!(
                f.as_str(),
                "modal"
                    | "dim"
                    | "placement"
                    | "focus_on_open"
                    | "restore_focus"
                    | "presented"
                    | "can_close"
            ) {
                effects.set(&f, v);
            }
        }
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn opens_once_and_closes_with_its_reason() {
        let mut popup = Popup::new();
        assert_eq!(popup.handle("open", &[]).unwrap().signals[0].0, "opened");
        assert!(popup.handle("open", &[]).unwrap().signals.is_empty());
        let effects = popup.handle("close", &["escape".into()]).unwrap();
        assert_eq!(effects.signals[0], ("closed".into(), vec!["escape".into()]));
    }

    #[test]
    fn the_policy_splits_into_escape_and_outside() {
        let mut popup = Popup::new();
        popup.configure("close_policy", &"escape".into()).unwrap();
        assert!(popup.escape && !popup.outside);
        popup.configure("close_policy", &"none".into()).unwrap();
        assert!(!popup.escape && !popup.outside);
        assert!(
            popup
                .configure("close_policy", &"sometimes".into())
                .is_err()
        );
    }

    #[test]
    fn auto_presents_a_bottom_sheet_on_a_small_window() {
        let mut popup = Popup::new();
        popup.configure("presentation", &"auto".into()).unwrap();
        assert_eq!(popup.presented(), "floating", "unsized");
        popup
            .handle("resize", &[800.0.into(), 600.0.into(), 1.0.into()])
            .unwrap();
        assert_eq!(popup.presented(), "floating");
        popup
            .handle("resize", &[440.0.into(), 600.0.into(), 1.0.into()])
            .unwrap();
        assert_eq!(popup.presented(), "bottom_sheet", "narrow");
        popup
            .handle("resize", &[800.0.into(), 350.0.into(), 1.0.into()])
            .unwrap();
        assert_eq!(popup.presented(), "bottom_sheet", "short");
        popup
            .handle("resize", &[600.0.into(), 600.0.into(), 1.5.into()])
            .unwrap();
        assert_eq!(popup.presented(), "bottom_sheet", "large text counts in sp");
        popup.configure("presentation", &"floating".into()).unwrap();
        assert_eq!(popup.presented(), "floating");
        assert!(popup.configure("presentation", &"sideways".into()).is_err());
    }

    #[test]
    fn a_dialog_that_cannot_close_says_it_was_tried() {
        let mut popup = Popup::new();
        assert!(popup.handle("request_close", &[]).unwrap().handled);
        popup.configure("can_close", &false.into()).unwrap();
        let effects = popup.handle("request_close", &[]).unwrap();
        assert!(!effects.handled);
        assert_eq!(effects.signals[0].0, "close_attempt");
    }
}
