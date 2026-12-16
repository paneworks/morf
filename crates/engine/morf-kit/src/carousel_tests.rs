use super::*;

fn carousel(n: usize) -> Carousel {
    let mut c = Carousel::new();
    c.configure("n_pages", &(n as i64).into()).unwrap();
    c
}

fn signal<'a>(effects: &'a Effects, name: &str) -> Option<&'a Vec<IpcValue>> {
    effects
        .signals
        .iter()
        .find(|(n, _)| n == name)
        .map(|(_, a)| a)
}

fn num(v: &IpcValue) -> f64 {
    number(Some(v)).unwrap()
}

#[test]
fn a_scroll_animates_to_its_page_and_rests_there() {
    let mut c = carousel(3);
    let effects = c
        .handle("scroll_to", &[2.into(), true.into(), 1.5.into()])
        .unwrap();
    let a = signal(&effects, "animate").expect("an animation to play");
    assert_eq!((num(&a[0]), num(&a[1]), num(&a[2])), (0.0, 2.0, 1.5));
    assert!(
        signal(&effects, "page_changed").is_none(),
        "not until it rests"
    );
    c.handle("position", &[1.4.into()]).unwrap();
    assert_eq!(c.page(), 1);
    assert_eq!(
        c.fields()
            .iter()
            .find(|(k, _)| k == "current")
            .map(|(_, v)| num(v)),
        Some(2.0)
    );
    let effects = c.handle("settle", &[2.0.into()]).unwrap();
    assert_eq!(
        signal(&effects, "page_changed").map(|a| num(&a[0])),
        Some(2.0)
    );
    assert_eq!(c.target, None);
    let effects = c.handle("scroll_to", &[0.into(), false.into()]).unwrap();
    assert_eq!(c.position, 0.0);
    assert!(
        signal(&effects, "page_changed").is_some(),
        "unanimated, at once"
    );
}

#[test]
fn the_position_stays_within_the_pages() {
    let mut c = carousel(3);
    c.handle("position", &[(-0.4).into()]).unwrap();
    assert_eq!(c.position, 0.0);
    c.handle("position", &[7.0.into()]).unwrap();
    assert_eq!(c.position, 2.0);
    assert!(
        !c.handle("next", &[]).unwrap().handled,
        "no page past the last"
    );
    c.configure("wrap", &true.into()).unwrap();
    let effects = c.handle("next", &[]).unwrap();
    assert_eq!(
        signal(&effects, "animate").map(|a| num(&a[1])),
        Some(0.0),
        "wrapping round"
    );
}

#[test]
fn the_wheel_turns_a_page_a_step_and_then_waits() {
    let mut c = carousel(4);
    let effects = c.handle("wheel", &[0.into(), 1.into()]).unwrap();
    assert_eq!(signal(&effects, "animate").map(|a| num(&a[1])), Some(1.0));
    assert_eq!(
        signal(&effects, "wheel_pause").map(|a| num(&a[0])),
        Some(250.0)
    );
    c.handle("settle", &[1.0.into()]).unwrap();
    let effects = c.handle("wheel", &[0.into(), 1.into()]).unwrap();
    assert!(
        effects.handled && signal(&effects, "animate").is_none(),
        "within the pause"
    );
    c.handle("wheel_ready", &[]).unwrap();
    let effects = c.handle("wheel", &[0.into(), (-1).into()]).unwrap();
    assert_eq!(signal(&effects, "animate").map(|a| num(&a[1])), Some(0.0));
    c.handle("wheel_ready", &[]).unwrap();
    c.configure("allow_scroll_wheel", &false.into()).unwrap();
    assert!(!c.handle("wheel", &[0.into(), 1.into()]).unwrap().handled);
}

#[test]
fn inserting_and_removing_keep_the_shown_page_shown() {
    let mut c = carousel(3);
    c.handle("scroll_to", &[1.into(), false.into()]).unwrap();
    c.handle("insert", &[0.into()]).unwrap();
    assert_eq!((c.n, c.position), (4, 2.0));
    c.handle("insert", &[3.into()]).unwrap();
    assert_eq!((c.n, c.position), (5, 2.0), "after it, nothing moves");
    c.handle("remove", &[0.into()]).unwrap();
    assert_eq!((c.n, c.position), (4, 1.0));
    c.handle("reorder", &[1.into(), 3.into()]).unwrap();
    assert_eq!(
        c.position, 3.0,
        "the shown page moved, and the position with it"
    );
    c.handle("remove", &[3.into()]).unwrap();
    assert_eq!((c.n, c.position), (3, 2.0));
}

#[test]
fn the_keys_follow_the_orientation_and_direction() {
    let mut c = carousel(3);
    let right = c.handle("key", &["Right".into(), "".into()]).unwrap();
    assert_eq!(signal(&right, "animate").map(|a| num(&a[1])), Some(1.0));
    c.handle("settle", &[1.0.into()]).unwrap();
    c.configure("mirrored", &true.into()).unwrap();
    let left = c.handle("key", &["Left".into(), "".into()]).unwrap();
    assert_eq!(
        signal(&left, "animate").map(|a| num(&a[1])),
        Some(2.0),
        "right to left, Left goes on"
    );
    let end = c.handle("key", &["Home".into(), "".into()]).unwrap();
    assert_eq!(signal(&end, "animate").map(|a| num(&a[1])), Some(0.0));
    c.configure("interactive", &false.into()).unwrap();
    assert!(!c.handle("key", &["End".into(), "".into()]).unwrap().handled);
}
