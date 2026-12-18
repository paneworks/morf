//! `Carousel`: AdwCarousel's pages side by side and a fractional position
//! across them (0 the first page), moved by a swipe's frames, a spring the
//! caller plays, the wheel and the keys, and resting on a page.
//!
//! Settings: `n_pages`, `position` (set at once), `interactive`,
//! `allow_mouse_drag`, `allow_long_swipes`, `allow_scroll_wheel`,
//! `spacing`, `reveal_duration` (ms), `scroll_params` (`{ damping_ratio,
//! mass, stiffness }`), `orientation`, `wrap` (next and previous go round).
//!
//! State: those, `position`, `current` (from 1: the page nearest the
//! position), `target` (the page a scroll is going to, from 0; -1 for
//! none).
//!
//! Events: the base's, `"scroll_to"` (page from 0, animate, velocity in
//! pages a second), `"next"`, `"previous"`, `"position"` (a frame),
//! `"settle"` (where an animation ended), `"wheel"` (dx, dy: one page a
//! step, then nothing until `"wheel_ready"`), `"insert"`, `"remove"` (page from 0),
//! `"reorder"` (from, to; the page shown stays shown), `"key"` (the arrows
//! along its orientation, Home, End). Signals: `page_changed` (page from
//! 0), `animate` (from, to, velocity: the spring for the caller to play),
//! `wheel_pause` (ms: when to send `"wheel_ready"`).

use morf_value::IpcValue;

use crate::control::ControlState;
use crate::value::{boolean, number, text};
use crate::{Archetype, Effects};

const WHEEL_PAUSE: f64 = 250.0;

pub(crate) struct Carousel {
    base: ControlState,
    n: usize,
    position: f64,
    target: Option<usize>,
    interactive: bool,
    mouse_drag: bool,
    long_swipes: bool,
    wheel: bool,
    spacing: f64,
    reveal: f64,
    spring: (f64, f64, f64),
    vertical: bool,
    wrap: bool,
    wheel_blocked: bool,
}

impl Carousel {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            n: 0,
            position: 0.0,
            target: None,
            interactive: true,
            mouse_drag: true,
            long_swipes: false,
            wheel: true,
            spacing: 0.0,
            reveal: 0.0,
            spring: (1.0, 0.5, 500.0),
            vertical: false,
            wrap: false,
            wheel_blocked: false,
        }
    }

    fn last(&self) -> f64 {
        self.n.saturating_sub(1) as f64
    }

    fn page(&self) -> usize {
        self.position.round().clamp(0.0, self.last()) as usize
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("n_pages".into(), (self.n as i64).into()),
            ("position".into(), self.position.into()),
            (
                "current".into(),
                (if self.n == 0 {
                    0
                } else {
                    self.page() as i64 + 1
                })
                .into(),
            ),
            ("target".into(), self.target.map_or(-1, |t| t as i64).into()),
            ("interactive".into(), self.interactive.into()),
            ("allow_mouse_drag".into(), self.mouse_drag.into()),
            ("allow_long_swipes".into(), self.long_swipes.into()),
            ("allow_scroll_wheel".into(), self.wheel.into()),
            ("spacing".into(), self.spacing.into()),
            ("reveal_duration".into(), self.reveal.into()),
            ("damping_ratio".into(), self.spring.0.into()),
            ("mass".into(), self.spring.1.into()),
            ("stiffness".into(), self.spring.2.into()),
            (
                "orientation".into(),
                if self.vertical {
                    "vertical"
                } else {
                    "horizontal"
                }
                .into(),
            ),
            ("wrap".into(), self.wrap.into()),
        ]
    }

    fn scroll_to(
        &mut self,
        page: usize,
        animate: bool,
        velocity: f64,
        effects: &mut Effects,
    ) -> bool {
        if self.n == 0 {
            return false;
        }
        let page = page.min(self.n - 1);
        if animate {
            self.target = Some(page);
            effects.raise(
                "animate",
                vec![self.position.into(), (page as f64).into(), velocity.into()],
            );
        } else {
            self.target = None;
            self.position = page as f64;
            effects.raise("page_changed", vec![(page as i64).into()]);
        }
        true
    }

    fn step(&mut self, by: i64, effects: &mut Effects) -> bool {
        if self.n == 0 {
            return false;
        }
        let from = self.target.unwrap_or_else(|| self.page()) as i64;
        let mut to = from + by;
        if to < 0 || to >= self.n as i64 {
            if !self.wrap {
                return false;
            }
            to = to.rem_euclid(self.n as i64);
        }
        self.scroll_to(to as usize, true, 0.0, effects)
    }

    fn wheel_step(&mut self, dx: f64, dy: f64, effects: &mut Effects) -> bool {
        if !self.wheel || !self.interactive || self.n == 0 {
            return false;
        }
        if self.wheel_blocked {
            return true;
        }
        let along = if self.vertical || dx == 0.0 {
            dy
        } else if self.base.mirrored {
            -dx
        } else {
            dx
        };
        if along == 0.0 {
            return false;
        }
        let to = (self.page() as i64 + along.signum() as i64).clamp(0, self.n as i64 - 1) as usize;
        self.wheel_blocked = true;
        effects.raise("wheel_pause", vec![WHEEL_PAUSE.into()]);
        if to != self.page() {
            self.scroll_to(to, true, 0.0, effects);
        }
        true
    }

    fn insert(&mut self, at: usize) {
        let shown = self.page();
        self.n += 1;
        if self.n > 1 && at <= shown {
            self.position += 1.0;
            self.target = self.target.map(|t| t + 1);
        }
    }

    fn remove(&mut self, at: usize) {
        if at >= self.n {
            return;
        }
        let shown = self.page();
        self.n -= 1;
        if at < shown {
            self.position -= 1.0;
        }
        self.position = self.position.clamp(0.0, self.last());
        self.target = self.target.filter(|t| *t < self.n);
    }

    fn reorder(&mut self, from: usize, to: usize) {
        if from >= self.n || to >= self.n || from == to {
            return;
        }
        let shown = self.page();
        let frac = self.position - shown as f64;
        let moved = if shown == from {
            to
        } else if from < shown && shown <= to {
            shown - 1
        } else if to <= shown && shown < from {
            shown + 1
        } else {
            shown
        };
        self.position = moved as f64 + frac;
    }
}

fn spring_of(value: &IpcValue, current: (f64, f64, f64)) -> (f64, f64, f64) {
    let IpcValue::Table(table) = value else {
        return current;
    };
    let morf_value::IpcTable::Map(map) = table.as_ref() else {
        return current;
    };
    let field = |k: &str, d: f64| number(map.get(k)).unwrap_or(d);
    (
        field("damping_ratio", current.0),
        field("mass", current.1),
        field("stiffness", current.2),
    )
}

impl Archetype for Carousel {
    fn name(&self) -> &'static str {
        "Carousel"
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
        let index = |i: usize| number(arguments.get(i)).unwrap_or(0.0).max(0.0) as usize;
        match event {
            "scroll_to" => {
                let animate = boolean(arguments.get(1)).unwrap_or(true);
                let velocity = number(arguments.get(2)).unwrap_or(0.0);
                effects.handled = self.scroll_to(index(0), animate, velocity, &mut effects);
            }
            "next" => effects.handled = self.step(1, &mut effects),
            "previous" => effects.handled = self.step(-1, &mut effects),
            "position" => {
                let p = number(arguments.first()).unwrap_or(self.position);
                self.position = p.clamp(0.0, self.last());
            }
            "settle" => {
                let p = number(arguments.first()).unwrap_or(self.position);
                self.position = p.clamp(0.0, self.last());
                self.target = None;
                if self.n > 0 {
                    effects.raise("page_changed", vec![(self.page() as i64).into()]);
                }
            }
            "wheel" => {
                let (dx, dy) = (
                    number(arguments.first()).unwrap_or(0.0),
                    number(arguments.get(1)).unwrap_or(0.0),
                );
                effects.handled = self.wheel_step(dx, dy, &mut effects);
            }
            "wheel_ready" => self.wheel_blocked = false,
            "insert" => self.insert(index(0)),
            "remove" => self.remove(index(0)),
            "reorder" => self.reorder(index(0), index(1)),
            "key" if self.interactive && self.base.enabled => {
                let name = text(arguments.first()).unwrap_or("");
                let (back, forward) = match (self.vertical, self.base.mirrored) {
                    (true, _) => ("Up", "Down"),
                    (false, false) => ("Left", "Right"),
                    (false, true) => ("Right", "Left"),
                };
                effects.handled = match name {
                    n if n == back => self.step(-1, &mut effects),
                    n if n == forward => self.step(1, &mut effects),
                    "Home" => self.scroll_to(0, true, 0.0, &mut effects),
                    "End" => self.scroll_to(self.n.saturating_sub(1), true, 0.0, &mut effects),
                    _ => false,
                };
            }
            "key" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Carousel has no event `{event}`"));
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
        let flag = || boolean(Some(value)).ok_or_else(|| format!("{field} is a boolean"));
        let amount = || number(Some(value)).ok_or_else(|| format!("{field} is a number"));
        match field {
            "n_pages" => {
                self.n = amount()?.max(0.0) as usize;
                self.position = self.position.clamp(0.0, self.last());
            }
            "position" => self.position = amount()?.clamp(0.0, self.last()),
            "interactive" => self.interactive = flag()?,
            "allow_mouse_drag" => self.mouse_drag = flag()?,
            "allow_long_swipes" => self.long_swipes = flag()?,
            "allow_scroll_wheel" => self.wheel = flag()?,
            "spacing" => self.spacing = amount()?.max(0.0),
            "reveal_duration" => self.reveal = amount()?.max(0.0),
            "scroll_params" => self.spring = spring_of(value, self.spring),
            "orientation" => {
                self.vertical = match text(Some(value)) {
                    Some("vertical") => true,
                    Some("horizontal") | None => false,
                    Some(other) => return Err(format!("no orientation {other:?}")),
                }
            }
            "wrap" => self.wrap = flag()?,
            _ => return Err(format!("Carousel has no setting `{field}`")),
        }
        let mut effects = Effects::default();
        for (field, value) in self.fields() {
            effects.set(&field, value);
        }
        Ok(effects)
    }
}

#[cfg(test)]
#[path = "carousel_tests.rs"]
mod tests;
