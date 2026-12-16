use super::*;

fn tabs(keys: &[&str]) -> Tabs {
    let mut t = Tabs::new();
    for k in keys {
        t.handle("append", &[(*k).into()]).unwrap();
    }
    t
}

fn order(t: &Tabs) -> String {
    t.pages
        .iter()
        .map(|p| p.key.as_str())
        .collect::<Vec<_>>()
        .join(",")
}

fn selected(t: &Tabs) -> &str {
    t.selected.map_or("", |i| t.pages[i].key.as_str())
}

fn raised(effects: &Effects, signal: &str) -> Vec<String> {
    effects
        .signals
        .iter()
        .filter(|(n, _)| n == signal)
        .map(|(_, a)| text(a.first()).unwrap_or("").to_owned())
        .collect()
}

fn key(t: &mut Tabs, name: &str, modifiers: &str) -> bool {
    t.handle("key", &[name.into(), modifiers.into()])
        .unwrap()
        .handled
}

#[test]
fn pinned_pages_come_first_and_reorder_within_their_part() {
    let mut t = tabs(&["a", "b", "c"]);
    t.handle("pin", &["c".into(), true.into()]).unwrap();
    assert_eq!(order(&t), "c,a,b");
    t.handle("append", &["p".into(), true.into()]).unwrap();
    assert_eq!(
        order(&t),
        "c,p,a,b",
        "a pinned page joins the end of the pinned part"
    );
    t.handle("reorder", &["a".into(), 1.into()]).unwrap();
    assert_eq!(order(&t), "c,p,a,b", "not into the pinned part");
    t.handle("reorder", &["c".into(), 4.into()]).unwrap();
    assert_eq!(order(&t), "p,c,a,b", "nor out of it");
    t.handle("insert", &["x".into(), 1.into()]).unwrap();
    assert_eq!(order(&t), "p,c,x,a,b");
    t.handle("pin", &["c".into(), false.into()]).unwrap();
    assert_eq!(order(&t), "p,c,x,a,b", "unpinned, it starts the other part");
    assert_eq!(t.n_pinned(), 1);
    assert_eq!(selected(&t), "a", "the first page added stays selected");
}

#[test]
fn closing_asks_and_waits_for_the_answer() {
    let mut t = tabs(&["a", "b", "c"]);
    t.configure("confirm_close", &true.into()).unwrap();
    t.handle("select", &[2.into()]).unwrap();
    let effects = t.handle("close", &["b".into()]).unwrap();
    assert_eq!(raised(&effects, "close_page"), ["b"]);
    assert_eq!(order(&t), "a,b,c", "still there until answered");
    assert!(
        t.handle("close", &["b".into()]).unwrap().signals.is_empty(),
        "asked once"
    );
    t.handle("close_finish", &["b".into(), false.into()])
        .unwrap();
    assert_eq!(order(&t), "a,b,c", "kept");
    t.handle("close", &["b".into()]).unwrap();
    let effects = t
        .handle("close_finish", &["b".into(), true.into()])
        .unwrap();
    assert_eq!(raised(&effects, "closed"), ["b"]);
    assert_eq!(
        (order(&t).as_str(), selected(&t)),
        ("a,c", "c"),
        "the next page selected"
    );
}

#[test]
fn without_confirmation_pinned_pages_stay_and_a_parent_is_selected() {
    let mut t = tabs(&["a", "b", "c"]);
    t.handle("append", &["child".into(), false.into(), "a".into()])
        .unwrap();
    t.handle("pin", &["b".into(), true.into()]).unwrap();
    t.handle("select_key", &["child".into()]).unwrap();
    t.handle("close", &["child".into()]).unwrap();
    assert_eq!(selected(&t), "a", "its parent");
    t.handle("close_other", &["a".into()]).unwrap();
    assert_eq!(order(&t), "b,a", "the pinned page refuses");
    t.handle("detach", &["a".into()]).unwrap();
    assert_eq!((order(&t).as_str(), selected(&t)), ("b", "b"));
}

#[test]
fn the_shortcuts_follow_the_set() {
    let mut t = tabs(&["a", "b", "c"]);
    assert!(key(&mut t, "Tab", "ctrl"));
    assert_eq!(selected(&t), "b");
    key(&mut t, "End", "ctrl");
    assert!(key(&mut t, "Tab", "ctrl"));
    assert_eq!(selected(&t), "a", "Ctrl+Tab goes round");
    assert!(!key(&mut t, "Page_Up", "ctrl"), "Ctrl+Page_Up does not");
    key(&mut t, "3", "alt");
    assert_eq!(selected(&t), "c");
    key(&mut t, "Home", "ctrl+shift");
    assert_eq!(order(&t), "c,a,b");
    t.configure(
        "shortcuts",
        &IpcValue::Table(Arc::new(IpcTable::List(vec!["alt_digits".into()]))),
    )
    .unwrap();
    assert!(!key(&mut t, "Tab", "ctrl"), "left out of the set");
    assert!(key(&mut t, "2", "alt"));
    assert!(t.configure("shortcuts", &"control_q".into()).is_err());
}
