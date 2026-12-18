use super::*;

fn get(state: &[(String, IpcValue)], key: &str) -> IpcValue {
    state
        .iter()
        .find(|(k, _)| k == key)
        .map(|(_, v)| v.clone())
        .unwrap_or(IpcValue::Nil)
}

#[test]
fn collapses_into_a_drawer_and_toggles_by_key() {
    let mut shell = Shell::new();
    assert_eq!(get(&shell.state(), "layout"), IpcValue::from("wide"));
    let effects = shell.handle("resize", &[IpcValue::Number(500.0)]).unwrap();
    assert!(effects.signals.iter().any(|s| s.0 == "collapsed"));
    assert_eq!(get(&shell.state(), "layout"), IpcValue::from("narrow"));
    assert_eq!(
        get(&shell.state(), "sidebar_open"),
        IpcValue::Boolean(false)
    );
    let effects = shell.handle("key", &["F9".into(), "".into()]).unwrap();
    assert!(effects.handled);
    assert_eq!(get(&shell.state(), "sidebar_open"), IpcValue::Boolean(true));
    shell.handle("key", &["Escape".into(), "".into()]).unwrap();
    assert_eq!(
        get(&shell.state(), "sidebar_open"),
        IpcValue::Boolean(false)
    );
    shell.handle("resize", &[IpcValue::Number(1000.0)]).unwrap();
    assert_eq!(get(&shell.state(), "layout"), IpcValue::from("wide"));
    assert_eq!(get(&shell.state(), "sidebar_open"), IpcValue::Boolean(true));
    assert_eq!(
        get(&shell.state(), "inspector_shown"),
        IpcValue::Boolean(true)
    );
    let effects = shell.handle("key", &["F6".into(), "".into()]).unwrap();
    assert!(effects.signals.iter().any(|s| s.0 == "region"));
    assert_eq!(get(&shell.state(), "region"), IpcValue::from("sidebar"));
}

#[test]
fn breakpoints_may_be_adw_conditions_on_height_too() {
    let mut shell = Shell::new();
    let list = vec![
        "max-height: 400px".into(),
        "min-width: 900px and min-height: 401px".into(),
    ];
    let list = IpcValue::Table(std::sync::Arc::new(IpcTable::List(list)));
    shell.configure("breakpoints", &list).unwrap();
    shell
        .handle("resize", &[1000.0.into(), 300.0.into()])
        .unwrap();
    assert_eq!(get(&shell.state(), "layout"), IpcValue::from("medium"));
    shell
        .handle("resize", &[1000.0.into(), 700.0.into()])
        .unwrap();
    assert_eq!(get(&shell.state(), "layout"), IpcValue::from("wide"));
    shell
        .handle("resize", &[500.0.into(), 700.0.into()])
        .unwrap();
    assert_eq!(get(&shell.state(), "layout"), IpcValue::from("narrow"));
    assert!(
        shell
            .configure(
                "breakpoints",
                &IpcValue::Table(std::sync::Arc::new(IpcTable::List(vec!["huge".into()])))
            )
            .is_err()
    );
}

fn num(state: &[(String, IpcValue)], key: &str) -> f64 {
    crate::value::number(Some(&get(state, key))).unwrap_or(-1.0)
}

#[test]
fn a_fraction_sizes_the_sidebar_between_its_limits() {
    let mut shell = Shell::new();
    shell
        .configure("sidebar_width_fraction", &0.25.into())
        .unwrap();
    shell.handle("resize", &[1000.0.into()]).unwrap();
    assert_eq!(num(&shell.state(), "sidebar_width"), 250.0);
    shell.handle("resize", &[2000.0.into()]).unwrap();
    assert_eq!(num(&shell.state(), "sidebar_width"), 280.0);
    shell.handle("resize", &[640.0.into()]).unwrap();
    assert_eq!(num(&shell.state(), "sidebar_width"), 180.0);
}

#[test]
fn a_navigation_split_view_collapses_into_two_pages() {
    let mut shell = Shell::new();
    shell.configure("split", &"navigation".into()).unwrap();
    shell.handle("resize", &[500.0.into()]).unwrap();
    assert_eq!(
        get(&shell.state(), "sidebar_open"),
        IpcValue::Boolean(true),
        "the sidebar page shows first"
    );
    let effects = shell.handle("show_content", &[true.into()]).unwrap();
    assert!(
        effects
            .signals
            .iter()
            .any(|(n, a)| n == "show_content" && a[0] == IpcValue::Boolean(true))
    );
    assert_eq!(
        get(&shell.state(), "sidebar_open"),
        IpcValue::Boolean(false)
    );
    let effects = shell.handle("key", &["Escape".into(), "".into()]).unwrap();
    assert!(effects.handled);
    assert_eq!(
        get(&shell.state(), "show_content"),
        IpcValue::Boolean(false)
    );
    shell.handle("show_content", &[true.into()]).unwrap();
    assert!(
        shell
            .handle("key", &["Left".into(), "alt".into()])
            .unwrap()
            .handled
    );
    assert!(
        !shell
            .handle("key", &["Escape".into(), "".into()])
            .unwrap()
            .handled,
        "nothing to go back to"
    );
}

#[test]
fn a_pinned_sidebar_keeps_its_place_across_a_collapse() {
    let mut shell = Shell::new();
    shell.handle("resize", &[500.0.into()]).unwrap();
    assert_eq!(
        get(&shell.state(), "sidebar_open"),
        IpcValue::Boolean(false),
        "unpinned, collapsing hides it"
    );
    shell.handle("resize", &[1000.0.into()]).unwrap();
    shell.configure("pin_sidebar", &true.into()).unwrap();
    shell.handle("resize", &[500.0.into()]).unwrap();
    assert_eq!(
        get(&shell.state(), "sidebar_open"),
        IpcValue::Boolean(true),
        "pinned, it stays"
    );
    shell.configure("show_sidebar", &false.into()).unwrap();
    shell.handle("resize", &[1000.0.into()]).unwrap();
    assert_eq!(
        get(&shell.state(), "sidebar_open"),
        IpcValue::Boolean(false),
        "and stays hidden widening"
    );
}

#[test]
fn a_toolbar_views_bars_are_its_state() {
    let mut shell = Shell::new();
    assert_eq!(
        get(&shell.state(), "reveal_top_bars"),
        IpcValue::Boolean(true)
    );
    let effects = shell.configure("reveal_top_bars", &false.into()).unwrap();
    assert!(effects.changed.iter().any(|(f, _)| f == "reveal_top_bars"));
    shell.configure("top_bar_style", &"flat".into()).unwrap();
    assert_eq!(get(&shell.state(), "top_bar_style"), IpcValue::from("flat"));
    assert!(shell.configure("top_bar_style", &"glass".into()).is_err());
}

#[test]
fn collapsed_as_set_until_set_free() {
    let mut shell = Shell::new();
    assert_eq!(get(&shell.state(), "collapsed"), IpcValue::Boolean(false));
    let effects = shell
        .configure("collapsed", &IpcValue::Boolean(true))
        .unwrap();
    assert!(effects.signals.iter().any(|s| s.0 == "collapsed"));
    shell.handle("resize", &[IpcValue::Number(1400.0)]).unwrap();
    assert_eq!(get(&shell.state(), "collapsed"), IpcValue::Boolean(true));
    shell.configure("collapsed", &IpcValue::Nil).unwrap();
    assert_eq!(get(&shell.state(), "collapsed"), IpcValue::Boolean(false));
}
