//! `AlertResponses`: an AdwAlertDialog's responses and which one a key,
//! a press or a close gives.
//!
//! Settings: `responses` (a list of `{ id, label, appearance, enabled }`;
//! appearance `"default"`, `"suggested"` or `"destructive"`),
//! `default_response` (Return's), `close_response` (Escape's, and a close;
//! `"close"` unless set).
//!
//! State: `ids` (in order), `default_response`, `close_response`,
//! `disabled` (the ids that cannot be chosen), `suggested`, `destructive`.
//!
//! Events: the base's, `"respond"` (id), `"enable"` (id, bool),
//! `"appearance"` (id, name), `"add"` (id, label, appearance),
//! `"remove"` (id), `"key"` (Return, Escape), `"closed"` (the dialog
//! went: its close response). Signals: `response` (id).

use std::sync::Arc;

use morf_value::{IpcTable, IpcValue};

use crate::control::ControlState;
use crate::value::{boolean, text};
use crate::{Archetype, Effects};

#[derive(Clone, Debug)]
struct Response {
    id: String,
    appearance: &'static str,
    enabled: bool,
}

pub(crate) struct AlertResponses {
    base: ControlState,
    responses: Vec<Response>,
    default_response: Option<String>,
    close_response: String,
}

fn appearance(name: Option<&str>) -> Result<&'static str, String> {
    match name.unwrap_or("default") {
        "default" => Ok("default"),
        "suggested" => Ok("suggested"),
        "destructive" => Ok("destructive"),
        other => Err(format!("no response appearance {other:?}")),
    }
}

fn ids(items: impl Iterator<Item = String>) -> IpcValue {
    IpcValue::Table(Arc::new(IpcTable::List(
        items.map(IpcValue::from).collect(),
    )))
}

impl AlertResponses {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            responses: Vec::new(),
            default_response: None,
            close_response: "close".into(),
        }
    }

    fn find(&mut self, id: &str) -> Option<&mut Response> {
        self.responses.iter_mut().find(|r| r.id == id)
    }

    fn add(&mut self, id: &str, look: Option<&str>) -> Result<(), String> {
        if id.is_empty() {
            return Err("a response needs an id".into());
        }
        if self.responses.iter().any(|r| r.id == id) {
            return Err(format!("a response {id:?} is there already"));
        }
        self.responses.push(Response {
            id: id.into(),
            appearance: appearance(look)?,
            enabled: true,
        });
        Ok(())
    }

    /// A response chosen: one that is there and enabled; the close
    /// response is given even when it is no button.
    fn respond(&self, id: &str, effects: &mut Effects) -> bool {
        let usable = match self.responses.iter().find(|r| r.id == id) {
            Some(r) => r.enabled,
            None => id == self.close_response,
        };
        if usable {
            effects.raise("response", vec![id.into()]);
        }
        usable
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let with = |look: &str| {
            ids(self
                .responses
                .iter()
                .filter(|r| r.appearance == look)
                .map(|r| r.id.clone()))
        };
        vec![
            (
                "ids".into(),
                ids(self.responses.iter().map(|r| r.id.clone())),
            ),
            (
                "default_response".into(),
                self.default_response.clone().unwrap_or_default().into(),
            ),
            ("close_response".into(), self.close_response.clone().into()),
            (
                "disabled".into(),
                ids(self
                    .responses
                    .iter()
                    .filter(|r| !r.enabled)
                    .map(|r| r.id.clone())),
            ),
            ("suggested".into(), with("suggested")),
            ("destructive".into(), with("destructive")),
        ]
    }
}

impl Archetype for AlertResponses {
    fn name(&self) -> &'static str {
        "AlertResponses"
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
        let id = text(arguments.first()).unwrap_or("").to_owned();
        match event {
            "respond" => effects.handled = self.respond(&id, &mut effects),
            "closed" => {
                let close = self.close_response.clone();
                effects.handled = self.respond(&close, &mut effects);
            }
            "enable" => {
                let on = boolean(arguments.get(1)).unwrap_or(true);
                self.find(&id)
                    .ok_or_else(|| format!("no response {id:?}"))?
                    .enabled = on;
            }
            "appearance" => {
                let look = appearance(text(arguments.get(1)))?;
                self.find(&id)
                    .ok_or_else(|| format!("no response {id:?}"))?
                    .appearance = look;
            }
            "add" => self.add(&id, text(arguments.get(2)))?,
            "remove" => self.responses.retain(|r| r.id != id),
            "key" => {
                let chosen = match id.as_str() {
                    "Escape" => Some(self.close_response.clone()),
                    "Return" | "KP_Enter" => self.default_response.clone(),
                    _ => None,
                };
                effects.handled = chosen.is_some_and(|c| self.respond(&c, &mut effects));
            }
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("AlertResponses has no event `{event}`"));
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
            "responses" => {
                self.responses.clear();
                let IpcValue::Table(t) = value else {
                    return Err("responses are a list".into());
                };
                if let IpcTable::List(items) = t.as_ref() {
                    for item in items {
                        let IpcValue::Table(r) = item else {
                            return Err("a response is a table".into());
                        };
                        let IpcTable::Map(m) = r.as_ref() else {
                            return Err("a response is a table".into());
                        };
                        let id = text(m.get("id")).unwrap_or("").to_owned();
                        self.add(&id, text(m.get("appearance")))?;
                        if let Some(on) = boolean(m.get("enabled")) {
                            self.find(&id).expect("just added").enabled = on;
                        }
                    }
                }
            }
            "default_response" => {
                self.default_response = text(Some(value))
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            }
            "close_response" => {
                self.close_response = text(Some(value)).unwrap_or("close").to_owned()
            }
            _ => return Err(format!("AlertResponses has no setting `{field}`")),
        }
        let mut effects = Effects::default();
        for (field, value) in self.fields() {
            effects.set(&field, value);
        }
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;

    use super::*;

    fn response(id: &str, look: &str) -> IpcValue {
        let mut m = BTreeMap::new();
        m.insert("id".to_owned(), id.into());
        m.insert("appearance".to_owned(), look.into());
        IpcValue::Table(Arc::new(IpcTable::Map(m)))
    }

    fn dialog() -> AlertResponses {
        let mut a = AlertResponses::new();
        let list = vec![
            response("cancel", "default"),
            response("discard", "destructive"),
            response("save", "suggested"),
        ];
        a.configure(
            "responses",
            &IpcValue::Table(Arc::new(IpcTable::List(list))),
        )
        .unwrap();
        a
    }

    fn chosen(effects: &Effects) -> Option<String> {
        effects
            .signals
            .iter()
            .find(|(n, _)| n == "response")
            .map(|(_, a)| text(a.first()).unwrap_or("").to_owned())
    }

    #[test]
    fn return_gives_the_default_and_escape_the_close_response() {
        let mut a = dialog();
        assert!(
            !a.handle("key", &["Return".into()]).unwrap().handled,
            "no default response"
        );
        a.configure("default_response", &"save".into()).unwrap();
        a.configure("close_response", &"cancel".into()).unwrap();
        assert_eq!(
            chosen(&a.handle("key", &["Return".into()]).unwrap()).as_deref(),
            Some("save")
        );
        assert_eq!(
            chosen(&a.handle("key", &["Escape".into()]).unwrap()).as_deref(),
            Some("cancel")
        );
        assert_eq!(
            chosen(&a.handle("closed", &[]).unwrap()).as_deref(),
            Some("cancel")
        );
    }

    #[test]
    fn a_disabled_response_cannot_be_chosen() {
        let mut a = dialog();
        a.configure("default_response", &"save".into()).unwrap();
        a.handle("enable", &["save".into(), false.into()]).unwrap();
        assert!(!a.handle("respond", &["save".into()]).unwrap().handled);
        assert!(!a.handle("key", &["Return".into()]).unwrap().handled);
        assert!(
            a.handle("respond", &["unknown".into()])
                .unwrap()
                .signals
                .is_empty()
        );
        let close = AlertResponses::new().handle("closed", &[]).unwrap();
        assert_eq!(
            chosen(&close).as_deref(),
            Some("close"),
            "the close response needs no button"
        );
    }

    #[test]
    fn responses_are_unique_and_appearances_named() {
        let mut a = dialog();
        assert!(a.handle("add", &["save".into(), "Save".into()]).is_err());
        assert!(
            a.handle("appearance", &["save".into(), "loud".into()])
                .is_err()
        );
        a.handle("appearance", &["cancel".into(), "suggested".into()])
            .unwrap();
        let state = a.fields();
        let suggested = state.iter().find(|(k, _)| k == "suggested").unwrap();
        assert_eq!(
            suggested.1,
            ids(["cancel".to_owned(), "save".to_owned()].into_iter())
        );
    }
}
