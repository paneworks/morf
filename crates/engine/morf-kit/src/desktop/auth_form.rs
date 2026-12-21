//! `AuthForm`: a lock screen's or a polkit agent's password form -- a
//! submit that waits for its answer, a shake and a message when refused, a
//! lockout after too many tries, and a fingerprint reader's state beside
//! the field. The password stays in the field: the form hears only its
//! length.
//!
//! Settings: `fingerprint` (a reader is there), `max_attempts` (0: no
//! limit), `lockout` (ms locked after the last attempt).
//!
//! State: `phase` (`"idle"`, `"pending"`, `"failed"`, `"locked"`,
//! `"accepted"`), `attempts`, `shake` (counts refusals: a skin shakes the
//! field when it changes), `error` (the last refusal's message),
//! `fingerprint`, `finger` (`"idle"`, `"scanning"`, `"no_match"`,
//! `"matched"`), `max_attempts`, `remaining` (ms of lockout left, -1 for
//! none), `serial` (counts lockouts), `length` (the password's length,
//! as `"edited"` last said it).
//!
//! Events: the base's, `"submit"` (the password's length: an empty one
//! shakes), `"result"` (accepted, message), `"asked"` (another question
//! after a wait or a verdict: idle again, nothing refused), `"finger"`
//! (its state), `"edited"` (the field changed: a refusal's message
//! goes), `"advance"` (ms), `"key"` (Return submits, Escape clears).
//! Signals: `submitted`, `accepted`, `rejected` (message), `locked`
//! (ms), `ready` (a lockout ended), `cleared`.

use morf_value::IpcValue;

use super::{Countdown, choice, key_of, settle};
use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

const FINGER: &[&str] = &["idle", "scanning", "no_match", "matched"];

pub(crate) struct AuthForm {
    base: ControlState,
    phase: &'static str,
    attempts: i64,
    shake: i64,
    error: String,
    fingerprint: bool,
    finger: &'static str,
    max_attempts: i64,
    lockout: Countdown,
    length: usize,
}

impl AuthForm {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            phase: "idle",
            attempts: 0,
            shake: 0,
            error: String::new(),
            fingerprint: false,
            finger: "idle",
            max_attempts: 0,
            lockout: Countdown::new(30000.0),
            length: 0,
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("phase".into(), self.phase.into()),
            ("attempts".into(), self.attempts.into()),
            ("shake".into(), self.shake.into()),
            ("error".into(), self.error.as_str().into()),
            ("fingerprint".into(), self.fingerprint.into()),
            ("finger".into(), self.finger.into()),
            ("max_attempts".into(), self.max_attempts.into()),
            ("remaining".into(), self.lockout.remaining(false).into()),
            ("serial".into(), self.lockout.serial.into()),
            ("length".into(), (self.length as i64).into()),
        ]
    }

    fn busy(&self) -> bool {
        matches!(self.phase, "pending" | "locked" | "accepted")
    }

    fn submit(&mut self, length: usize, effects: &mut Effects) -> bool {
        if self.busy() || !self.base.enabled {
            return false;
        }
        if length == 0 {
            self.shake += 1;
            return true;
        }
        self.phase = "pending";
        self.error.clear();
        effects.raise("submitted", Vec::new());
        true
    }

    fn refuse(&mut self, message: &str, effects: &mut Effects) {
        self.attempts += 1;
        self.shake += 1;
        self.error = message.to_owned();
        effects.raise("rejected", vec![message.into()]);
        if self.max_attempts > 0 && self.attempts >= self.max_attempts {
            self.phase = "locked";
            self.lockout.start();
            effects.raise("locked", vec![self.lockout.timeout.into()]);
        } else {
            self.phase = "failed";
        }
    }

    fn accept(&mut self, effects: &mut Effects) {
        self.phase = "accepted";
        self.error.clear();
        effects.raise("accepted", Vec::new());
    }
}

impl Archetype for AuthForm {
    fn name(&self) -> &'static str {
        "AuthForm"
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
            "submit" => {
                let length = number(arguments.first()).unwrap_or(0.0).max(0.0) as usize;
                effects.handled = self.submit(length, &mut effects);
            }
            "asked" if matches!(self.phase, "pending" | "failed" | "accepted") => {
                self.phase = "idle";
                self.error.clear();
            }
            "result" if self.phase == "pending" => {
                if boolean(arguments.first()).unwrap_or(false) {
                    self.accept(&mut effects);
                } else {
                    let message = text(arguments.get(1)).unwrap_or("");
                    self.refuse(message, &mut effects);
                }
            }
            "finger" if self.fingerprint && !self.busy() => {
                self.finger = choice(
                    arguments.first().unwrap_or(&IpcValue::Nil),
                    FINGER,
                    "idle",
                    "finger state",
                )?;
                match self.finger {
                    "matched" => self.accept(&mut effects),
                    "no_match" => self.shake += 1,
                    _ => {}
                }
            }
            "edited" => {
                self.length = number(arguments.first()).unwrap_or(0.0).max(0.0) as usize;
                if self.phase == "failed" {
                    self.phase = "idle";
                    self.error.clear();
                }
            }
            "advance" => {
                let ms = number(arguments.first()).unwrap_or(0.0);
                if self.lockout.advance(ms, false) {
                    self.phase = "idle";
                    self.attempts = 0;
                    self.error.clear();
                    effects.raise("ready", Vec::new());
                }
            }
            "key" => {
                effects.handled = match key_of(arguments).0 {
                    "Return" | "KP_Enter" => self.submit(self.length, &mut effects),
                    "Escape" if !self.busy() => {
                        self.length = 0;
                        self.error.clear();
                        self.phase = "idle";
                        effects.raise("cleared", Vec::new());
                        true
                    }
                    _ => false,
                };
            }
            "result" | "asked" | "finger" | "clicked" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("AuthForm has no event `{event}`"));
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
            "fingerprint" => self.fingerprint = boolean(Some(value)).unwrap_or(false),
            "max_attempts" => {
                self.max_attempts = number(Some(value)).unwrap_or(0.0).max(0.0) as i64
            }
            "lockout" => self.lockout.timeout = number(Some(value)).unwrap_or(30000.0).max(0.0),
            _ => return Err(format!("AuthForm has no setting `{field}`")),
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
    fn a_submit_waits_then_shakes_when_refused() {
        let mut a = AuthForm::new();
        a.handle("submit", &[0.into()]).unwrap();
        assert_eq!((a.phase, a.shake), ("idle", 1), "an empty one shakes");
        assert_eq!(
            signals(&a.handle("submit", &[6.into()]).unwrap()),
            ["submitted"]
        );
        assert!(
            !a.handle("submit", &[6.into()]).unwrap().handled,
            "one at a time"
        );
        let effects = a
            .handle("result", &[false.into(), "Wrong password".into()])
            .unwrap();
        assert_eq!(signals(&effects), ["rejected"]);
        assert_eq!(
            (a.phase, a.shake, a.error.as_str()),
            ("failed", 2, "Wrong password")
        );
        let effects = a.handle("edited", &[3.into()]).unwrap();
        assert_eq!((a.phase, a.error.as_str()), ("idle", ""));
        assert!(
            effects
                .changed
                .iter()
                .any(|(field, value)| field == "length" && matches!(value, IpcValue::Integer(3))),
            "the length is state"
        );
        a.handle("key", &["Return".into(), "".into()]).unwrap();
        let effects = a.handle("result", &[true.into()]).unwrap();
        assert_eq!(signals(&effects), ["accepted"]);
    }

    #[test]
    fn another_question_ends_the_wait_without_a_refusal() {
        let mut a = AuthForm::new();
        a.handle("submit", &[4.into()]).unwrap();
        let effects = a.handle("asked", &[]).unwrap();
        assert!(effects.signals.is_empty());
        assert_eq!((a.phase, a.shake, a.attempts), ("idle", 0, 0));
        a.handle("submit", &[4.into()]).unwrap();
        a.handle("result", &[true.into()]).unwrap();
        a.handle("asked", &[]).unwrap();
        assert_eq!(a.phase, "idle", "a verdict ends too");
        a.max_attempts = 1;
        a.handle("submit", &[4.into()]).unwrap();
        a.handle("result", &[false.into()]).unwrap();
        a.handle("asked", &[]).unwrap();
        assert_eq!(a.phase, "locked", "a lockout runs out");
    }

    #[test]
    fn too_many_tries_lock_it_for_a_while() {
        let mut a = AuthForm::new();
        a.configure("max_attempts", &2.into()).unwrap();
        a.configure("lockout", &1000.into()).unwrap();
        for _ in 0..2 {
            a.handle("submit", &[4.into()]).unwrap();
            a.handle("result", &[false.into(), "No".into()]).unwrap();
        }
        assert_eq!(a.phase, "locked");
        assert!(!a.handle("submit", &[4.into()]).unwrap().handled);
        assert_eq!(
            signals(&a.handle("advance", &[1000.0.into()]).unwrap()),
            ["ready"]
        );
        assert_eq!((a.phase, a.attempts), ("idle", 0));
    }

    #[test]
    fn a_fingerprint_unlocks_and_a_miss_shakes() {
        let mut a = AuthForm::new();
        assert!(
            a.handle("finger", &["matched".into()])
                .unwrap()
                .signals
                .is_empty(),
            "no reader"
        );
        a.configure("fingerprint", &true.into()).unwrap();
        a.handle("finger", &["no_match".into()]).unwrap();
        assert_eq!(a.shake, 1);
        assert_eq!(
            signals(&a.handle("finger", &["matched".into()]).unwrap()),
            ["accepted"]
        );
        assert_eq!(
            signals(&a.handle("key", &["Escape".into(), "".into()]).unwrap()),
            Vec::<&str>::new()
        );
    }
}
