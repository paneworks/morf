use super::*;

fn square(left: f32, bottom: f32, size: f32, clockwise: bool) -> Vec<Step> {
    let (right, top) = (left + size, bottom + size);
    let corners = if clockwise {
        [(left, bottom), (left, top), (right, top), (right, bottom)]
    } else {
        [(left, bottom), (right, bottom), (right, top), (left, top)]
    };
    let mut steps = vec![Step::Move(corners[0].0, corners[0].1)];
    steps.extend(corners[1..].iter().map(|(x, y)| Step::Line(*x, *y)));
    steps.push(Step::Close);
    steps
}

fn circle(radius: f32) -> Vec<Step> {
    let k = radius * 0.552_284_8;
    vec![
        Step::Move(radius, 0.0),
        Step::Cubic(radius, k, k, radius, 0.0, radius),
        Step::Cubic(-k, radius, -radius, k, -radius, 0.0),
        Step::Cubic(-radius, -k, -k, -radius, 0.0, -radius),
        Step::Cubic(k, -radius, radius, -k, radius, 0.0),
        Step::Close,
    ]
}

fn placed(half: f32) -> Placement {
    Placement {
        frame: None,
        half: (half, half),
    }
}

#[test]
fn a_square_is_its_four_corners() {
    let fitted = fit(&square(0.0, 0.0, 10.0, false), placed(5.0), 0.1, None);
    assert_eq!(fitted.loops.len(), 1);
    let body = &fitted.loops[0];
    assert_eq!(body.points.len(), 4);
    assert_eq!(body.holes, Some(0));
    assert_eq!((body.low, body.high), ((-5.0, -5.0), (5.0, 5.0)));
}

#[test]
fn a_circle_stays_within_its_tolerance_and_coarser_is_fewer_points() {
    for tolerance in [0.05, 0.25, 1.0] {
        let fitted = fit(&circle(10.0), placed(20.0), tolerance, None);
        let points = &fitted.loops[0].points;
        for (index, point) in points.iter().enumerate() {
            let next = points[(index + 1) % points.len()];
            let middle = ((point.0 + next.0) / 2.0, (point.1 + next.1) / 2.0);
            assert!(
                (point.0.hypot(point.1) - 20.0).abs() <= tolerance,
                "{point:?}"
            );
            assert!(
                (middle.0.hypot(middle.1) - 20.0).abs() <= tolerance * 1.01,
                "{middle:?}"
            );
        }
    }
    let fine = fit(&circle(10.0), placed(20.0), 0.05, None).loops[0]
        .points
        .len();
    let coarse = fit(&circle(10.0), placed(20.0), 1.0, None).loops[0]
        .points
        .len();
    assert!(
        coarse < fine,
        "{coarse} points at 1px against {fine} at 0.05px"
    );
}

#[test]
fn a_frame_places_the_canvas_rather_than_the_outline() {
    let steps = square(2.0, 2.0, 4.0, false);
    let frame = Placement {
        frame: Some([0.0, 0.0, 16.0, 16.0]),
        half: (8.0, 8.0),
    };
    let fitted = fit(&steps, frame, 0.1, None);
    assert_eq!(
        (fitted.loops[0].low, fitted.loops[0].high),
        ((-6.0, 2.0), (-2.0, 6.0))
    );
}

#[test]
fn a_chamfer_meets_each_edge_one_radius_from_the_corner() {
    let cut = Cut::new(CutKind::Chamfer, 2.0);
    let fitted = fit(&square(0.0, 0.0, 10.0, false), placed(5.0), 0.1, Some(cut));
    let points = &fitted.loops[0].points;
    assert_eq!(points.len(), 8);
    for point in points {
        let on_edge = point.0.abs() == 5.0 || point.1.abs() == 5.0;
        let off_corner = (point.0.abs() - 3.0).abs() < 1e-4 || (point.1.abs() - 3.0).abs() < 1e-4;
        assert!(on_edge && off_corner, "{point:?}");
    }
    assert!((fitted.distance((5.0, 5.0)) - 2.0_f32.sqrt()).abs() < 1e-3);
}

#[test]
fn a_round_cut_is_an_arc_of_the_radius_and_steps_climb_the_chamfer() {
    let round = Cut::new(CutKind::Round, 3.0);
    let fitted = fit(
        &square(0.0, 0.0, 10.0, false),
        placed(5.0),
        0.05,
        Some(round),
    );
    for point in &fitted.loops[0].points {
        let corner = (point.0.signum() * 2.0, point.1.signum() * 2.0);
        if point.0.abs() > 2.0 && point.1.abs() > 2.0 {
            let away = (point.0 - corner.0).hypot(point.1 - corner.1);
            assert!(
                (away - 3.0).abs() < 1e-3,
                "{point:?} is {away} from {corner:?}"
            );
        }
    }
    let steps = Cut::new(CutKind::Steps(3), 3.0);
    let fitted = fit(
        &square(0.0, 0.0, 10.0, false),
        placed(5.0),
        0.05,
        Some(steps),
    );
    assert_eq!(fitted.loops[0].points.len(), 4 * 7);
    for point in &fitted.loops[0].points {
        let past = point.0.abs() + point.1.abs();
        assert!(past <= 7.0 + 1e-4, "{point:?} is beyond the chamfer");
    }
}

#[test]
fn a_notch_scoops_the_corner_out() {
    let notch = Cut::new(CutKind::Notch, 3.0);
    let fitted = fit(
        &square(0.0, 0.0, 10.0, false),
        placed(5.0),
        0.05,
        Some(notch),
    );
    assert!(fitted.distance((4.0, 4.0)) > 0.0);
    assert!(fitted.distance((1.0, 1.0)) < 0.0);
    assert!((fitted.distance((5.0, 5.0)) - 3.0).abs() < 0.06);
}

#[test]
fn a_mixed_cut_lies_between_the_round_one_and_its_kind() {
    let cut = |kind, mix| {
        let cut = Cut {
            mix,
            ..Cut::new(kind, 3.0)
        };
        fit(&square(0.0, 0.0, 10.0, false), placed(5.0), 0.05, Some(cut))
    };
    assert_eq!(cut(CutKind::Chamfer, 0.0), cut(CutKind::Round, 1.0));
    assert_eq!(cut(CutKind::Chamfer, 1.0), cut(CutKind::Chamfer, 2.0));
    // Halfway along the diagonal from the arc (4.12) to the chamfer (3.5).
    let halfway = cut(CutKind::Chamfer, 0.5).distance((3.81, 3.81));
    assert!(halfway.abs() < 0.1, "{halfway}");
    // And from the arc to the sharp corner (5.0).
    let halfway = cut(CutKind::Square, 0.5).distance((4.56, 4.56));
    assert!(halfway.abs() < 0.1, "{halfway}");
}

#[test]
fn holes_follow_their_body_and_an_island_in_a_hole_is_a_body() {
    let mut steps = square(0.0, 0.0, 30.0, false);
    steps.extend(square(5.0, 5.0, 20.0, true));
    steps.extend(square(10.0, 10.0, 10.0, false));
    let fitted = fit(&steps, placed(15.0), 0.1, None);
    let holes: Vec<_> = fitted.loops.iter().map(|each| each.holes).collect();
    assert_eq!(holes, vec![Some(1), None, Some(0)]);
    assert!(fitted.distance((0.0, 0.0)) < 0.0, "the island is filled");
    assert!(fitted.distance((7.0, 0.0)) > 0.0, "the hole is empty");
    assert!(fitted.distance((12.5, 0.0)) < 0.0, "the ring is filled");
    assert!(fitted.distance((20.0, 0.0)) > 0.0, "outside is empty");
}

#[test]
fn a_loop_is_filled_as_the_nonzero_rule_fills_it_whichever_way_it_winds() {
    let mut steps = square(0.0, 0.0, 30.0, false);
    steps.extend(square(5.0, 5.0, 20.0, true));
    steps.extend(square(10.0, 10.0, 10.0, true));
    let fitted = fit(&steps, placed(15.0), 0.1, None);
    assert!(
        fitted.distance((0.0, 0.0)) < 0.0,
        "a reversed island is filled"
    );
    let mut steps = square(0.0, 0.0, 30.0, false);
    steps.extend(square(10.0, 10.0, 10.0, true));
    let fitted = fit(&steps, placed(15.0), 0.1, None);
    assert!(
        fitted.distance((0.0, 0.0)) > 0.0,
        "a reversed loop in a body unwinds it"
    );
    let mut steps = square(0.0, 0.0, 30.0, false);
    steps.extend(square(10.0, 10.0, 10.0, false));
    let fitted = fit(&steps, placed(15.0), 0.1, None);
    assert!(
        fitted.distance((0.0, 0.0)) < -4.0,
        "a loop wound with its body is buried"
    );
}

#[test]
fn overlapping_bodies_join_without_a_seam() {
    let mut steps = square(0.0, 0.0, 10.0, false);
    steps.extend(square(5.0, 0.0, 10.0, false));
    let fitted = fit(&steps, placed(7.5), 0.1, None);
    assert_eq!(fitted.loops.len(), 2);
    let inside = fitted.distance((0.0, 0.0));
    assert!(inside < -2.0, "the buried edge is no edge: {inside}");
}
