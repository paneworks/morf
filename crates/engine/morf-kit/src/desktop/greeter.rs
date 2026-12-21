//! `Greeter`: a login screen's choice of user and session; the password is
//! its `AuthForm`'s.
//!
//! Settings: `users`, `sessions` (how many, or lists of them), `user`,
//! `session` (from 1), `wrap`.
//!
//! State: `users`, `sessions`, `user`, `session`, `wrap`.
//!
//! Events: the base's, `"select_user"` (user), `"select_session"`
//! (session), `"key"` (Left and Right choose the user, turned round right
//! to left, Home and End the first and the last; Alt+Up and Alt+Down the
//! session). Signals: `user_changed` (user), `user_activated` (user: a
//! press on the one already chosen), `session_changed` (session).

use morf_value::IpcValue;

use super::{along, count, index, key_of, settle, stepped};
use crate::control::ControlState;
use crate::value::boolean;
use crate::{Archetype, Effects};

pub(crate) struct Greeter {
    base: ControlState,
    users: usize,
    sessions: usize,
    user: usize,
    session: usize,
    wrap: bool,
}

impl Greeter {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            users: 0,
            sessions: 0,
            user: 0,
            session: 0,
            wrap: true,
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("users".into(), (self.users as i64).into()),
            ("sessions".into(), (self.sessions as i64).into()),
            ("user".into(), (self.user as i64).into()),
            ("session".into(), (self.session as i64).into()),
            ("wrap".into(), self.wrap.into()),
        ]
    }

    fn pick_user(&mut self, to: usize, effects: &mut Effects) -> bool {
        if to == 0 || to > self.users || !self.base.enabled {
            return false;
        }
        if to != self.user {
            self.user = to;
            effects.raise("user_changed", vec![(to as i64).into()]);
        }
        true
    }

    fn pick_session(&mut self, to: usize, effects: &mut Effects) -> bool {
        if to == 0 || to > self.sessions || !self.base.enabled {
            return false;
        }
        if to != self.session {
            self.session = to;
            effects.raise("session_changed", vec![(to as i64).into()]);
        }
        true
    }

    fn key(&mut self, arguments: &[IpcValue], effects: &mut Effects) -> bool {
        let (name, modifiers) = key_of(arguments);
        if modifiers.contains("alt") {
            let step = match name {
                "Up" => -1,
                "Down" => 1,
                _ => return false,
            };
            let to = stepped(self.session, self.sessions, step, self.wrap);
            return self.pick_session(to, effects);
        }
        match name {
            "Home" => self.pick_user(1, effects),
            "End" => self.pick_user(self.users, effects),
            _ => match along(name, false, self.base.mirrored) {
                Some(step) => {
                    let to = stepped(self.user, self.users, step, self.wrap);
                    self.pick_user(to, effects)
                }
                None => false,
            },
        }
    }
}

impl Archetype for Greeter {
    fn name(&self) -> &'static str {
        "Greeter"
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
        let at = index(arguments.first());
        match event {
            "select_user" if at != 0 && at == self.user && self.base.enabled => {
                effects.raise("user_activated", vec![(at as i64).into()]);
                effects.handled = true;
            }
            "select_user" => effects.handled = self.pick_user(at, &mut effects),
            "select_session" => effects.handled = self.pick_session(at, &mut effects),
            "key" => effects.handled = self.key(arguments, &mut effects),
            "clicked" => return Ok(effects),
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Greeter has no event `{event}`"));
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
            "users" => {
                self.users = count(value);
                self.user = if self.user == 0 || self.user > self.users {
                    usize::from(self.users > 0)
                } else {
                    self.user
                };
            }
            "sessions" => {
                self.sessions = count(value);
                self.session = if self.session == 0 || self.session > self.sessions {
                    usize::from(self.sessions > 0)
                } else {
                    self.session
                };
            }
            "user" => self.user = index(Some(value)).min(self.users),
            "session" => self.session = index(Some(value)).min(self.sessions),
            "wrap" => self.wrap = boolean(Some(value)).unwrap_or(true),
            _ => return Err(format!("Greeter has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(g: &mut Greeter, name: &str, modifiers: &str) -> Effects {
        g.handle("key", &[name.into(), modifiers.into()]).unwrap()
    }

    #[test]
    fn the_arrows_choose_a_user_and_alt_a_session() {
        let mut g = Greeter::new();
        g.configure("users", &3.into()).unwrap();
        g.configure("sessions", &2.into()).unwrap();
        assert_eq!((g.user, g.session), (1, 1));
        let effects = key(&mut g, "Left", "");
        assert_eq!(
            effects.signals,
            vec![("user_changed".into(), vec![3.into()])]
        );
        let effects = key(&mut g, "Down", "alt");
        assert_eq!(
            effects.signals,
            vec![("session_changed".into(), vec![2.into()])]
        );
        assert!(!key(&mut g, "Down", "").handled, "plain Down is the form's");
        assert!(!g.handle("select_user", &[4.into()]).unwrap().handled);
    }

    #[test]
    fn a_press_on_the_chosen_user_activates_it() {
        let mut g = Greeter::new();
        g.configure("users", &2.into()).unwrap();
        let effects = g.handle("select_user", &[1.into()]).unwrap();
        assert_eq!(
            effects.signals,
            vec![("user_activated".into(), vec![1.into()])]
        );
        let effects = g.handle("select_user", &[2.into()]).unwrap();
        assert_eq!(
            effects.signals,
            vec![("user_changed".into(), vec![2.into()])]
        );
    }
}
