//! Motion by libadwaita's names on the engine's curves and spring
//! (morf-scene's): AdwEasing's curves and AdwSpringAnimation's damped
//! spring, with the duration it estimates.
//!
//! - `easings() -> { names }`: the engine's names of AdwEasing's members,
//!   in its order; `ease(name, t) -> value`.
//! - `spring_value(spec, ms) -> value, velocity`: `spec` holds `mass`,
//!   `stiffness`, `damping_ratio` or `damping`, `value_from`, `value_to`,
//!   `initial_velocity`, `epsilon`, `clamp`.
//! - `spring_duration(spec) -> ms` (-1 when it never settles).

use std::rc::Rc;
use std::sync::Arc;

use morf_scene::{Easing, NAMED_EASINGS, Spring};
use morf_value::{IpcTable, IpcValue};

use crate::module::NativeFunction;
use crate::value::{number, text};

/// An AdwSpringAnimation's settings: the spring, where it goes from and
/// to, how fast it starts, and how it settles.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SpringAnimation {
    pub spring: Spring,
    pub from: f64,
    pub to: f64,
    pub velocity: f64,
    pub epsilon: f64,
    pub clamp: bool,
}

impl Default for SpringAnimation {
    fn default() -> Self {
        Self {
            spring: Spring::with_damping_ratio(1.0, 100.0, 1.0),
            from: 0.0,
            to: 1.0,
            velocity: 0.0,
            epsilon: 0.001,
            clamp: false,
        }
    }
}

impl SpringAnimation {
    /// Its value and velocity `ms` after it starts.
    pub fn at(&self, ms: f64) -> (f64, f64) {
        self.spring
            .at(self.from, self.to, self.velocity, ms / 1000.0)
    }

    /// How long it takes to settle within `epsilon`, in ms; `None` when it
    /// never does.
    pub fn duration(&self) -> Option<f64> {
        self.spring
            .settle_time(self.from, self.to, self.velocity, self.epsilon, self.clamp)
            .map(|seconds| seconds * 1000.0)
    }
}

fn spring_of(value: Option<&IpcValue>) -> SpringAnimation {
    let mut s = SpringAnimation::default();
    if let Some(IpcValue::Table(t)) = value
        && let IpcTable::Map(fields) = t.as_ref()
    {
        let n = |k: &str, d: f64| number(fields.get(k)).unwrap_or(d);
        let mass = n("mass", s.spring.mass).max(f64::EPSILON);
        let stiffness = n("stiffness", s.spring.stiffness).max(f64::EPSILON);
        s.spring = match number(fields.get("damping")) {
            Some(damping) => Spring {
                mass,
                stiffness,
                damping: damping.max(0.0),
            },
            None => Spring::with_damping_ratio(mass, stiffness, n("damping_ratio", 1.0).max(0.0)),
        };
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
            "easings",
            Rc::new(|_| {
                Ok(vec![list(
                    NAMED_EASINGS
                        .iter()
                        .map(|(name, _)| IpcValue::from(*name))
                        .collect(),
                )])
            }),
        ),
        (
            "ease",
            Rc::new(|arguments: Vec<IpcValue>| {
                let name = text(arguments.first()).unwrap_or("linear");
                let t = number(arguments.get(1)).unwrap_or(0.0);
                Ok(vec![Easing::named(name)?.value_at(t).into()])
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
    ]
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use morf_scene::{Behavior, Element, Physics, Scene, SpringCurve};

    use super::*;

    fn call(name: &str, arguments: Vec<IpcValue>) -> Vec<IpcValue> {
        let (_, function) = functions()
            .into_iter()
            .find(|(known, _)| *known == name)
            .unwrap();
        function(arguments).unwrap()
    }

    fn real(value: &IpcValue) -> f64 {
        number(Some(value)).unwrap()
    }

    fn spec(fields: &[(&str, f64)]) -> IpcValue {
        let map = fields
            .iter()
            .map(|(key, value)| ((*key).to_owned(), IpcValue::from(*value)))
            .collect();
        IpcValue::Table(Arc::new(IpcTable::Map(map)))
    }

    #[test]
    fn the_kit_curves_are_the_engine_curves() {
        let names = call("easings", vec![]);
        let IpcValue::Table(names) = &names[0] else {
            panic!("easings is a list")
        };
        let IpcTable::List(names) = names.as_ref() else {
            panic!("easings is a list")
        };
        assert_eq!(names.len(), NAMED_EASINGS.len());
        for (listed, (name, easing)) in names.iter().zip(NAMED_EASINGS) {
            assert_eq!(text(Some(listed)), Some(name));
            let mut scene = Scene::new();
            let item = scene.create(Element::Item);
            let behavior = Behavior::timed(Duration::from_millis(500), easing);
            scene.set_behavior(item, "x", Some(behavior)).unwrap();
            scene.assign(item, "x", 1.0).unwrap();
            for step in 0..=100 {
                let t = f64::from(step) / 100.0;
                let kit = real(&call("ease", vec![name.into(), t.into()])[0]);
                assert_eq!(kit.to_bits(), easing.value_at(t).to_bits(), "{name} at {t}");
            }
            for frame in 1..=30 {
                scene.tick_animations(Duration::from_millis(16)).unwrap();
                let t = f64::from(frame) * 16.0 / 500.0;
                let kit = real(&call("ease", vec![name.into(), t.into()])[0]);
                let engine = scene.number(item, "x").unwrap();
                assert!(
                    (engine - kit).abs() < 1e-5,
                    "{name} at {t}: {engine} against {kit}"
                );
            }
        }
        assert!(Easing::named("ease_in_out_wobble").is_err());
    }

    #[test]
    fn a_kit_spring_and_an_engine_spring_trace_one_path() {
        let (mass, stiffness, ratio) = (1.5, 220.0, 0.35);
        let damping = Spring::with_damping_ratio(mass, stiffness, ratio).damping;
        let base = [
            ("mass", mass),
            ("stiffness", stiffness),
            ("value_from", 10.0),
            ("value_to", 110.0),
        ];
        let by_ratio = spec(&[base.as_slice(), &[("damping_ratio", ratio)]].concat());
        let by_damping = spec(&[base.as_slice(), &[("damping", damping)]].concat());
        let mut scene = Scene::new();
        let item = scene.create(Element::Item);
        scene.assign(item, "x", 10.0).unwrap();
        let physics = Physics::Spring {
            mass,
            damping,
            stiffness,
            epsilon: 0.001,
        };
        scene.set_physics(item, "x", Some(physics)).unwrap();
        scene.assign(item, "x", 110.0).unwrap();
        for frame in 1..=60 {
            scene.tick_animations(Duration::from_millis(16)).unwrap();
            let ms = f64::from(frame) * 16.0;
            let engine = scene.number(item, "x").unwrap();
            for spec in [&by_ratio, &by_damping] {
                let kit = real(&call("spring_value", vec![spec.clone(), ms.into()])[0]);
                assert!(
                    (engine - kit).abs() < 1e-9,
                    "{ms} ms: {engine} against {kit}"
                );
            }
        }
    }

    #[test]
    fn a_kit_spring_on_a_node_moves_as_its_value_says() {
        let fields = [
            ("damping_ratio", 0.5),
            ("stiffness", 300.0),
            ("value_from", 10.0),
            ("value_to", 110.0),
            ("initial_velocity", 300.0),
        ];
        let kit = spring_of(Some(&spec(&fields)));
        let duration = real(&call("spring_duration", vec![spec(&fields)])[0]);
        let curve = SpringCurve {
            spring: kit.spring,
            velocity: kit.velocity / (kit.to - kit.from),
            span: duration / 1000.0,
        };
        let mut scene = Scene::new();
        let item = scene.create(Element::Item);
        scene.assign(item, "x", 10.0).unwrap();
        let behavior = Behavior::timed(
            Duration::from_secs_f64(duration / 1000.0),
            Easing::Spring(curve),
        );
        scene.set_behavior(item, "x", Some(behavior)).unwrap();
        scene.assign(item, "x", 110.0).unwrap();
        for frame in 1..=40 {
            scene.tick_animations(Duration::from_millis(16)).unwrap();
            let ms = f64::from(frame) * 16.0;
            let engine = scene.number(item, "x").unwrap();
            let value = real(&call("spring_value", vec![spec(&fields), ms.into()])[0]);
            assert!(
                (engine - value).abs() < 1e-3,
                "{ms} ms: {engine} against {value}"
            );
        }
    }

    #[test]
    fn a_spring_estimates_its_duration_and_never_settles_undamped() {
        let stiff = spec(&[("stiffness", 1000.0)]);
        let duration = real(&call("spring_duration", vec![stiff])[0]);
        assert!((200.0..400.0).contains(&duration), "{duration}");
        let loose = spec(&[("stiffness", 1000.0), ("damping_ratio", 0.0)]);
        assert_eq!(real(&call("spring_duration", vec![loose])[0]), -1.0);
    }
}
