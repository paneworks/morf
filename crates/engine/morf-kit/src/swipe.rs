//! `SwipeTracker`: AdwSwipeTracker, one swipe model for navigation, split
//! views, carousels and sheets.
//!
//! Settings: `snap_points` (a list, ascending), `progress` (where the
//! swipeable rests), `distance` (px from one snap point to the next),
//! `cancel_progress` (where a cancelled swipe returns; by default the snap
//! point it started at), `orientation` ("horizontal", "vertical"), `reversed`, `allow_mouse_drag`,
//! `allow_long_swipes`, `lower_overshoot`, `upper_overshoot`, and the
//! base's `enabled` and `mirrored`.
//!
//! State: `progress`, `swiping`.
//!
//! Events: `"begin"` (dx, dy, device), `"update"` (dx, dy: the total since
//! the start), `"end"` (vx, vy: px/s), `"cancel"`; a mouse's `"pressed"`
//! (x, y, ms), `"dragged"` (x, y, ms) and `"released"` (ms); a touchpad's
//! `"scroll"` (dx, dy, ms) and `"scroll_end"` (ms); `"shift"` (delta) moves
//! a swipe's progress, as `adw_swipe_tracker_shift_position`. Signals: `prepare`
//! ("back", "forward"), `begin_swipe`, `update_swipe` (progress),
//! `end_swipe` (velocity in progress per ms, the snap point to go to, ms).

use morf_value::{IpcTable, IpcValue};

use crate::control::ControlState;
use crate::value::{expect_boolean, expect_number, number, text};
use crate::{Archetype, Effects};

const DRAG_THRESHOLD: f64 = 16.0;
const HISTORY_MS: f64 = 150.0;
const VELOCITY_THRESHOLD_TOUCH: f64 = 0.3;
const VELOCITY_THRESHOLD_TOUCHPAD: f64 = 0.6;
const DECELERATION_TOUCH: f64 = 0.998;
const DECELERATION_TOUCHPAD: f64 = 0.997;
const VELOCITY_CURVE_THRESHOLD: f64 = 2.0;
const PARABOLA: f64 = 0.35;
const DURATION_MULTIPLIER: f64 = 3.0;
const BASE_VELOCITY: f64 = 0.002;
const MIN_DURATION: f64 = 100.0;
const MAX_DURATION: f64 = 400.0;

#[derive(Clone, Copy, Debug, PartialEq)]
enum Phase {
    Idle,
    Pending { x: f64, y: f64 },
    Swiping,
}

pub(crate) struct SwipeTracker {
    base: ControlState,
    snap_points: Vec<f64>,
    progress: f64,
    initial: f64,
    distance: f64,
    cancel: Option<f64>,
    vertical: bool,
    reversed: bool,
    allow_mouse_drag: bool,
    allow_long_swipes: bool,
    lower_overshoot: bool,
    upper_overshoot: bool,
    phase: Phase,
    touchpad: bool,
    mouse: bool,
    origin: (f64, f64),
    scrolled: (f64, f64),
    history: Vec<(f64, f64)>,
}

impl SwipeTracker {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            snap_points: vec![0.0, 1.0],
            progress: 0.0,
            initial: 0.0,
            distance: 300.0,
            cancel: None,
            vertical: false,
            reversed: false,
            allow_mouse_drag: false,
            allow_long_swipes: false,
            lower_overshoot: false,
            upper_overshoot: false,
            phase: Phase::Idle,
            touchpad: false,
            mouse: false,
            origin: (0.0, 0.0),
            scrolled: (0.0, 0.0),
            history: Vec::new(),
        }
    }

    /// Pixels along the swipe's axis, signed so that a positive count
    /// moves the progress up.
    fn along(&self, dx: f64, dy: f64) -> f64 {
        let mut delta = if self.vertical { -dy } else { -dx };
        if self.reversed {
            delta = -delta;
        }
        if self.base.mirrored && !self.vertical {
            delta = -delta;
        }
        delta
    }

    fn across(&self, dx: f64, dy: f64) -> f64 {
        if self.vertical { dx.abs() } else { dy.abs() }
    }

    fn closest(&self, at: f64) -> f64 {
        self.snap_points
            .iter()
            .copied()
            .min_by(|a, b| (a - at).abs().total_cmp(&(b - at).abs()))
            .unwrap_or(at)
    }

    /// How far the progress may go: the neighbours of the snap point it
    /// started at, or the whole range for long swipes; an overshoot adds
    /// one more step past that end.
    fn bounds(&self) -> (f64, f64) {
        let points = &self.snap_points;
        let (first, last) = (
            points.first().copied().unwrap_or(0.0),
            points.last().copied().unwrap_or(0.0),
        );
        let (mut lower, mut upper) = if self.allow_long_swipes {
            (first, last)
        } else {
            let start = self.closest(self.initial);
            let at = points.iter().position(|p| *p == start).unwrap_or(0);
            (
                points[at.saturating_sub(1)],
                points[(at + 1).min(points.len().saturating_sub(1))],
            )
        };
        if self.lower_overshoot && lower <= first {
            lower = first - 1.0;
        }
        if self.upper_overshoot && upper >= last {
            upper = last + 1.0;
        }
        (lower, upper)
    }

    fn begin(&mut self, delta: f64, effects: &mut Effects) {
        self.phase = Phase::Swiping;
        self.initial = self.progress;
        self.history.clear();
        let direction = if delta < 0.0 { "back" } else { "forward" };
        effects.raise("prepare", vec![direction.into()]);
        effects.raise("begin_swipe", Vec::new());
        effects.set("swiping", true);
    }

    fn update(&mut self, along: f64, effects: &mut Effects) {
        let (lower, upper) = self.bounds();
        let progress = (self.initial + along / self.distance.max(1.0)).clamp(lower, upper);
        if progress != self.progress {
            self.progress = progress;
            effects.set("progress", progress);
            effects.raise("update_swipe", vec![progress.into()]);
        }
    }

    /// The snap point a swipe ending at `velocity` (px/ms along the axis,
    /// positive up) comes to rest on.
    fn target(&self, velocity: f64) -> f64 {
        let threshold = if self.touchpad {
            VELOCITY_THRESHOLD_TOUCHPAD
        } else {
            VELOCITY_THRESHOLD_TOUCH
        };
        let (lower, upper) = self.bounds();
        let (first, last) = (
            self.snap_points.first().copied().unwrap_or(0.0),
            self.snap_points.last().copied().unwrap_or(0.0),
        );
        let keep = |p: f64| p.clamp(lower.max(first), upper.min(last));
        if velocity.abs() < threshold {
            return keep(self.closest(self.progress));
        }
        let decel = if self.touchpad {
            DECELERATION_TOUCHPAD
        } else {
            DECELERATION_TOUCH
        };
        let slope = decel / (1.0 - decel);
        let speed = velocity.abs();
        let travel = if speed > VELOCITY_CURVE_THRESHOLD {
            let c = slope / 2.0 / PARABOLA;
            let x = speed - VELOCITY_CURVE_THRESHOLD + c;
            PARABOLA * x * x - PARABOLA * c * c + VELOCITY_CURVE_THRESHOLD * slope
        } else {
            speed * slope
        };
        let pos = (self.progress + velocity.signum() * travel / self.distance.max(1.0))
            .clamp(lower, upper);
        let initial = self.closest(self.initial);
        let previous = self
            .snap_points
            .iter()
            .copied()
            .filter(|p| *p <= pos)
            .fold(first, f64::max);
        let next = self
            .snap_points
            .iter()
            .copied()
            .filter(|p| *p >= pos)
            .fold(last, f64::min);
        let to = if (if velocity > 0.0 { previous } else { next }) == initial {
            if velocity > 0.0 { next } else { previous }
        } else {
            self.closest(pos)
        };
        keep(to)
    }

    fn finish(&mut self, velocity_px_ms: f64, effects: &mut Effects) {
        if self.phase != Phase::Swiping {
            self.phase = Phase::Idle;
            return;
        }
        let to = self.target(velocity_px_ms);
        let velocity = velocity_px_ms / self.distance.max(1.0);
        let duration = ((self.progress - to).abs() / velocity.abs().max(BASE_VELOCITY)
            * DURATION_MULTIPLIER)
            .clamp(MIN_DURATION, MAX_DURATION);
        self.phase = Phase::Idle;
        effects.set("swiping", false);
        effects.raise(
            "end_swipe",
            vec![velocity.into(), to.into(), duration.round().into()],
        );
    }

    fn remember(&mut self, ms: f64, along: f64) {
        self.history.push((ms, along));
        self.history.retain(|(t, _)| ms - t <= HISTORY_MS);
    }

    fn history_velocity(&self) -> f64 {
        match (self.history.first(), self.history.last()) {
            (Some(a), Some(b)) if b.0 > a.0 => (b.1 - a.1) / (b.0 - a.0),
            _ => 0.0,
        }
    }
}

impl Archetype for SwipeTracker {
    fn name(&self) -> &'static str {
        "SwipeTracker"
    }

    fn base(&self) -> Option<&crate::ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.push(("progress".into(), self.progress.into()));
        fields.push(("swiping".into(), (self.phase == Phase::Swiping).into()));
        fields
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let mut effects = Effects::default();
        let n = |i: usize| number(arguments.get(i)).unwrap_or(0.0);
        if !self.base.enabled && !matches!(event, "end" | "cancel" | "released" | "scroll_end") {
            return Ok(effects);
        }
        match event {
            "begin" => {
                let (dx, dy) = (n(0), n(1));
                let device = text(arguments.get(2)).unwrap_or("touch");
                if device == "mouse" && !self.allow_mouse_drag
                    || self.across(dx, dy) > self.along(dx, dy).abs()
                {
                    return Ok(effects);
                }
                self.touchpad = device == "touchpad";
                self.mouse = false;
                let along = self.along(dx, dy);
                self.begin(along, &mut effects);
                self.update(along, &mut effects);
                effects.handled = true;
            }
            "update" if self.phase == Phase::Swiping => {
                let along = self.along(n(0), n(1));
                self.update(along, &mut effects);
                effects.handled = true;
            }
            "end" => {
                let velocity = self.along(n(0), n(1)) / 1000.0;
                self.finish(velocity, &mut effects);
            }
            "cancel" => {
                if self.phase == Phase::Swiping {
                    let to = self.cancel.unwrap_or_else(|| self.closest(self.initial));
                    self.phase = Phase::Idle;
                    effects.set("swiping", false);
                    effects.raise(
                        "end_swipe",
                        vec![0.0.into(), to.into(), MIN_DURATION.into()],
                    );
                }
                self.phase = Phase::Idle;
            }
            "pressed" if self.allow_mouse_drag && self.phase != Phase::Swiping => {
                self.phase = Phase::Pending { x: n(0), y: n(1) };
                self.touchpad = false;
                self.history.clear();
            }
            "dragged" => match self.phase {
                Phase::Pending { x, y } => {
                    let (dx, dy) = (n(0) - x, n(1) - y);
                    if self.across(dx, dy) > DRAG_THRESHOLD {
                        self.phase = Phase::Idle;
                    } else if self.along(dx, dy).abs() >= DRAG_THRESHOLD {
                        self.origin = (x, y);
                        self.mouse = true;
                        let along = self.along(dx, dy);
                        self.begin(along, &mut effects);
                        self.remember(n(2), along);
                        self.update(along, &mut effects);
                        effects.handled = true;
                    }
                }
                Phase::Swiping if self.mouse => {
                    let along = self.along(n(0) - self.origin.0, n(1) - self.origin.1);
                    self.remember(n(2), along);
                    self.update(along, &mut effects);
                    effects.handled = true;
                }
                Phase::Idle | Phase::Swiping => {}
            },
            "released" if !self.mouse && self.phase == Phase::Swiping => {}
            "released" | "scroll_end" => {
                let velocity = self.history_velocity();
                self.finish(velocity, &mut effects);
            }
            "scroll" => {
                if self.phase == Phase::Idle {
                    self.touchpad = true;
                    self.scrolled = (0.0, 0.0);
                    let along = self.along(n(0), n(1));
                    if along == 0.0 || self.across(n(0), n(1)) > along.abs() {
                        return Ok(effects);
                    }
                    self.begin(along, &mut effects);
                }
                if self.phase == Phase::Swiping {
                    self.scrolled = (self.scrolled.0 + n(0), self.scrolled.1 + n(1));
                    let along = self.along(self.scrolled.0, self.scrolled.1);
                    self.remember(n(2), along);
                    self.update(along, &mut effects);
                    effects.handled = true;
                }
            }
            "shift" if self.phase == Phase::Swiping => {
                let delta = n(0);
                self.initial += delta;
                self.progress += delta;
                effects.set("progress", self.progress);
            }
            "key" | "clicked" | "pressed" | "shift" | "update" => {}
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("SwipeTracker has no event `{event}`"));
            }
        }
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        let mut effects = Effects::default();
        match field {
            "snap_points" => {
                let IpcValue::Table(table) = value else {
                    return Err("snap_points is a list of numbers".into());
                };
                let IpcTable::List(items) = table.as_ref() else {
                    return Err("snap_points is a list of numbers".into());
                };
                let mut points: Vec<f64> = items.iter().filter_map(|v| number(Some(v))).collect();
                points.sort_by(f64::total_cmp);
                points.dedup();
                if points.is_empty() {
                    return Err("snap_points wants at least one point".into());
                }
                self.snap_points = points;
            }
            "progress" => {
                let progress = expect_number(Some(value), field)?;
                if self.phase != Phase::Swiping && progress != self.progress {
                    self.progress = progress;
                    effects.set("progress", progress);
                }
            }
            "distance" => self.distance = expect_number(Some(value), field)?.max(1.0),
            "cancel_progress" => self.cancel = number(Some(value)),
            "orientation" => self.vertical = text(Some(value)) == Some("vertical"),
            "reversed" => self.reversed = expect_boolean(Some(value), field)?,
            "allow_mouse_drag" => self.allow_mouse_drag = expect_boolean(Some(value), field)?,
            "allow_long_swipes" => self.allow_long_swipes = expect_boolean(Some(value), field)?,
            "lower_overshoot" => self.lower_overshoot = expect_boolean(Some(value), field)?,
            "upper_overshoot" => self.upper_overshoot = expect_boolean(Some(value), field)?,
            _ => return Err(format!("SwipeTracker has no setting `{field}`")),
        }
        Ok(effects)
    }
}

#[cfg(test)]
#[path = "swipe_tests.rs"]
mod tests;
