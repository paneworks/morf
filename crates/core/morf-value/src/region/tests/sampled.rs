//! Regions sampled finer than a logical pixel, for outputs at a scale.

use super::*;

fn chamfered(size: i32, radius: f32) -> Region {
    Region {
        rect: Rect {
            x: 0,
            y: 0,
            width: size,
            height: size,
        },
        params: ShapeParams {
            radii: [radius; 4],
            corners: Corners::all(Corner::Chamfer),
            ..ShapeParams::default()
        },
        ..Region::default()
    }
}

fn covered(rects: &[Rect], x: i32, y: i32) -> bool {
    rects.iter().any(|rect| {
        x >= rect.x && y >= rect.y && x < rect.x + rect.width && y < rect.y + rect.height
    })
}

fn area(rects: &[Rect]) -> i32 {
    rects.iter().map(|rect| rect.width * rect.height).sum()
}

#[test]
fn the_output_scale_picks_the_samples() {
    assert_eq!(samples_for_scale(120), 1);
    assert_eq!(samples_for_scale(150), 2);
    assert_eq!(samples_for_scale(240), 2);
    assert_eq!(samples_for_scale(300), 3);
    assert_eq!(samples_for_scale(1200), 4);
}

#[test]
fn one_sample_is_the_plain_build() {
    let regions = [chamfered(20, 8.0)];
    assert_eq!(
        build_sampled(20, 20, &regions, 1).unwrap(),
        build(20, 20, &regions).unwrap()
    );
}

#[test]
fn a_chamfered_corner_is_cut_and_finer_samples_keep_its_edge() {
    let regions = [chamfered(20, 7.3)];
    let coarse = build(20, 20, &regions).unwrap();
    let fine = build_sampled(20, 20, &regions, 2).unwrap();
    // The cut corner is out at either scale, the middle in.
    for rects in [&coarse, &fine] {
        assert!(!covered(rects, 0, 0) && !covered(rects, 19, 19));
        assert!(covered(rects, 10, 10) && covered(rects, 8, 0));
    }
    // Finer samples reach the pixels the cut only grazes: never fewer.
    assert!(
        area(&fine) > area(&coarse),
        "{} {}",
        area(&fine),
        area(&coarse)
    );
    for y in 0..20 {
        for x in 0..20 {
            assert!(!covered(&coarse, x, y) || covered(&fine, x, y), "{x},{y}");
        }
    }
}

#[test]
fn a_subtraction_takes_out_only_what_it_covers_whole() {
    let hole = Region {
        rect: Rect {
            x: 4,
            y: 4,
            width: 4,
            height: 4,
        },
        shape: Shape::Circle,
        operation: Operation::Subtract,
        ..Region::default()
    };
    let regions = [Region {
        rect: Rect {
            x: 0,
            y: 0,
            width: 12,
            height: 12,
        },
        children: vec![hole],
        ..Region::default()
    }];
    let fine = build_sampled(12, 12, &regions, 3).unwrap();
    assert!(!covered(&fine, 5, 5) && !covered(&fine, 6, 6));
    assert!(covered(&fine, 3, 3) && covered(&fine, 0, 11));
    assert!(area(&fine) > area(&build(12, 12, &regions).unwrap()) - 16);
}

#[test]
fn steps_noise_and_repeats_scale_with_the_samples() {
    let stepped = Region {
        params: ShapeParams {
            radii: [9.0; 4],
            corners: Corners {
                steps: 3.0,
                ..Corners::all(Corner::Steps)
            },
            ..ShapeParams::default()
        },
        ..chamfered(30, 9.0)
    };
    let fine = build_sampled(30, 30, &[stepped], 2).unwrap();
    // The outer corner of the first step is in, the cell beyond it out.
    assert!(!covered(&fine, 0, 0) && !covered(&fine, 1, 1));
    assert!(covered(&fine, 3, 7) && covered(&fine, 15, 15));
    let repeated = Region {
        params: ShapeParams {
            modifiers: Modifiers {
                repeat_cell: 4.0,
                repeat_gap: 4.0,
                ..Modifiers::default()
            },
            ..ShapeParams::default()
        },
        ..chamfered(28, 0.0)
    };
    let rects = build_sampled(28, 28, &[repeated], 2).unwrap();
    // Copies four across, four apart: a gap between two copies is out.
    assert!(covered(&rects, 2, 2) && !covered(&rects, 6, 2));
}
