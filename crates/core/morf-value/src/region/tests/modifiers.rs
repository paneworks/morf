//! Noise, repetition and jitter on the CPU: the twins a click is tested by.

use super::*;

fn repeated(cell: f32, gap: f32) -> ShapeParams {
    ShapeParams {
        modifiers: Modifiers {
            repeat_cell: cell,
            repeat_gap: gap,
            ..Modifiers::default()
        },
        ..ShapeParams::default()
    }
}

#[test]
fn the_hash_is_whole_numbers_and_stays_put() {
    let values = [hash3(0, 0, 0), hash3(1, 0, 0), hash3(-7, 13, 255)];
    for value in values {
        assert!((0.0..1.0).contains(&value), "{value}");
        // Twenty-four bits, so the value is exact in `f32` on either side.
        assert_eq!((value * 16_777_216.0).fract(), 0.0);
    }
    assert_ne!(values[0], values[1]);
    assert_eq!(hash3(-7, 13, 255).to_bits(), values[2].to_bits());
}

#[test]
fn noise_is_bounded_smooth_and_wraps_in_time() {
    let mut last = noise3([0.0, 0.37, 1.5]);
    for step in 1..400 {
        let x = step as f32 * 0.01;
        let value = noise3([x, 0.37, 1.5]);
        assert!((-1.0..=1.0).contains(&value), "{value}");
        assert!((value - last).abs() < 0.08, "a jump at {x}");
        last = value;
    }
    for z in [0.25_f32, 3.5, 254.75] {
        let near = noise3([1.3, 2.7, z]);
        let wrapped = noise3([1.3, 2.7, z + NOISE_PERIOD]);
        assert!((near - wrapped).abs() < 1e-4, "{z}: {near} {wrapped}");
    }
    assert!((noise3([4.2, 1.1, 255.9999]) - noise3([4.2, 1.1, 0.0])).abs() < 1e-3);
    assert_eq!(noise_phase(1.0, 300.0), 44.0);
}

#[test]
fn noise_moves_the_edge_by_at_most_its_amplitude() {
    let params = ShapeParams {
        modifiers: Modifiers {
            noise_amplitude: 3.0,
            noise_scale: 8.0,
            noise_phase: 2.5,
            ..Modifiers::default()
        },
        ..ShapeParams::default()
    };
    let plain = ShapeParams::default();
    let mut moved = 0;
    for y in -20..20 {
        for x in -20..20 {
            let point = [x as f32 + 0.5, y as f32 + 0.5];
            let shift = distance(Shape::Circle, &params, [16.0; 2], point)
                - distance(Shape::Circle, &plain, [16.0; 2], point);
            assert!(shift.abs() <= 3.0, "{point:?} moved {shift}");
            moved += usize::from(shift.abs() > 0.5);
        }
    }
    assert!(moved > 100, "only {moved} points moved");
    assert!(!Shape::Box.fills_box(&params));
}

#[test]
fn a_repeated_box_is_a_grid_of_copies_inside_its_rectangle() {
    let params = repeated(6.0, 2.0);
    let half = [20.0, 10.0];
    let inside = |x: f32, y: f32| distance(Shape::Box, &params, half, [x, y]) < 0.0;
    // Five copies across and two down, centred: the first spans -20..-14.
    assert!(inside(-17.0, -6.0));
    assert!(inside(17.0, 6.0));
    assert!(inside(0.0, -6.0));
    assert!(!inside(-13.0, -6.0), "the gap between the first two");
    assert!(!inside(0.0, 0.0), "the gap between the rows");
    assert!(!inside(-21.0, -6.0), "outside the rectangle");
    assert!(!Shape::Box.fills_box(&params));
    // Larger than the rectangle, one copy is clipped to it.
    let one = repeated(64.0, 0.0);
    assert_eq!(
        distance(Shape::Box, &one, half, [3.0, 4.0]),
        distance(Shape::Box, &ShapeParams::default(), half, [3.0, 4.0])
    );
}

#[test]
fn a_repeated_region_is_clickable_copy_by_copy() {
    let region = Region {
        rect: Rect {
            x: 0,
            y: 0,
            width: 22,
            height: 6,
        },
        shape: Shape::Box,
        params: repeated(6.0, 2.0),
        ..Region::default()
    };
    let rects = build(22, 6, &[region]).unwrap();
    assert_eq!(rects.len(), 3, "{rects:?}");
    assert!(rects.iter().all(|rect| rect.width == 6 && rect.height == 6));
}

#[test]
fn jitter_holds_between_steps_and_stays_within_its_amplitude() {
    assert_eq!(jitter(3, 1.0, 0.0, 4.0), [0.0; 2]);
    assert_eq!(jitter(3, 1.0, 10.0, 0.0), [0.0; 2]);
    assert_eq!(jitter(3, 1.01, 10.0, 4.0), jitter(3, 1.09, 10.0, 4.0));
    assert_ne!(jitter(3, 1.01, 10.0, 4.0), jitter(3, 1.11, 10.0, 4.0));
    assert_ne!(jitter(3, 1.01, 10.0, 4.0), jitter(4, 1.01, 10.0, 4.0));
    for step in 0..200 {
        let offset = jitter(9, f64::from(step) * 0.1, 10.0, 4.0);
        assert!(offset.iter().all(|value| value.abs() <= 4.0), "{offset:?}");
    }
}
