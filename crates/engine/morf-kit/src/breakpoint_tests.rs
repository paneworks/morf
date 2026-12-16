use std::sync::Arc;

use super::*;

fn parse(source: &str) -> Condition {
    Condition::parse(source).unwrap_or_else(|e| panic!("{source}: {e}"))
}

#[test]
fn parses_lengths_in_each_unit_and_ratios() {
    assert_eq!(
        parse("max-width: 400px"),
        Condition::Length(Feature::MaxWidth, 400.0, Unit::Px)
    );
    assert_eq!(
        parse("min-height:300"),
        Condition::Length(Feature::MinHeight, 300.0, Unit::Px)
    );
    assert_eq!(
        parse("max-width: 30pt"),
        Condition::Length(Feature::MaxWidth, 30.0, Unit::Pt)
    );
    assert_eq!(
        parse("max-width: 400sp"),
        Condition::Length(Feature::MaxWidth, 400.0, Unit::Sp)
    );
    assert_eq!(
        parse("min-aspect-ratio: 4/3"),
        Condition::Ratio(Feature::MinAspectRatio, 4.0, 3.0)
    );
    assert_eq!(
        parse("max-aspect-ratio: 1.5"),
        Condition::Ratio(Feature::MaxAspectRatio, 1.5, 1.0)
    );
}

#[test]
fn and_binds_tighter_than_or_and_parentheses_group() {
    let c = parse("max-width: 100px or max-width: 500px and max-height: 100px");
    assert!(c.matches(50.0, 900.0, 1.0), "the left of the or");
    assert!(!c.matches(300.0, 900.0, 1.0));
    let grouped = parse("(max-width: 100px or max-width: 500px) and max-height: 100px");
    assert!(!grouped.matches(50.0, 900.0, 1.0));
    assert!(grouped.matches(300.0, 80.0, 1.0));
    assert_eq!(
        grouped.to_string(),
        "(max-width: 100px or max-width: 500px) and max-height: 100px"
    );
    assert_eq!(parse(&grouped.to_string()), grouped);
}

#[test]
fn units_and_ratios_match_as_adw_measures_them() {
    assert!(parse("max-width: 300pt").matches(400.0, 0.0, 1.0));
    assert!(!parse("max-width: 300pt").matches(401.0, 0.0, 1.0));
    assert!(parse("max-width: 400sp").matches(500.0, 0.0, 1.25));
    assert!(!parse("max-width: 400sp").matches(500.0, 0.0, 1.0));
    assert!(parse("min-aspect-ratio: 4/3").matches(400.0, 300.0, 1.0));
    assert!(!parse("min-aspect-ratio: 4/3").matches(399.0, 300.0, 1.0));
    assert!(parse("max-aspect-ratio: 1").matches(300.0, 300.0, 1.0));
}

#[test]
fn bad_conditions_say_what_is_wrong() {
    for bad in [
        "",
        "max-width",
        "max-width: px",
        "wide: 400px",
        "max-width: 4em",
        "(max-width: 4px",
        "max-width: 4px and",
        "min-aspect-ratio: 4px",
        "max-width: 400px max-height: 3px",
    ] {
        assert!(Condition::parse(bad).is_err(), "{bad:?} parsed");
    }
}

#[test]
fn the_last_match_applies() {
    let list = vec![
        parse("max-width: 800px"),
        parse("max-width: 500px"),
        parse("max-height: 300px"),
    ];
    assert_eq!(applying(&list, 900.0, 900.0, 1.0), None);
    assert_eq!(applying(&list, 700.0, 900.0, 1.0), Some(0));
    assert_eq!(applying(&list, 400.0, 900.0, 1.0), Some(1));
    assert_eq!(applying(&list, 400.0, 200.0, 1.0), Some(2));
}

#[test]
fn the_archetype_unapplies_then_applies() {
    let mut b = Breakpoints::new();
    let list = IpcValue::Table(Arc::new(IpcTable::List(vec![
        "max-width: 600px".into(),
        "max-width: 400px".into(),
    ])));
    assert!(
        b.configure("conditions", &list).unwrap().signals.is_empty(),
        "nothing applies before a size"
    );
    let e = b.handle("resize", &[500.0.into(), 300.0.into()]).unwrap();
    assert_eq!(
        e.signals,
        vec![("apply".into(), vec![IpcValue::Integer(1)])]
    );
    let e = b.handle("resize", &[300.0.into()]).unwrap();
    let names: Vec<_> = e
        .signals
        .iter()
        .map(|(n, a)| (n.as_str(), a[0].clone()))
        .collect();
    assert_eq!(
        names,
        vec![
            ("unapply", IpcValue::Integer(1)),
            ("apply", IpcValue::Integer(2))
        ]
    );
    let e = b.handle("resize", &[700.0.into()]).unwrap();
    assert_eq!(
        e.signals,
        vec![("unapply".into(), vec![IpcValue::Integer(2)])]
    );
    assert!(
        b.configure(
            "conditions",
            &IpcValue::Table(Arc::new(IpcTable::List(vec!["tall".into()])))
        )
        .is_err()
    );
}
