use std::sync::Arc;

use super::*;

fn tracker(points: &[f64], at: f64) -> SwipeTracker {
    let mut t = SwipeTracker::new();
    let list = points.iter().map(|p| IpcValue::Number(*p)).collect();
    t.configure(
        "snap_points",
        &IpcValue::Table(Arc::new(IpcTable::List(list))),
    )
    .unwrap();
    t.configure("progress", &at.into()).unwrap();
    t.configure("distance", &400.0.into()).unwrap();
    t
}

fn ended(effects: &Effects) -> Option<(f64, f64)> {
    effects
        .signals
        .iter()
        .find(|(n, _)| n == "end_swipe")
        .map(|(_, a)| (number(a.first()).unwrap(), number(a.get(1)).unwrap()))
}

fn swipe(t: &mut SwipeTracker, dx: f64, vx: f64) -> f64 {
    t.handle("begin", &[(dx.signum() * 10.0).into(), 0.0.into()])
        .unwrap();
    t.handle("update", &[dx.into(), 0.0.into()]).unwrap();
    ended(&t.handle("end", &[vx.into(), 0.0.into()]).unwrap())
        .unwrap()
        .1
}

#[test]
fn a_slow_release_rests_on_the_nearest_snap_point() {
    let mut t = tracker(&[0.0, 1.0, 2.0], 1.0);
    assert_eq!(swipe(&mut t, -120.0, 0.0), 1.0, "under half way goes back");
    let mut t = tracker(&[0.0, 1.0, 2.0], 1.0);
    assert_eq!(swipe(&mut t, -260.0, 0.0), 2.0, "past half way goes on");
}

#[test]
fn a_fling_goes_one_snap_point_on_however_short() {
    let mut t = tracker(&[0.0, 1.0, 2.0], 1.0);
    assert_eq!(swipe(&mut t, -40.0, -900.0), 2.0);
    let mut t = tracker(&[0.0, 1.0, 2.0], 1.0);
    assert_eq!(swipe(&mut t, 40.0, 900.0), 0.0);
}

#[test]
fn without_long_swipes_a_fast_fling_stops_at_the_neighbour() {
    let mut t = tracker(&[0.0, 1.0, 2.0, 3.0, 4.0], 1.0);
    assert_eq!(swipe(&mut t, -300.0, -6000.0), 2.0);
    let mut t = tracker(&[0.0, 1.0, 2.0, 3.0, 4.0], 1.0);
    t.configure("allow_long_swipes", &true.into()).unwrap();
    assert!(swipe(&mut t, -300.0, -6000.0) > 2.0);
}

#[test]
fn progress_stays_in_its_bounds_unless_it_may_overshoot() {
    let mut t = tracker(&[0.0, 1.0], 1.0);
    t.handle("begin", &[(-10.0).into(), 0.0.into()]).unwrap();
    t.handle("update", &[(-800.0).into(), 0.0.into()]).unwrap();
    assert_eq!(t.progress, 1.0);
    t.configure("upper_overshoot", &true.into()).unwrap();
    t.handle("update", &[(-200.0).into(), 0.0.into()]).unwrap();
    assert_eq!(t.progress, 1.5);
}

#[test]
fn a_back_swipe_is_prepared_as_back_and_mirrors_right_to_left() {
    let mut t = tracker(&[0.0, 1.0], 1.0);
    let effects = t.handle("begin", &[30.0.into(), 2.0.into()]).unwrap();
    assert!(
        effects
            .signals
            .contains(&("prepare".into(), vec!["back".into()]))
    );
    let mut t = tracker(&[0.0, 1.0], 0.0);
    t.configure("mirrored", &true.into()).unwrap();
    let effects = t.handle("begin", &[30.0.into(), 0.0.into()]).unwrap();
    assert!(
        effects
            .signals
            .contains(&("prepare".into(), vec!["forward".into()]))
    );
}

#[test]
fn a_mouse_needs_permission_and_a_drag_past_the_threshold() {
    let mut t = tracker(&[0.0, 1.0], 1.0);
    t.handle("pressed", &[100.0.into(), 100.0.into(), 0.0.into()])
        .unwrap();
    assert!(
        !t.handle("dragged", &[160.0.into(), 100.0.into(), 10.0.into()])
            .unwrap()
            .handled
    );
    t.configure("allow_mouse_drag", &true.into()).unwrap();
    t.handle("pressed", &[100.0.into(), 100.0.into(), 0.0.into()])
        .unwrap();
    assert!(
        !t.handle("dragged", &[110.0.into(), 100.0.into(), 10.0.into()])
            .unwrap()
            .handled
    );
    assert!(
        t.handle("dragged", &[300.0.into(), 100.0.into(), 60.0.into()])
            .unwrap()
            .handled
    );
    let to = ended(&t.handle("released", &[70.0.into()]).unwrap())
        .unwrap()
        .1;
    assert_eq!(to, 0.0);
}

#[test]
fn a_cancel_returns_to_its_cancel_progress_and_a_shift_moves_the_swipe() {
    let mut t = tracker(&[0.0, 1.0, 2.0], 1.0);
    t.handle("begin", &[(-10.0).into(), 0.0.into()]).unwrap();
    t.handle("update", &[(-100.0).into(), 0.0.into()]).unwrap();
    t.handle("shift", &[(-1.0).into()]).unwrap();
    assert_eq!(t.progress, 0.25);
    assert_eq!(ended(&t.handle("cancel", &[]).unwrap()).unwrap().1, 0.0);
    let mut t = tracker(&[0.0, 1.0], 1.0);
    t.configure("cancel_progress", &0.5.into()).unwrap();
    t.handle("begin", &[(-10.0).into(), 0.0.into()]).unwrap();
    assert_eq!(ended(&t.handle("cancel", &[]).unwrap()).unwrap().1, 0.5);
}

#[test]
fn a_vertical_tracker_ignores_a_sideways_pan() {
    let mut t = tracker(&[0.0, 1.0], 0.0);
    t.configure("orientation", &"vertical".into()).unwrap();
    assert!(
        !t.handle("begin", &[40.0.into(), 5.0.into()])
            .unwrap()
            .handled
    );
    assert!(
        t.handle("begin", &[2.0.into(), (-40.0).into()])
            .unwrap()
            .handled
    );
}
