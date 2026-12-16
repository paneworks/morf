use super::*;

#[test]
fn a_stack_pushes_and_pops_and_alt_left_goes_back() {
    let mut nav = Navigation::new();
    nav.configure("current", &"settings".into()).unwrap();
    nav.handle("push", &["sound".into()]).unwrap();
    nav.handle("push", &["equalizer".into()]).unwrap();
    assert_eq!(nav.current(), "equalizer");
    let effects = nav.handle("key", &["Left".into(), "alt".into()]).unwrap();
    assert!(effects.handled);
    assert_eq!(nav.current(), "sound");
    nav.handle("go", &["settings".into()]).unwrap();
    assert_eq!(nav.history, vec!["settings".to_owned()]);
    assert!(
        !nav.handle("pop", &[])
            .unwrap()
            .signals
            .iter()
            .any(|(n, _)| n == "popped"),
        "the root stays"
    );
}

#[test]
fn a_switcher_cycles_with_ctrl_tab_and_a_carousel_with_the_arrows() {
    let pages = IpcValue::Table(std::sync::Arc::new(IpcTable::List(vec![
        "a".into(),
        "b".into(),
        "c".into(),
    ])));
    let mut nav = Navigation::new();
    nav.configure("mode", &"switcher".into()).unwrap();
    nav.configure("pages", &pages).unwrap();
    nav.configure("wrap", &true.into()).unwrap();
    nav.handle("key", &["Tab".into(), "ctrl".into()]).unwrap();
    assert_eq!(nav.current(), "b");
    nav.handle("key", &["ISO_Left_Tab".into(), "ctrl+shift".into()])
        .unwrap();
    nav.handle("key", &["ISO_Left_Tab".into(), "ctrl+shift".into()])
        .unwrap();
    assert_eq!(nav.current(), "c", "wrapped round");
    nav.configure("mode", &"carousel".into()).unwrap();
    nav.handle("key", &["Right".into(), "".into()]).unwrap();
    assert_eq!(nav.current(), "a");
}

fn list(items: &[&str]) -> IpcValue {
    IpcValue::Table(std::sync::Arc::new(IpcTable::List(
        items.iter().map(|s| (*s).into()).collect(),
    )))
}

fn signals(effects: &Effects) -> Vec<String> {
    effects
        .signals
        .iter()
        .map(|(n, a)| {
            format!(
                "{n}:{}",
                a.first().and_then(|v| text(Some(v))).unwrap_or("")
            )
        })
        .collect()
}

#[test]
fn pages_carry_titles_and_a_page_that_cannot_pop_holds_the_user_back() {
    let mut nav = Navigation::new();
    nav.configure("current", &"home".into()).unwrap();
    let mut records = std::collections::BTreeMap::new();
    let record = |title: &str, can_pop: bool| {
        let mut m = std::collections::BTreeMap::new();
        m.insert("title".to_owned(), IpcValue::from(title));
        m.insert("can_pop".to_owned(), IpcValue::Boolean(can_pop));
        IpcValue::Table(std::sync::Arc::new(IpcTable::Map(m)))
    };
    records.insert("home".to_owned(), record("Home", true));
    records.insert("pin".to_owned(), record("Enter PIN", false));
    nav.configure(
        "records",
        &IpcValue::Table(std::sync::Arc::new(IpcTable::Map(records))),
    )
    .unwrap();
    nav.handle("push", &["pin".into()]).unwrap();
    let state = nav.state();
    let get = |k: &str| {
        state
            .iter()
            .find(|(f, _)| f == k)
            .map(|(_, v)| v.clone())
            .unwrap()
    };
    assert_eq!(get("title"), IpcValue::from("Enter PIN"));
    assert_eq!(get("previous_title"), IpcValue::from("Home"));
    assert_eq!(get("can_pop"), IpcValue::Boolean(false));
    assert!(
        !nav.handle("key", &["Escape".into(), "".into()])
            .unwrap()
            .handled
    );
    assert!(
        !nav.handle("back", &[])
            .unwrap()
            .signals
            .iter()
            .any(|(n, _)| n == "popped")
    );
    assert_eq!(nav.current(), "pin");
    nav.handle("pop", &[]).unwrap();
    assert_eq!(nav.current(), "home", "a call still pops it");
}

#[test]
fn pop_to_and_replace_move_several_pages_at_once() {
    let mut nav = Navigation::new();
    nav.configure("current", &"a".into()).unwrap();
    for page in ["b", "c", "d"] {
        nav.handle("push", &[page.into()]).unwrap();
    }
    let effects = nav.handle("pop_to", &["b".into()]).unwrap();
    assert_eq!(
        signals(&effects),
        vec!["popped:d", "popped:c", "current_changed:b"]
    );
    let effects = nav.handle("replace", &[list(&["x", "y"])]).unwrap();
    assert_eq!(signals(&effects), vec!["replaced:", "current_changed:y"]);
    assert_eq!(nav.history, vec!["x".to_owned(), "y".to_owned()]);
    let effects = nav.handle("replace", &[list(&["x"])]).unwrap();
    assert_eq!(
        effects
            .changed
            .iter()
            .find(|(f, _)| f == "direction")
            .map(|(_, v)| v.clone()),
        Some(IpcValue::Integer(-1))
    );
    let effects = nav.handle("key", &["Escape".into(), "".into()]).unwrap();
    assert!(!effects.handled, "nothing under the root");
}

#[test]
fn alt_right_asks_for_the_next_page_when_there_is_one_to_ask_for() {
    let mut nav = Navigation::new();
    nav.configure("current", &"a".into()).unwrap();
    assert!(
        !nav.handle("key", &["Right".into(), "alt".into()])
            .unwrap()
            .handled
    );
    nav.configure("next_page", &true.into()).unwrap();
    let effects = nav.handle("key", &["Right".into(), "alt".into()]).unwrap();
    assert!(effects.handled);
    assert_eq!(signals(&effects), vec!["get_next_page:"]);
}

#[test]
fn a_hidden_page_is_skipped_by_a_switcher() {
    let mut nav = Navigation::new();
    nav.configure("mode", &"switcher".into()).unwrap();
    nav.configure("pages", &list(&["a", "b", "c"])).unwrap();
    let mut m = std::collections::BTreeMap::new();
    m.insert("visible".to_owned(), IpcValue::Boolean(false));
    let mut records = std::collections::BTreeMap::new();
    records.insert(
        "b".to_owned(),
        IpcValue::Table(std::sync::Arc::new(IpcTable::Map(m))),
    );
    nav.configure(
        "records",
        &IpcValue::Table(std::sync::Arc::new(IpcTable::Map(records))),
    )
    .unwrap();
    nav.handle("next", &[]).unwrap();
    assert_eq!(nav.current(), "c");
}
