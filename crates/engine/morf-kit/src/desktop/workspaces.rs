//! `Workspaces`: a workspace indicator -- a mark per workspace, the current
//! one picked out, those with windows and those asking for attention
//! marked. A press, the wheel or the keys ask for a workspace; the
//! compositor's answer is the `current` it sets.
//!
//! Settings: `count`, `current` (from 1), `occupied`, `urgent` (lists of
//! workspaces), `orientation`, `wrap` (the wheel and the arrows go round),
//! `target` (the workspace something dragged is over, 0 for none).
//!
//! State: `count`, `current`, `occupied`, `urgent`, `orientation`,
//! `wrap`, `hovered_item` (0 for none), `target`, `dragged` and `over`
//! (a workspace being dragged and the one under it, 0 for none).
//!
//! Events: the base's, `"hover"` (workspace, 0 off), `"activate"`
//! (workspace), `"secondary"` (workspace, x, y), `"rename"` (workspace),
//! `"drag"` (workspace, the one under it; 0 ends it), `"drop"`, `"wheel"`
//! (dx, dy), `"key"` (the arrows along it ask for the next or the
//! previous, Home and End the first and the last). Signals: `activated`
//! (the workspace asked for), `reactivated` (the current one pressed),
//! `secondary_pressed` (workspace, x, y), `rename_requested` (workspace),
//! `reorder_requested` (the one dragged, the one it was dropped on).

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
    target: usize,
    dragged: usize,
    over: usize,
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
            target: 0,
            dragged: 0,
            over: 0,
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
            ("target".into(), (self.target as i64).into()),
            ("dragged".into(), (self.dragged as i64).into()),
            ("over".into(), (self.over as i64).into()),
        ]
    }

    fn valid(&self, workspace: usize) -> bool {
        workspace > 0 && workspace <= self.count && self.base.enabled
    }

    fn ask(&self, workspace: usize, effects: &mut Effects) -> bool {
        if !self.valid(workspace) {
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
            "activate" => {
                let workspace = index(arguments.first());
                effects.handled = self.ask(workspace, &mut effects);
                if effects.handled && workspace == self.current {
                    effects.raise("reactivated", vec![(workspace as i64).into()]);
                }
            }
            "secondary" | "rename" => {
                let workspace = index(arguments.first());
                if self.valid(workspace) {
                    let mut values = vec![(workspace as i64).into()];
                    if event == "secondary" {
                        values.push(number(arguments.get(1)).unwrap_or(0.0).into());
                        values.push(number(arguments.get(2)).unwrap_or(0.0).into());
                    }
                    let signal = if event == "secondary" {
                        "secondary_pressed"
                    } else {
                        "rename_requested"
                    };
                    effects.raise(signal, values);
                    effects.handled = true;
                }
            }
            "drag" => {
                let workspace = index(arguments.first());
                let over = index(arguments.get(1));
                if self.valid(workspace) {
                    self.dragged = workspace;
                    self.over = if over <= self.count { over } else { 0 };
                } else {
                    self.dragged = 0;
                    self.over = 0;
                }
                effects.handled = true;
            }
            "drop" => {
                let (from, to) = (self.dragged, self.over);
                self.dragged = 0;
                self.over = 0;
                if from > 0 && to > 0 && from != to {
                    effects.raise(
                        "reorder_requested",
                        vec![(from as i64).into(), (to as i64).into()],
                    );
                }
                effects.handled = from > 0;
            }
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
                self.target = self.target.min(self.count);
                if self.dragged > self.count || self.over > self.count {
                    self.dragged = 0;
                    self.over = 0;
                }
            }
            "target" => self.target = index(Some(value)).min(self.count),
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

    fn raised(effects: &Effects, name: &str) -> Option<Vec<IpcValue>> {
        effects
            .signals
            .iter()
            .find(|(n, _)| n == name)
            .map(|(_, a)| a.clone())
    }

    #[test]
    fn the_current_one_pressed_a_secondary_press_a_rename_and_a_drag() {
        let mut w = Workspaces::new();
        w.configure("count", &3.into()).unwrap();
        w.configure("current", &2.into()).unwrap();
        let effects = w.handle("activate", &[2.into()]).unwrap();
        assert_eq!(raised(&effects, "reactivated"), Some(vec![2.into()]));
        assert_eq!(asked(&effects), None, "the current one is not asked for");
        let effects = w
            .handle("secondary", &[3.into(), 10.0.into(), 4.0.into()])
            .unwrap();
        assert_eq!(
            raised(&effects, "secondary_pressed"),
            Some(vec![3.into(), 10.0.into(), 4.0.into()])
        );
        let effects = w.handle("rename", &[1.into()]).unwrap();
        assert_eq!(raised(&effects, "rename_requested"), Some(vec![1.into()]));
        w.handle("drag", &[1.into(), 3.into()]).unwrap();
        assert_eq!((w.dragged, w.over), (1, 3));
        let effects = w.handle("drop", &[]).unwrap();
        assert_eq!(
            raised(&effects, "reorder_requested"),
            Some(vec![1.into(), 3.into()])
        );
        assert_eq!((w.dragged, w.over), (0, 0));
        w.handle("drag", &[2.into(), 2.into()]).unwrap();
        assert!(
            w.handle("drop", &[]).unwrap().signals.is_empty(),
            "dropped where it was"
        );
        w.configure("target", &3.into()).unwrap();
        assert_eq!(w.target, 3);
    }
}
