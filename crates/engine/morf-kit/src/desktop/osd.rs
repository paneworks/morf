//! `Osd`: an on-screen display -- the volume, the brightness or another
//! level shown for a moment as it changes, then hidden; held while the
//! pointer is on it.
//!
//! Settings: `kind` (what it shows: `"volume"`, `"brightness"`,
//! `"microphone"`, ...), `level`, `maximum` (1, or more for a volume
//! past 100 %), `muted`, `timeout` (ms).
//!
//! State: `kind`, `level`, `maximum`, `fraction` (the level over the
//! maximum, 0 to 1), `over` (the level is past 1), `muted`, `visible`,
//! `remaining` (ms until it hides, -1 while held), `serial` (counts the
//! timeout's starts).
//!
//! Events: the base's, `"show"` (kind, level, muted: any left out stays),
//! `"hide"`, `"advance"` (ms). Signals: `shown`, `hidden`.

use morf_value::IpcValue;

use super::{Countdown, settle};
use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

pub(crate) struct Osd {
    base: ControlState,
    kind: String,
    level: f64,
    maximum: f64,
    muted: bool,
    visible: bool,
    clock: Countdown,
}

impl Osd {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            kind: "volume".into(),
            level: 0.0,
            maximum: 1.0,
            muted: false,
            visible: false,
            clock: Countdown::new(1500.0),
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("kind".into(), self.kind.as_str().into()),
            ("level".into(), self.level.into()),
            ("maximum".into(), self.maximum.into()),
            (
                "fraction".into(),
                (self.level / self.maximum).clamp(0.0, 1.0).into(),
            ),
            ("over".into(), (self.level > 1.0).into()),
            ("muted".into(), self.muted.into()),
            ("visible".into(), self.visible.into()),
            (
                "remaining".into(),
                self.clock.remaining(self.base.hovered).into(),
            ),
            ("serial".into(), self.clock.serial.into()),
        ]
    }

    fn hide(&mut self, effects: &mut Effects) {
        self.clock.stop();
        if self.visible {
            self.visible = false;
            effects.raise("hidden", Vec::new());
        }
    }
}

impl Archetype for Osd {
    fn name(&self) -> &'static str {
        "Osd"
    }

    fn base(&self) -> Option<&ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.extend(self.fields());
        fields
    }

    fn accessible_states(&self, _role: &str) -> Vec<(&'static str, IpcValue)> {
        vec![
            ("disabled", (!self.base.enabled).into()),
            ("value", self.level.into()),
            ("minimum", 0.0.into()),
            ("maximum", self.maximum.into()),
        ]
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let mut effects = Effects::default();
        match event {
            "show" => {
                if let Some(kind) = text(arguments.first()) {
                    self.kind = kind.to_owned();
                }
                if let Some(level) = number(arguments.get(1)) {
                    self.level = level.clamp(0.0, self.maximum);
                }
                if let Some(muted) = boolean(arguments.get(2)) {
                    self.muted = muted;
                }
                if !self.visible {
                    self.visible = true;
                    effects.raise("shown", Vec::new());
                }
                self.clock.start();
            }
            "hide" => self.hide(&mut effects),
            "advance" => {
                let ms = number(arguments.first()).unwrap_or(0.0);
                if self.clock.advance(ms, self.base.hovered) {
                    self.hide(&mut effects);
                }
            }
            "exited" => {
                effects = self.base.handle(event, arguments).unwrap_or_default();
                if self.visible {
                    self.clock.start();
                }
            }
            "clicked" | "key" => return Ok(effects),
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Osd has no event `{event}`"));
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
            "kind" => self.kind = text(Some(value)).unwrap_or("volume").to_owned(),
            "level" => self.level = number(Some(value)).unwrap_or(0.0).clamp(0.0, self.maximum),
            "maximum" => {
                self.maximum = number(Some(value)).unwrap_or(1.0).max(f64::EPSILON);
                self.level = self.level.min(self.maximum);
            }
            "muted" => self.muted = boolean(Some(value)).unwrap_or(false),
            "timeout" => self.clock.timeout = number(Some(value)).unwrap_or(1500.0).max(0.0),
            _ => return Err(format!("Osd has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn signals(effects: &Effects) -> Vec<&str> {
        effects.signals.iter().map(|(n, _)| n.as_str()).collect()
    }

    #[test]
    fn it_shows_a_level_then_hides() {
        let mut o = Osd::new();
        let effects = o
            .handle("show", &["brightness".into(), 0.4.into()])
            .unwrap();
        assert_eq!(signals(&effects), ["shown"]);
        assert!(effects.changed.contains(&("fraction".into(), 0.4.into())));
        o.handle("advance", &[1000.0.into()]).unwrap();
        let again = o.handle("show", &[IpcValue::Nil, 0.5.into()]).unwrap();
        assert!(
            again.signals.is_empty(),
            "shown already: the timeout starts again"
        );
        assert_eq!(o.kind, "brightness");
        assert!(
            o.handle("advance", &[1000.0.into()])
                .unwrap()
                .signals
                .is_empty()
        );
        assert_eq!(
            signals(&o.handle("advance", &[500.0.into()]).unwrap()),
            ["hidden"]
        );
    }

    #[test]
    fn a_volume_may_go_past_full() {
        let mut o = Osd::new();
        o.configure("maximum", &2.0.into()).unwrap();
        let effects = o
            .handle("show", &["volume".into(), 1.5.into(), true.into()])
            .unwrap();
        assert!(effects.changed.contains(&("over".into(), true.into())));
        assert!(effects.changed.contains(&("fraction".into(), 0.75.into())));
        assert!(o.muted);
    }
}
