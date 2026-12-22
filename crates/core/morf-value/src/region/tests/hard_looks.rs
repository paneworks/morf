//! Corner kinds, the hard seam profiles and the grid edge, on the CPU.

use super::*;

const HALF: [f32; 2] = [20.0, 12.0];
const RADII: [f32; 4] = [6.0, 6.0, 6.0, 6.0];

fn cut(kind: Corner) -> Corners {
    Corners::all(kind)
}

/// A point in the top-right corner, given relative to the corner itself.
fn at_corner(x: f32, y: f32) -> [f32; 2] {
    [HALF[0] + x, -HALF[1] - y]
}

#[test]
fn round_corners_are_the_plain_box_bit_for_bit() {
    let mut unmixed = cut(Corner::Chamfer);
    unmixed.mix = 0.0;
    for y in -16..16 {
        for x in -24..24 {
            let point = [x as f32 + 0.5, y as f32 + 0.5];
            let plain = corners::sd_box(point, HALF, RADII);
            let round = sd_box_cut(point, HALF, RADII, &Corners::default());
            assert_eq!(plain.to_bits(), round.to_bits(), "{point:?}");
            assert_eq!(
                plain.to_bits(),
                sd_box_cut(point, HALF, RADII, &unmixed).to_bits()
            );
        }
    }
    assert_eq!(Corners::default().packed(), 0);
    assert_eq!(unmixed.packed(), 0);
}

#[test]
fn each_kind_cuts_the_corner_its_own_way() {
    let distance = |kind, x, y| sd_box_cut(at_corner(x, y), HALF, RADII, &cut(kind));
    // Just inside the corner itself: only a square keeps it.
    assert!(distance(Corner::Square, -0.5, -0.5) < 0.0);
    for kind in [Corner::Round, Corner::Chamfer, Corner::Notch, Corner::Steps] {
        assert!(distance(kind, -0.5, -0.5) > 0.0, "{kind:?}");
    }
    // The chamfer is the straight line meeting each edge the radius in.
    assert!(distance(Corner::Chamfer, -3.0, -3.0).abs() < 1e-5);
    assert!(distance(Corner::Chamfer, -3.5, -3.5) < 0.0);
    // The notch is the quarter circle of the radius about the corner.
    let on_arc = -6.0 * std::f32::consts::FRAC_1_SQRT_2;
    assert!(distance(Corner::Notch, on_arc, on_arc).abs() < 1e-4);
    assert!(distance(Corner::Notch, -4.5, -4.5) < 0.0);
    // Away from the corner every kind is the same box.
    for kind in [
        Corner::Chamfer,
        Corner::Notch,
        Corner::Square,
        Corner::Steps,
    ] {
        assert_eq!(distance(kind, -12.0, -0.5), -0.5, "{kind:?}");
    }
}

#[test]
fn a_stepped_corner_is_a_staircase_inside_the_chamfer() {
    // Three steps of two pixels: the step at column `k` from the corner's
    // start keeps everything more than `k + 1` steps below the top edge.
    let corners = Corners {
        steps: 3.0,
        ..cut(Corner::Steps)
    };
    for row in 0..6 {
        for column in 0..6 {
            let (x, y) = (column as f32 + 0.5, row as f32 + 0.5);
            let step = (x / 2.0).floor();
            let kept = y > (step + 1.0) * 2.0;
            let d = sd_box_cut(at_corner(x - 6.0, -y), HALF, RADII, &corners);
            assert_eq!(d < 0.0, kept, "({x}, {y}) is {d}");
        }
    }
    // A fractional count is the two whole staircases blended as fields.
    let at = at_corner(-2.3, -1.1);
    let steps = |steps| {
        let corners = Corners {
            steps,
            ..cut(Corner::Steps)
        };
        sd_box_cut(at, HALF, RADII, &corners)
    };
    assert!((steps(2.5) - (steps(2.0) + steps(3.0)) / 2.0).abs() < 1e-5);
}

#[test]
fn corner_mix_moves_a_round_corner_into_its_kind_and_kinds_go_per_corner() {
    let point = at_corner(-1.0, -1.0);
    let round = sd_box_cut(point, HALF, RADII, &Corners::default());
    let chamfer = sd_box_cut(point, HALF, RADII, &cut(Corner::Chamfer));
    let half_way = Corners {
        mix: 0.5,
        ..cut(Corner::Chamfer)
    };
    let mixed = sd_box_cut(point, HALF, RADII, &half_way);
    assert!((mixed - (round + chamfer) / 2.0).abs() < 1e-5);
    // Only the top-right corner is cut; the others stay round.
    let one = Corners {
        kinds: [Corner::Round, Corner::Chamfer, Corner::Round, Corner::Round],
        ..Corners::default()
    };
    assert_eq!(sd_box_cut(point, HALF, RADII, &one), chamfer);
    let bottom_left = [-HALF[0] + 1.0, HALF[1] - 1.0];
    assert_eq!(
        sd_box_cut(bottom_left, HALF, RADII, &one),
        sd_box_cut(bottom_left, HALF, RADII, &Corners::default())
    );
    let packed = Corners {
        kinds: [
            Corner::Chamfer,
            Corner::Round,
            Corner::Steps,
            Corner::Square,
        ],
        ..Corners::default()
    };
    assert_eq!(packed.packed(), 1 | 4 << 6 | 3 << 9);
    assert_eq!(Corner::parse("notch"), Some(Corner::Notch));
    assert_eq!(Corner::parse("bevel"), None);
}

#[test]
fn a_clickable_box_follows_its_corner_kind() {
    let region = |kind| Region {
        rect: Rect {
            x: 0,
            y: 0,
            width: 20,
            height: 20,
        },
        params: ShapeParams {
            radii: [8.0; 4],
            corners: cut(kind),
            ..ShapeParams::default()
        },
        ..Region::default()
    };
    let covered = |kind, x, y| {
        build(20, 20, &[region(kind)]).unwrap().iter().any(|rect| {
            x >= rect.x && x < rect.x + rect.width && y >= rect.y && y < rect.y + rect.height
        })
    };
    assert!(covered(Corner::Square, 0, 0));
    assert!(!covered(Corner::Chamfer, 2, 2));
    assert!(covered(Corner::Chamfer, 4, 4));
    assert!(!covered(Corner::Notch, 4, 4));
    assert!(!Shape::Box.fills_box(&ShapeParams {
        corners: cut(Corner::Chamfer),
        ..ShapeParams::default()
    }));
}

/// Two half-planes meeting square at the origin, joined by a smooth union:
/// the corner they leave open is the quadrant `x > 0, y > 0`.
fn joint(profile: BlendProfile, x: f32, y: f32, steps: f32) -> f32 {
    combine_profiled(Operation::SmoothUnion, profile, x, y, 8.0, steps)
}

#[test]
fn a_chamfer_seam_is_a_straight_line_across_the_blend() {
    assert!(joint(BlendProfile::Chamfer, 4.0, 4.0, 1.0).abs() < 1e-5);
    assert!(joint(BlendProfile::Chamfer, 3.5, 3.5, 1.0) < 0.0);
    assert!(joint(BlendProfile::Chamfer, 4.5, 4.5, 1.0) > 0.0);
    // Outside the band the two edges are where they were.
    assert_eq!(joint(BlendProfile::Chamfer, -2.0, 30.0, 1.0), -2.0);
    // Its intersection is the union of the outsides turned inside out.
    let intersect = combine_profiled(
        Operation::SmoothIntersect,
        BlendProfile::Chamfer,
        -3.0,
        -2.0,
        8.0,
        1.0,
    );
    assert_eq!(intersect, -joint(BlendProfile::Chamfer, 3.0, 2.0, 1.0));
}

#[test]
fn a_stairs_seam_fills_the_corner_with_its_steps() {
    // Two steps of four pixels: below four, out to eight; above, out to four.
    for row in 0..8 {
        for column in 0..8 {
            let (x, y) = (column as f32 + 0.5, row as f32 + 0.5);
            let filled = if y < 4.0 { x < 8.0 } else { x < 4.0 };
            assert_eq!(
                joint(BlendProfile::Stairs, x, y, 2.0) < 0.0,
                filled,
                "({x}, {y})"
            );
        }
    }
    assert_eq!(joint(BlendProfile::Stairs, -2.0, 30.0, 2.0), -2.0);
}

#[test]
fn a_groove_cuts_a_channel_into_the_joint_and_nothing_else() {
    // Into the corner along the diagonal, as deep as the blend.
    assert!(joint(BlendProfile::Groove, -2.0, -2.0, 1.0) > 0.0);
    assert!(joint(BlendProfile::Groove, -9.0, -9.0, 1.0) < 0.0);
    // Off the diagonal it is inside where the hard union is, never claiming
    // to be deeper than it, and outside it is the hard union.
    let off = joint(BlendProfile::Groove, -20.0, 1.0, 1.0);
    assert!((-20.0..0.0).contains(&off), "{off}");
    assert_eq!(joint(BlendProfile::Groove, 3.0, 5.0, 1.0), 3.0);
}

#[test]
fn hard_operations_ignore_every_profile() {
    for profile in [
        BlendProfile::Chamfer,
        BlendProfile::Stairs,
        BlendProfile::Groove,
    ] {
        for operation in [
            Operation::Union,
            Operation::Subtract,
            Operation::Intersect,
            Operation::Xor,
        ] {
            assert_eq!(
                combine_profiled(operation, profile, -1.5, 2.5, 8.0, 3.0),
                combine(operation, -1.5, 2.5, 8.0)
            );
        }
        assert_eq!(BlendProfile::parse(profile.name()), Some(profile));
    }
}

#[test]
fn a_grid_edge_evaluates_every_pixel_at_its_cell_centre() {
    assert_eq!(snap_to_grid([0.5, 0.5], 3.0), [1.5, 1.5]);
    assert_eq!(snap_to_grid([4.2, -0.5], 3.0), [4.5, -1.5]);
    assert_eq!(snap_to_grid([7.5, 2.5], 1.0), [7.5, 2.5]);
    assert_eq!(snap_to_grid([7.3, 2.1], 0.0), [7.3, 2.1]);
    assert_eq!(EdgeMode::parse("grid", 3.0), Some(EdgeMode::Grid(3.0)));
    assert_eq!(EdgeMode::parse("grid", 0.0), Some(EdgeMode::Hard));
    assert_eq!(EdgeMode::parse("jagged", 3.0), None);
    assert!(EdgeMode::Smooth.antialiased() && !EdgeMode::Grid(2.0).antialiased());
    assert_eq!(EdgeMode::Grid(2.0).snap([0.2, 3.9], [9.0, 9.0]), [1.0, 3.0]);
    // A grid of the field's own starts at its corner.
    assert_eq!(
        EdgeMode::Pixel(2.0).snap([5.2, 8.9], [5.0, 7.0]),
        [6.0, 8.0]
    );
    assert_eq!(EdgeMode::parse("pixel", 2.0), Some(EdgeMode::Pixel(2.0)));
}
