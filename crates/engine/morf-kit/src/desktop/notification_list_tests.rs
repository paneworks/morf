//! The NotificationList archetype's tests.

use super::*;

fn add(l: &mut NotificationList, note: i64, group: i64) {
    l.handle("add", &[note.into(), group.into()]).unwrap();
}

fn key(l: &mut NotificationList, name: &str) -> Effects {
    l.handle("key", &[name.into(), "".into()]).unwrap()
}

fn set(l: &mut NotificationList, notes: &[i64], groups: &[i64], total: i64) {
    let each = |v: &[i64]| list(v.iter().map(|n| IpcValue::Integer(*n)).collect());
    l.handle("set", &[each(notes), each(groups), total.into()])
        .unwrap();
}

#[test]
fn a_group_of_several_shows_its_newest_under_a_header() {
    let mut l = NotificationList::new();
    add(&mut l, 1, 1);
    add(&mut l, 2, 2);
    add(&mut l, 3, 1);
    assert_eq!(l.rows, vec![-1, 3, 2], "the group with the newest first");
    l.handle("expand", &[1.into()]).unwrap();
    assert_eq!(l.rows, vec![-1, 3, 1, 2]);
    l.configure("grouped", &false.into()).unwrap();
    assert_eq!(l.rows, vec![3, 1, 2]);
}

#[test]
fn the_keys_walk_rows_and_dismiss_a_whole_group() {
    let mut l = NotificationList::new();
    add(&mut l, 1, 7);
    add(&mut l, 2, 7);
    add(&mut l, 3, 8);
    assert_eq!(l.rows, vec![3, -7, 2]);
    key(&mut l, "Down");
    key(&mut l, "Down");
    assert_eq!(l.cursor, -7);
    let effects = key(&mut l, "Right");
    assert_eq!(
        effects.signals,
        vec![("group_toggled".into(), vec![7.into(), true.into()])]
    );
    let effects = key(&mut l, "Delete");
    let dismissed: Vec<_> = effects.signals.iter().map(|(_, a)| a[0].clone()).collect();
    assert_eq!(dismissed, vec![IpcValue::Integer(2), IpcValue::Integer(1)]);
    assert_eq!(
        (l.rows.clone(), l.cursor),
        (vec![3], 3),
        "the cursor stays near"
    );
    let effects = key(&mut l, "Return");
    assert_eq!(effects.signals, vec![("activated".into(), vec![3.into()])]);
}

#[test]
fn clear_dismisses_every_one_and_remove_says_nothing() {
    let mut l = NotificationList::new();
    add(&mut l, 1, 1);
    add(&mut l, 2, 2);
    assert!(l.handle("remove", &[1.into()]).unwrap().signals.is_empty());
    let effects = l.handle("clear", &[]).unwrap();
    assert_eq!(
        effects.signals,
        vec![
            ("dismissed".into(), vec![2.into(), "cleared".into()]),
            ("cleared".into(), vec![list(vec![2.into()])]),
        ]
    );
    assert_eq!(l.count(), 0);
    assert!(l.handle("add", &[0.into(), 1.into()]).is_err());
}

#[test]
fn a_list_the_caller_keeps_is_laid_out_as_given() {
    let mut l = NotificationList::new();
    l.configure("owned", &false.into()).unwrap();
    l.configure("headers", &"always".into()).unwrap();
    set(&mut l, &[4, 5, 6, 7], &[2, 2, 0, 3], 9);
    assert_eq!(l.rows, vec![-2, 4, 6, -3, 7], "group 0 has no header");
    assert_eq!(l.count(), 9, "the caller says how many it holds");
    l.handle("expand", &[2.into()]).unwrap();
    set(&mut l, &[5, 4], &[2, 2], 2);
    assert_eq!(l.rows, vec![-2, 5, 4], "a group stays expanded");
    let effects = l.handle("dismiss", &[5.into()]).unwrap();
    assert_eq!(
        effects.signals,
        vec![("dismissed".into(), vec![5.into(), "dismissed".into()])]
    );
    assert_eq!(
        (l.rows.clone(), l.undo),
        (vec![-2, 5, 4], 1),
        "the caller takes it out"
    );
}

#[test]
fn undo_brings_the_last_dismissal_back() {
    let mut l = NotificationList::new();
    add(&mut l, 1, 1);
    add(&mut l, 2, 2);
    add(&mut l, 3, 2);
    let effects = l.handle("clear", &[]).unwrap();
    let taken = list(vec![3.into(), 2.into(), 1.into()]);
    assert_eq!(
        effects.signals.last(),
        Some(&("cleared".into(), vec![taken.clone()]))
    );
    assert_eq!((l.count(), l.undo), (0, 3));
    let effects = l.handle("undo", &[]).unwrap();
    assert_eq!(effects.signals, vec![("undo".into(), vec![taken])]);
    assert_eq!((l.rows.clone(), l.undo), (vec![-2, 3, 1], 0));
    assert!(!l.handle("undo", &[]).unwrap().handled, "once");
    l.configure("undo", &2.into()).unwrap();
    let effects = l.handle("undo", &[]).unwrap();
    assert_eq!(effects.signals, vec![("undo".into(), vec![list(vec![])])]);
}

#[test]
fn more_and_the_actions_are_raised_as_asked() {
    let mut l = NotificationList::new();
    assert!(l.handle("load_more", &[]).unwrap().signals.is_empty());
    l.configure("has_more", &true.into()).unwrap();
    let more =
        |l: &mut NotificationList, args: &[IpcValue]| l.handle("load_more", args).unwrap().signals;
    assert_eq!(more(&mut l, &[]), vec![("load_more".into(), vec![])]);
    assert_eq!(
        more(&mut l, &[4.into()]),
        vec![("load_more".into(), vec![4.into()])]
    );
    let asked = vec!["silent".into(), "clear".into()];
    let effects = l.handle("section_action", &asked).unwrap();
    assert_eq!(effects.signals, vec![("section_action".into(), asked)]);
}
