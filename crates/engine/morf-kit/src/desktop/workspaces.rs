//! `Workspaces`: a workspace indicator -- a mark per workspace, the current
//! one picked out, those with windows and those asking for attention
//! marked. A press, the wheel or the keys ask for a workspace; the
//! compositor's answer is the `current` it sets.
//!
//! Settings: `count`, `current` (from 1), `occupied`, `urgent` (lists of
//! workspaces), `orientation`, `wrap` (the wheel and the arrows go round).
//!
//! State: `count`, `current`, `occupied`, `urgent`, `orientation`,
//! `wrap`, `hovered_item` (0 for none).
//!
//! Events: the base's, `"hover"` (workspace, 0 off), `"activate"`
//! (workspace), `"wheel"` (dx, dy), `"key"` (the arrows along it ask for
//! the next or the previous, Home and End the first and the last).
//! Signals: `activated` (the workspace asked for).

use morf_value::IpcValue;

use super::{along, choice, count, index, index_list, indices, key_of, settle, stepped};
use crate::control::ControlState;
use crate::value::{boolean, number};
use crate::{Archetype, Effects};

const ORIENTATIONS: &[&str] = &["horizontal", "vertical"];

pub(crate) struct Workspaces {
    base: ControlState,
    count: usize,
    current: usize,
    occupied: Vec<usize>,
    urgent: Vec<usize>,
    vertical: bool,
    wrap: bool,
    hovered: usize,
}

impl Workspaces {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            count: 0,
            current: 0,
            occupied: Vec::new(),
            urgent: Vec::new(),
            vertical: false,
            wrap: false,
            hovered: 0,
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let orientation = if self.vertical {
            "vertical"
        } else {
            "horizontal"
        };
        vec![
            ("count".into(), (self.count as i64).into()),
            ("current".into(), (self.current as i64).into()),
            ("occupied".into(), index_list(&self.occupied)),
            ("urgent".into(), index_list(&self.urgent)),
            ("orientation".into(), orientation.into()),
            ("wrap".into(), self.wrap.into()),
            ("hovered_item".into(), (self.hovered as i64).into()),
        ]
    }

    fn ask(&self, workspace: usize, effects: &mut Effects) -> bool {
        if workspace == 0 || workspace > self.count || !self.base.enabled {
            return false;
        }
        if workspace != self.current {
            effects.raise("activated", vec![(workspace as i64).into()]);
        }
        true
    }

    fn step(&self, step: i64, effects: &mut Effects) -> bool {
        let to = stepped(self.current, self.count, step, self.wrap);
        self.ask(to, effects)
    }
}

impl Archetype for Workspaces {
    fn name(&self) -> &'static str {
        "Workspaces"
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
            "hover" => self.hovered = index(arguments.first()).min(self.count),
            "exited" => {
                effects = self.base.handle(event, arguments).unwrap_or_default();
                self.hovered = 0;
            }
            "activate" => effects.handled = self.ask(index(arguments.first()), &mut effects),
            "wheel" => {
                let dx = number(arguments.first()).unwrap_or(0.0);
                let dy = number(arguments.get(1)).unwrap_or(0.0);
                let delta = if dy != 0.0 { dy } else { dx };
                if delta != 0.0 {
                    effects.handled = self.step(delta.signum() as i64, &mut effects);
                }
            }
            "key" => {
                let (name, _) = key_of(arguments);
                effects.handled = match name {
                    "Home" => self.ask(1, &mut effects),
                    "End" => self.ask(self.count, &mut effects),
                    _ => match along(name, self.vertical, self.base.mirrored) {
                        Some(step) => self.step(step, &mut effects),
                        None => false,
                    },
                };
            }
            "clicked" => return Ok(effects),
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Workspaces has no event `{event}`"));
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
            "count" => {
                self.count = count(value);
                self.current = self.current.min(self.count);
                self.hovered = self.hovered.min(self.count);
            }
            "current" => self.current = index(Some(value)).min(self.count),
            "occupied" => self.occupied = indices(value),
            "urgent" => self.urgent = indices(value),
            "orientation" => {
                self.vertical =
                    choice(value, ORIENTATIONS, "horizontal", "orientation")? == "vertical";
            }
            "wrap" => self.wrap = boolean(Some(value)).unwrap_or(false),
            _ => return Err(format!("Workspaces has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn asked(effects: &Effects) -> Option<i64> {
        effects
            .signals
            .iter()
            .find(|(n, _)| n == "activated")
            .map(|(_, a)| match a[0] {
                IpcValue::Integer(i) => i,
                _ => 0,
            })
    }

    #[test]
    fn the_wheel_and_the_keys_ask_for_a_neighbour() {
        let mut w = Workspaces::new();
        w.configure("count", &4.into()).unwrap();
        w.configure("current", &2.into()).unwrap();
        assert_eq!(
            asked(&w.handle("wheel", &[0.into(), 1.into()]).unwrap()),
            Some(3)
        );
        assert_eq!(
            asked(&w.handle("key", &["Left".into(), "".into()]).unwrap()),
            Some(1)
        );
        assert_eq!(
            asked(&w.handle("key", &["End".into(), "".into()]).unwrap()),
            Some(4)
        );
        w.configure("current", &4.into()).unwrap();
        let effects = w.handle("wheel", &[0.into(), 1.into()]).unwrap();
        assert_eq!(asked(&effects), None, "held at the last");
        w.configure("wrap", &true.into()).unwrap();
        assert_eq!(
            asked(&w.handle("wheel", &[0.into(), 1.into()]).unwrap()),
            Some(1)
        );
    }

    #[test]
    fn a_press_asks_only_for_another_workspace() {
        let mut w = Workspaces::new();
        w.configure("count", &3.into()).unwrap();
        w.configure("current", &1.into()).unwrap();
        assert_eq!(asked(&w.handle("activate", &[1.into()]).unwrap()), None);
        assert_eq!(asked(&w.handle("activate", &[3.into()]).unwrap()), Some(3));
        assert!(!w.handle("activate", &[7.into()]).unwrap().handled);
    }
}
