//! Motion by libadwaita's names: AdwEasing's curves and AdwSpringAnimation's
//! damped spring, with the duration it estimates.
//!
//! - `adw_easings() -> { names }`, `adw_ease(name, t) -> value`.
//! - `spring_value(spec, ms) -> value, velocity`: `spec` holds
//!   `damping_ratio`, `mass`, `stiffness`, `value_from`, `value_to`,
//!   `initial_velocity`, `epsilon`, `clamp`.
//! - `spring_duration(spec) -> ms` (-1 when it never settles).
//! - `spring_curve(spec, step) -> ms, { values }`: the spring sampled every
//!   `step` ms until it settles.

use std::f64::consts::PI;
use std::rc::Rc;
use std::sync::Arc;

use morf_value::{IpcTable, IpcValue};

use crate::module::NativeFunction;
use crate::value::{number, text};

/// AdwEasing's members, in its order, by snake-case name.
pub const EASINGS: [&str; 35] = [
    "linear",
    "ease_in_quad",
    "ease_out_quad",
    "ease_in_out_quad",
    "ease_in_cubic",
    "ease_out_cubic",
    "ease_in_out_cubic",
    "ease_in_quart",
    "ease_out_quart",
    "ease_in_out_quart",
    "ease_in_quint",
    "ease_out_quint",
    "ease_in_out_quint",
    "ease_in_sine",
    "ease_out_sine",
    "ease_in_out_sine",
    "ease_in_expo",
    "ease_out_expo",
    "ease_in_out_expo",
    "ease_in_circ",
    "ease_out_circ",
    "ease_in_out_circ",
    "ease_in_elastic",
    "ease_out_elastic",
    "ease_in_out_elastic",
    "ease_in_back",
    "ease_out_back",
    "ease_in_out_back",
    "ease_in_bounce",
    "ease_out_bounce",
    "ease_in_out_bounce",
    "ease",
    "ease_in",
    "ease_out",
    "ease_in_out",
];

fn bounce_out(t: f64) -> f64 {
    const K: f64 = 7.5625;
    if t < 1.0 / 2.75 {
        K * t * t
    } else if t < 2.0 / 2.75 {
        let t = t - 1.5 / 2.75;
        K * t * t + 0.75
    } else if t < 2.5 / 2.75 {
        let t = t - 2.25 / 2.75;
        K * t * t + 0.9375
    } else {
        let t = t - 2.625 / 2.75;
        K * t * t + 0.984_375
    }
}

fn cubic_bezier(x1: f64, y1: f64, x2: f64, y2: f64, x: f64) -> f64 {
    let curve = |a: f64, b: f64, s: f64| {
        3.0 * a * s * (1.0 - s).powi(2) + 3.0 * b * s * s * (1.0 - s) + s.powi(3)
    };
    let (mut lo, mut hi) = (0.0, 1.0);
    for _ in 0..60 {
        let mid = (lo + hi) / 2.0;
        if curve(x1, x2, mid) < x {
            lo = mid
        } else {
            hi = mid
        }
    }
    curve(y1, y2, (lo + hi) / 2.0)
}

fn in_out(t: f64, ease_in: impl Fn(f64) -> f64) -> f64 {
    if t < 0.5 {
        ease_in(t * 2.0) / 2.0
    } else {
        1.0 - ease_in((1.0 - t) * 2.0) / 2.0
    }
}

/// An AdwEasing curve at `t` in 0..1.
pub fn ease(name: &str, t: f64) -> Option<f64> {
    let t = t.clamp(0.0, 1.0);
    let elastic_in = |t: f64, p: f64| {
        if t <= 0.0 || t >= 1.0 {
            return t;
        }
        let q = t - 1.0;
        -(2f64.powf(10.0 * q) * ((q - p / 4.0) * 2.0 * PI / p).sin())
    };
    let back = |t: f64, s: f64| t * t * ((s + 1.0) * t - s);
    let expo = |t: f64| {
        if t <= 0.0 {
            0.0
        } else {
            2f64.powf(10.0 * (t - 1.0))
        }
    };
    let circ = |t: f64| 1.0 - (1.0 - t * t).max(0.0).sqrt();
    let sine = |t: f64| 1.0 - (t * PI / 2.0).cos();
    let power = |n: i32| move |t: f64| t.powi(n);
    let out = |f: &dyn Fn(f64) -> f64| 1.0 - f(1.0 - t);
    Some(match name {
        "linear" => t,
        "ease_in_quad" => power(2)(t),
        "ease_out_quad" => out(&power(2)),
        "ease_in_out_quad" => in_out(t, power(2)),
        "ease_in_cubic" => power(3)(t),
        "ease_out_cubic" => out(&power(3)),
        "ease_in_out_cubic" => in_out(t, power(3)),
        "ease_in_quart" => power(4)(t),
        "ease_out_quart" => out(&power(4)),
        "ease_in_out_quart" => in_out(t, power(4)),
        "ease_in_quint" => power(5)(t),
        "ease_out_quint" => out(&power(5)),
        "ease_in_out_quint" => in_out(t, power(5)),
        "ease_in_sine" => sine(t),
        "ease_out_sine" => out(&sine),
        "ease_in_out_sine" => -((PI * t).cos() - 1.0) / 2.0,
        "ease_in_expo" => expo(t),
        "ease_out_expo" => {
            if t >= 1.0 {
                1.0
            } else {
                1.0 - 2f64.powf(-10.0 * t)
            }
        }
        "ease_in_out_expo" => in_out(t, expo),
        "ease_in_circ" => circ(t),
        "ease_out_circ" => out(&circ),
        "ease_in_out_circ" => in_out(t, circ),
        "ease_in_elastic" => elastic_in(t, 0.3),
        "ease_out_elastic" => 1.0 - elastic_in(1.0 - t, 0.3),
        "ease_in_out_elastic" => in_out(t, |u| elastic_in(u, 0.45)),
        "ease_in_back" => back(t, 1.701_58),
        "ease_out_back" => 1.0 - back(1.0 - t, 1.701_58),
        "ease_in_out_back" => in_out(t, |u| back(u, 1.701_58 * 1.525)),
        "ease_in_bounce" => 1.0 - bounce_out(1.0 - t),
        "ease_out_bounce" => bounce_out(t),
        "ease_in_out_bounce" => in_out(t, |u| 1.0 - bounce_out(1.0 - u)),
        "ease" => cubic_bezier(0.25, 0.1, 0.25, 1.0, t),
        "ease_in" => cubic_bezier(0.42, 0.0, 1.0, 1.0, t),
        "ease_out" => cubic_bezier(0.0, 0.0, 0.58, 1.0, t),
        "ease_in_out" => cubic_bezier(0.42, 0.0, 0.58, 1.0, t),
        _ => return None,
    })
}

/// An AdwSpringAnimation's settings.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Spring {
    pub damping_ratio: f64,
    pub mass: f64,
    pub stiffness: f64,
    pub from: f64,
    pub to: f64,
    pub velocity: f64,
    pub epsilon: f64,
    pub clamp: bool,
}

impl Default for Spring {
    fn default() -> Self {
        Self {
            damping_ratio: 1.0,
            mass: 1.0,
            stiffness: 100.0,
            from: 0.0,
            to: 1.0,
            velocity: 0.0,
            epsilon: 0.001,
            clamp: false,
        }
    }
}

impl Spring {
    fn damping(&self) -> f64 {
        self.damping_ratio * 2.0 * (self.mass * self.stiffness).sqrt()
    }

    /// The spring's value and velocity `ms` after it starts.
    pub fn at(&self, ms: f64) -> (f64, f64) {
        let t = ms / 1000.0;
        let beta = self.damping() / (2.0 * self.mass);
        let omega0 = (self.stiffness / self.mass).sqrt();
        let (x0, v0) = (self.from - self.to, self.velocity);
        let envelope = (-beta * t).exp();
        if (beta - omega0).abs() <= f64::EPSILON {
            let value = self.to + envelope * (x0 + (beta * x0 + v0) * t);
            let velocity = envelope * (-beta * t * v0 - beta * beta * t * x0 + v0);
            return (value, velocity);
        }
        if beta < omega0 {
            let omega1 = (omega0 * omega0 - beta * beta).sqrt();
            let (sin, cos) = (omega1 * t).sin_cos();
            let value = self.to + envelope * (x0 * cos + (beta * x0 + v0) / omega1 * sin);
            let velocity = envelope
                * (v0 * cos - (x0 * omega1 + (beta * beta * x0 + beta * v0) / omega1) * sin);
            return (value, velocity);
        }
        let omega2 = (beta * beta - omega0 * omega0).sqrt();
        let (sinh, cosh) = ((omega2 * t).sinh(), (omega2 * t).cosh());
        let value = self.to + envelope * (x0 * cosh + (beta * x0 + v0) / omega2 * sinh);
        let velocity =
            envelope * (v0 * cosh + (omega2 * x0 - (beta * beta * x0 + beta * v0) / omega2) * sinh);
        (value, velocity)
    }

    fn first_zero(&self) -> f64 {
        let rising = self.to > self.from;
        let mut ms = 1.0;
        while ms < 60_000.0 {
            let y = self.at(ms).0;
            let left = if rising { self.to - y } else { y - self.to };
            if left <= self.epsilon {
                return ms;
            }
            ms += 1.0;
        }
        ms
    }

    /// How long it takes to settle within `epsilon`, in ms; `None` when it
    /// never does.
    pub fn duration(&self) -> Option<f64> {
        const DELTA: f64 = 0.001;
        let beta = self.damping() / (2.0 * self.mass);
        if beta <= f64::EPSILON {
            return None;
        }
        if self.clamp {
            return Some(if (self.to - self.from).abs() <= f64::EPSILON {
                0.0
            } else {
                self.first_zero()
            });
        }
        let omega0 = (self.stiffness / self.mass).sqrt();
        let mut x = -self.epsilon.ln() / beta;
        if (beta - omega0).abs() <= f64::from(f32::EPSILON) || beta < omega0 {
            return Some(x * 1000.0);
        }
        for _ in 0..1000 {
            let y = self.at(x * 1000.0).0;
            if (self.to - y).abs() <= self.epsilon {
                break;
            }
            let slope = (self.at((x + DELTA) * 1000.0).0 - y) / DELTA;
            x = (self.to - y + slope * x) / slope;
        }
        Some(x * 1000.0)
    }
}

fn spring_of(value: Option<&IpcValue>) -> Spring {
    let mut s = Spring::default();
    if let Some(IpcValue::Table(t)) = value
        && let IpcTable::Map(fields) = t.as_ref()
    {
        let n = |k: &str, d: f64| number(fields.get(k)).unwrap_or(d);
        s.damping_ratio = n("damping_ratio", s.damping_ratio).max(0.0);
        s.mass = n("mass", s.mass).max(f64::EPSILON);
        s.stiffness = n("stiffness", s.stiffness).max(f64::EPSILON);
        s.from = n("value_from", s.from);
        s.to = n("value_to", s.to);
        s.velocity = n("initial_velocity", s.velocity);
        s.epsilon = n("epsilon", s.epsilon).max(f64::EPSILON);
        s.clamp = matches!(fields.get("clamp"), Some(IpcValue::Boolean(true)));
    }
    s
}

fn list(values: Vec<IpcValue>) -> IpcValue {
    IpcValue::Table(Arc::new(IpcTable::List(values)))
}

/// The motion functions of `morf.kit.native`.
pub(crate) fn functions() -> Vec<(&'static str, NativeFunction)> {
    vec![
        (
            "adw_easings",
            Rc::new(|_| {
                Ok(vec![list(
                    EASINGS.iter().map(|n| IpcValue::from(*n)).collect(),
                )])
            }),
        ),
        (
            "adw_ease",
            Rc::new(|arguments: Vec<IpcValue>| {
                let name = text(arguments.first()).unwrap_or("linear");
                let t = number(arguments.get(1)).unwrap_or(0.0);
                Ok(vec![
                    ease(name, t)
                        .ok_or_else(|| format!("no easing {name:?}"))?
                        .into(),
                ])
            }),
        ),
        (
            "spring_value",
            Rc::new(|arguments: Vec<IpcValue>| {
                let (value, velocity) =
                    spring_of(arguments.first()).at(number(arguments.get(1)).unwrap_or(0.0));
                Ok(vec![value.into(), velocity.into()])
            }),
        ),
        (
            "spring_duration",
            Rc::new(|arguments: Vec<IpcValue>| {
                Ok(vec![
                    spring_of(arguments.first())
                        .duration()
                        .map_or(-1.0, f64::round)
                        .into(),
                ])
            }),
        ),
        (
            "spring_curve",
            Rc::new(|arguments: Vec<IpcValue>| {
                let spring = spring_of(arguments.first());
                let step = number(arguments.get(1)).unwrap_or(16.0).max(1.0);
                let duration = spring.duration().unwrap_or(10_000.0).min(10_000.0).round();
                let mut values = Vec::new();
                let mut ms = 0.0;
                while ms < duration {
                    values.push(spring.at(ms).0.into());
                    ms += step;
                }
                values.push(spring.to.into());
                Ok(vec![duration.into(), list(values)])
            }),
        ),
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_easing_runs_from_zero_to_one() {
        for name in EASINGS {
            assert!(ease(name, 0.0).unwrap().abs() < 1e-6, "{name} starts at 0");
            assert!(
                (ease(name, 1.0).unwrap() - 1.0).abs() < 1e-6,
                "{name} ends at 1"
            );
        }
        assert!(ease("ease_out_back", 0.6).unwrap() > 1.0, "back overshoots");
        assert!(
            ease("ease_out_elastic", 0.2).unwrap() > 1.0,
            "elastic overshoots"
        );
        assert!((ease("ease_in_out_cubic", 0.5).unwrap() - 0.5).abs() < 1e-9);
        assert!(ease("wobble", 0.5).is_none());
    }

    #[test]
    fn a_critically_damped_spring_settles_without_overshoot() {
        let spring = Spring {
            stiffness: 1000.0,
            ..Spring::default()
        };
        let duration = spring.duration().unwrap();
        assert!((200.0..400.0).contains(&duration), "{duration}");
        let mut last = 0.0;
        for ms in (0..duration as i64).step_by(5) {
            let (value, _) = spring.at(ms as f64);
            assert!(value <= 1.0 + 1e-9 && value >= last - 1e-9);
            last = value;
        }
        assert!(
            (spring.at(duration).0 - 1.0).abs() < 0.01,
            "the envelope's estimate"
        );
    }

    #[test]
    fn an_underdamped_spring_overshoots_and_a_clamped_one_stops_at_its_target() {
        let spring = Spring {
            damping_ratio: 0.3,
            stiffness: 300.0,
            ..Spring::default()
        };
        let peak = (0..2000)
            .map(|ms| spring.at(ms as f64).0)
            .fold(0.0, f64::max);
        assert!(peak > 1.2, "{peak}");
        let clamped = Spring {
            clamp: true,
            ..spring
        };
        let stop = clamped.duration().unwrap();
        assert!(stop < spring.duration().unwrap());
        assert!((clamped.at(stop).0 - 1.0).abs() < 0.05);
        assert_eq!(
            Spring {
                damping_ratio: 0.0,
                ..spring
            }
            .duration(),
            None
        );
    }

    #[test]
    fn an_overdamped_spring_is_found_by_newton() {
        let spring = Spring {
            damping_ratio: 3.0,
            stiffness: 200.0,
            ..Spring::default()
        };
        let duration = spring.duration().unwrap();
        assert!((spring.at(duration).0 - 1.0).abs() <= 0.001 + 1e-6);
    }
}
