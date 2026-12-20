//! `Panel`: a bar along an edge of the screen -- a top bar, a side panel --
//! that may keep windows clear of it and may hide until the pointer
//! reaches its edge.
//!
//! Settings: `edge` (`"top"`, `"bottom"`, `"left"`, `"right"`), `size`
//! (its thickness, px), `exclusive` (windows keep clear of it),
//! `autohide`, `hide_delay` (ms after the pointer leaves), `peek` (px
//! still showing while hidden).
//!
//! State: `edge`, `orientation`, `size`, `exclusive`, `peek`,
//! `exclusive_zone` (what its surface reserves: its size while exclusive
//! and not hiding, else 0), `offset` (px it is pushed off its edge), and
//! the hiding's `autohide`, `revealed`, `hide_in` (ms until it hides, -1
//! for none) and `serial`.
//!
//! Events: the base's (the pointer on it holds it shown), `"edge"` (the
//! pointer reached the screen's edge), `"hold"` (bool: a popup of its own
//! is open), `"advance"` (ms gone by). Signals: `revealed` (bool),
//! `zone_changed` (the exclusive zone).

use morf_value::IpcValue;

use super::{EDGES, Reveal, choice, settle, vertical_edge};
use crate::control::ControlState;
use crate::value::{boolean, number};
use crate::{Archetype, Effects};

pub(crate) struct Panel {
    base: ControlState,
    edge: &'static str,
    size: f64,
    exclusive: bool,
    peek: f64,
    reveal: Reveal,
}

impl Panel {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            edge: "top",
            size: 32.0,
            exclusive: true,
            peek: 2.0,
            reveal: Reveal::new(),
        }
    }

    fn zone(&self) -> f64 {
        if self.exclusive && !self.reveal.autohide {
            self.size
        } else {
            0.0
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let offset = if self.reveal.revealed {
            0.0
        } else {
            (self.size - self.peek).max(0.0)
        };
        let orientation = if vertical_edge(self.edge) {
            "vertical"
        } else {
            "horizontal"
        };
        let mut fields = vec![
            ("edge".into(), self.edge.into()),
            ("orientation".into(), orientation.into()),
            ("size".into(), self.size.into()),
            ("exclusive".into(), self.exclusive.into()),
            ("peek".into(), self.peek.into()),
            ("exclusive_zone".into(), self.zone().into()),
            ("offset".into(), offset.into()),
        ];
        fields.extend(self.reveal.fields());
        fields
    }

    /// Records what changed, telling of a new exclusive zone.
    fn finish(&self, zone: f64, mut effects: Effects) -> Effects {
        if self.zone() != zone {
            effects.raise("zone_changed", vec![self.zone().into()]);
        }
        settle(&mut effects, self.fields());
        effects
    }
}

impl Archetype for Panel {
    fn name(&self) -> &'static str {
        "Panel"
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
        let zone = self.zone();
        let mut effects = Effects::default();
        match event {
            "entered" | "exited" => {
                effects = self.base.handle(event, arguments).unwrap_or_default();
                self.reveal.pointer(event == "entered", &mut effects);
            }
            "edge" => self.reveal.touch(&mut effects),
            "hold" => self
                .reveal
                .hold(boolean(arguments.first()).unwrap_or(false), &mut effects),
            "advance" => self
                .reveal
                .advance(number(arguments.first()).unwrap_or(0.0), &mut effects),
            "clicked" | "key" => return Ok(effects),
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Panel has no event `{event}`"));
            }
        }
        Ok(self.finish(zone, effects))
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        let zone = self.zone();
        let mut effects = Effects::default();
        match field {
            "edge" => self.edge = choice(value, EDGES, "top", "panel edge")?,
            "size" => self.size = number(Some(value)).unwrap_or(32.0).max(0.0),
            "exclusive" => self.exclusive = boolean(Some(value)).unwrap_or(true),
            "peek" => self.peek = number(Some(value)).unwrap_or(2.0).max(0.0),
            "hide_delay" => self.reveal.delay = number(Some(value)).unwrap_or(600.0).max(0.0),
            "autohide" => self
                .reveal
                .set_autohide(boolean(Some(value)).unwrap_or(false), &mut effects),
            _ => return Err(format!("Panel has no setting `{field}`")),
        }
        Ok(self.finish(zone, effects))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn get(p: &Panel, field: &str) -> IpcValue {
        p.state().into_iter().find(|(k, _)| k == field).unwrap().1
    }

    #[test]
    fn an_exclusive_bar_reserves_its_size_until_it_hides() {
        let mut p = Panel::new();
        p.configure("size", &40.into()).unwrap();
        assert_eq!(get(&p, "exclusive_zone"), IpcValue::Number(40.0));
        let effects = p.configure("autohide", &true.into()).unwrap();
        assert!(
            effects
                .signals
                .contains(&("zone_changed".into(), vec![IpcValue::Number(0.0)]))
        );
        p.handle("advance", &[600.0.into()]).unwrap();
        assert_eq!(get(&p, "offset"), IpcValue::Number(38.0));
        p.handle("entered", &[]).unwrap();
        assert_eq!(get(&p, "offset"), IpcValue::Number(0.0));
        assert_eq!(get(&p, "hovered"), IpcValue::Boolean(true));
    }

    #[test]
    fn its_edge_sets_its_orientation() {
        let mut p = Panel::new();
        p.configure("edge", &"left".into()).unwrap();
        assert_eq!(get(&p, "orientation"), IpcValue::from("vertical"));
        assert!(p.configure("edge", &"middle".into()).is_err());
    }
}
