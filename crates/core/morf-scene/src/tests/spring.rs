use super::*;

const SPRING: Spring = Spring {
    mass: 1.0,
    stiffness: 180.0,
    damping: 18.0,
};

fn physics(spring: Spring) -> Physics {
    Physics::Spring {
        mass: spring.mass,
        damping: spring.damping,
        stiffness: spring.stiffness,
        epsilon: 0.001,
    }
}

#[test]
fn a_physics_spring_follows_the_closed_form_path() {
    let mut scene = Scene::new();
    let item = scene.create(Element::Item);
    scene.set_physics(item, "x", Some(physics(SPRING))).unwrap();
    scene.assign(item, "x", 100.0).unwrap();
    for frame in 1..=40 {
        scene.tick_animations(Duration::from_millis(16)).unwrap();
        let (expected, _) = SPRING.at(0.0, 100.0, 0.0, f64::from(frame) * 0.016);
        let x = scene.number(item, "x").unwrap();
        assert!(
            (x - expected).abs() < 1e-9,
            "frame {frame}: {x} against {expected}"
        );
    }
}

#[test]
fn damping_and_its_ratio_name_one_spring() {
    let spring = Spring::with_damping_ratio(2.0, 300.0, 0.4);
    assert!((spring.damping - 0.4 * 2.0 * 600f64.sqrt()).abs() < 1e-12);
    assert!((spring.damping_ratio() - 0.4).abs() < 1e-12);
    let by_damping = Spring {
        damping: spring.damping,
        ..spring
    };
    assert_eq!(
        by_damping.at(0.0, 1.0, 3.0, 0.2),
        spring.at(0.0, 1.0, 3.0, 0.2)
    );
}

#[test]
fn a_spring_curve_on_a_tween_moves_as_the_physics_spring() {
    let easing = Easing::Spring(SpringCurve::settling(SPRING, 0.0, 0.001, false));
    let duration = easing.natural_duration().unwrap();
    let mut scene = Scene::new();
    let tweened = scene.create(Element::Item);
    let sprung = scene.create(Element::Item);
    scene
        .set_behavior(tweened, "x", Some(Behavior::timed(duration, easing)))
        .unwrap();
    scene
        .set_physics(sprung, "x", Some(physics(SPRING)))
        .unwrap();
    scene.assign(tweened, "x", 100.0).unwrap();
    scene.assign(sprung, "x", 100.0).unwrap();
    for frame in 1..=30 {
        scene.tick_animations(Duration::from_millis(16)).unwrap();
        let (a, b) = (
            scene.number(tweened, "x").unwrap(),
            scene.number(sprung, "x").unwrap(),
        );
        assert!((a - b).abs() < 1e-3, "frame {frame}: {a} against {b}");
    }
}

#[test]
fn every_named_curve_runs_zero_to_one_and_is_what_a_tween_follows() {
    for (name, easing) in NAMED_EASINGS {
        assert_eq!(Easing::named(name), Ok(easing));
        assert!(easing.value_at(0.0).abs() < 1e-9, "{name} starts at 0");
        assert!(
            (easing.value_at(1.0) - 1.0).abs() < 1e-9,
            "{name} ends at 1"
        );
        let mut scene = Scene::new();
        let item = scene.create(Element::Item);
        let behavior = Behavior::timed(Duration::from_millis(400), easing);
        scene.set_behavior(item, "x", Some(behavior)).unwrap();
        scene.assign(item, "x", 100.0).unwrap();
        for frame in 1..25 {
            scene.tick_animations(Duration::from_millis(16)).unwrap();
            let expected = 100.0 * easing.value_at(f64::from(frame) * 16.0 / 400.0);
            let x = scene.number(item, "x").unwrap();
            assert!(
                (x - expected).abs() < 1e-3,
                "{name} at frame {frame}: {x}, not {expected}"
            );
        }
    }
    assert!(Easing::OutBack.value_at(0.6) > 1.0, "back overshoots");
    assert!(Easing::OutElastic.value_at(0.2) > 1.0, "elastic overshoots");
    assert!((Easing::InOutCubic.value_at(0.5) - 0.5).abs() < 1e-9);
    assert!((Easing::named("ease").unwrap().value_at(0.5) - 0.8024).abs() < 1e-3);
    assert!(Easing::named("wobble").is_err());
    assert_eq!(
        Easing::named("steps(3, start)"),
        Ok(Easing::Steps {
            count: 3,
            start: true
        })
    );
}

#[test]
fn a_critically_damped_spring_settles_without_overshoot() {
    let spring = Spring::with_damping_ratio(1.0, 1000.0, 1.0);
    let settle = spring.settle_time(0.0, 1.0, 0.0, 0.001, false).unwrap();
    assert!((0.2..0.4).contains(&settle), "{settle}");
    let mut last = 0.0;
    for ms in (0..(settle * 1000.0) as i64).step_by(5) {
        let (value, _) = spring.at(0.0, 1.0, 0.0, ms as f64 / 1000.0);
        assert!(value <= 1.0 + 1e-9 && value >= last - 1e-9);
        last = value;
    }
    assert!((spring.at(0.0, 1.0, 0.0, settle).0 - 1.0).abs() < 0.01);
}

#[test]
fn an_underdamped_spring_overshoots_and_a_clamped_one_stops_at_its_target() {
    let spring = Spring::with_damping_ratio(1.0, 300.0, 0.3);
    let peak = (0..2000)
        .map(|ms| spring.at(0.0, 1.0, 0.0, f64::from(ms) / 1000.0).0)
        .fold(0.0, f64::max);
    assert!(peak > 1.2, "{peak}");
    let free = spring.settle_time(0.0, 1.0, 0.0, 0.001, false).unwrap();
    let stop = spring.settle_time(0.0, 1.0, 0.0, 0.001, true).unwrap();
    assert!(stop < free);
    assert!((spring.at(0.0, 1.0, 0.0, stop).0 - 1.0).abs() < 0.05);
    let undamped = Spring::with_damping_ratio(1.0, 300.0, 0.0);
    assert_eq!(undamped.settle_time(0.0, 1.0, 0.0, 0.001, false), None);
}

#[test]
fn an_overdamped_spring_is_found_by_newton_and_stays_finite() {
    let spring = Spring::with_damping_ratio(1.0, 200.0, 3.0);
    let settle = spring.settle_time(0.0, 1.0, 0.0, 0.001, false).unwrap();
    assert!((spring.at(0.0, 1.0, 0.0, settle).0 - 1.0).abs() <= 0.001 + 1e-6);
    let creeping = Spring::with_damping_ratio(1.0, 100.0, 50.0);
    let (value, velocity) = creeping.at(0.0, 1.0, 0.0, 30.0);
    assert!(
        value.is_finite() && velocity.is_finite(),
        "{value} {velocity}"
    );
}
