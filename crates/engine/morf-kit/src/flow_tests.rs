use super::*;

fn kids(widths: &[f64]) -> Vec<Child> {
    widths
        .iter()
        .map(|w| Child {
            width: *w,
            height: 20.0,
            min_width: *w,
            min_height: 20.0,
        })
        .collect()
}

#[test]
fn a_clamp_follows_its_room_then_eases_to_its_maximum() {
    let c = Clamp {
        maximum: 600.0,
        threshold: 400.0,
    };
    assert_eq!(
        c.child(0.0, 300.0),
        300.0,
        "under the threshold the child fills"
    );
    assert_eq!(
        c.child(0.0, 1200.0),
        600.0,
        "far past it the child stops at the maximum"
    );
    let mut last = 400.0;
    for room in (401..1000).step_by(20) {
        let size = c.child(0.0, room as f64);
        assert!(
            size >= last && size <= room as f64 && size <= 600.0,
            "{room}: {size}"
        );
        last = size;
    }
    assert_eq!(
        c.child(500.0, 450.0),
        450.0,
        "a child's minimum raises the threshold"
    );
}

#[test]
fn a_clamps_natural_size_gives_its_child_back_its_natural_size() {
    let c = Clamp {
        maximum: 600.0,
        threshold: 400.0,
    };
    for natural in [100.0, 450.0, 520.0, 599.0, 800.0] {
        let room = c.natural(0.0, natural);
        assert!(
            (c.child(0.0, room) - natural.min(600.0)).abs() < 1.0,
            "{natural}: {room}"
        );
    }
}

#[test]
fn children_wrap_onto_lines_and_justify() {
    let w = Wrap {
        child_spacing: 10.0,
        line_spacing: 6.0,
        ..Wrap::default()
    };
    let rects = w.place((250.0, 100.0), &kids(&[100.0, 100.0, 100.0]));
    assert_eq!(rects[0], [0.0, 0.0, 100.0, 20.0]);
    assert_eq!(rects[1], [110.0, 0.0, 100.0, 20.0]);
    assert_eq!(rects[2], [0.0, 26.0, 100.0, 20.0]);
    assert_eq!(
        w.measure((250.0, f64::INFINITY), &kids(&[100.0, 100.0, 100.0])),
        (250.0, 46.0)
    );
    let fill = Wrap {
        justify: Justify::Fill,
        ..w
    };
    let rects = fill.place((250.0, 100.0), &kids(&[100.0, 100.0, 100.0]));
    assert_eq!(rects[1], [130.0, 0.0, 120.0, 20.0]);
    assert_eq!(rects[2][2], 100.0, "the last line keeps its size");
    let spread = Wrap {
        justify: Justify::Spread,
        justify_last_line: true,
        ..w
    };
    let rects = spread.place((250.0, 100.0), &kids(&[100.0, 100.0, 100.0]));
    assert_eq!(rects[1][0], 150.0);
}

#[test]
fn packing_reverses_mirrors_and_aligns() {
    let w = Wrap {
        child_spacing: 10.0,
        ..Wrap::default()
    };
    let back = Wrap {
        end_to_start: true,
        ..w
    };
    let rects = back.place((300.0, 50.0), &kids(&[100.0, 50.0]));
    assert_eq!((rects[0][0], rects[1][0]), (60.0, 0.0));
    let centred = Wrap { align: 0.5, ..w };
    assert_eq!(
        centred.place((300.0, 50.0), &kids(&[100.0, 50.0]))[0][0],
        70.0
    );
    let rtl = Wrap {
        mirrored: true,
        ..w
    };
    assert_eq!(rtl.place((300.0, 50.0), &kids(&[100.0, 50.0]))[0][0], 200.0);
    let up = Wrap {
        wrap_reverse: true,
        line_spacing: 0.0,
        ..w
    };
    let rects = up.place((150.0, 40.0), &kids(&[100.0, 100.0]));
    assert_eq!((rects[0][1], rects[1][1]), (20.0, 0.0));
}

#[test]
fn the_minimum_policy_packs_tighter_and_grows_back() {
    let children: Vec<Child> = [120.0, 120.0]
        .iter()
        .map(|w| Child {
            width: *w,
            height: 20.0,
            min_width: 80.0,
            min_height: 20.0,
        })
        .collect();
    let natural = Wrap::default();
    assert_eq!(
        natural.measure((200.0, f64::INFINITY), &children).1,
        40.0,
        "two lines"
    );
    let minimum = Wrap {
        minimum: true,
        ..natural
    };
    assert_eq!(
        minimum.measure((200.0, f64::INFINITY), &children).1,
        20.0,
        "one line"
    );
    let rects = minimum.place((200.0, 20.0), &children);
    assert_eq!((rects[0][2], rects[1][2]), (100.0, 100.0));
}

#[test]
fn unconstrained_it_takes_its_natural_line_length_and_lines_may_match() {
    let w = Wrap {
        natural_line_length: Some(220.0),
        ..Wrap::default()
    };
    assert_eq!(
        w.measure(
            (f64::INFINITY, f64::INFINITY),
            &kids(&[100.0, 100.0, 100.0])
        ),
        (220.0, 40.0)
    );
    let mixed = vec![
        Child {
            width: 50.0,
            height: 40.0,
            min_width: 50.0,
            min_height: 40.0,
        },
        kids(&[50.0])[0],
    ];
    let homogeneous = Wrap {
        line_homogeneous: true,
        ..Wrap::default()
    };
    assert_eq!(homogeneous.measure((60.0, f64::INFINITY), &mixed).1, 80.0);
    let vertical = Wrap {
        vertical: true,
        ..Wrap::default()
    };
    assert_eq!(
        vertical.measure((f64::INFINITY, 45.0), &kids(&[10.0, 10.0, 10.0])),
        (20.0, 45.0),
        "two columns of 20 tall"
    );
}
