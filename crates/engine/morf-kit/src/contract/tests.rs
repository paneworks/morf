use morf_value::IpcValue;

use super::table::ALL;
use super::*;
use crate::NativeKit;
use crate::module::make;
use crate::slots::{ARCHETYPES, slots_of};

fn refused(error: &str) -> bool {
    error.contains("has no setting") || error.starts_with("no bar setting")
}

#[test]
fn every_archetype_the_kit_makes_has_a_contract() {
    for (name, _) in ALL {
        assert!(make(name).is_ok(), "{name} is listed but not made");
    }
    for name in ARCHETYPES.iter().chain(crate::SHELL_ARCHETYPES) {
        assert!(
            contract_of(name).is_some(),
            "{name} has slots but no contract"
        );
        assert!(slots_of(name).is_some(), "{name} has no slots");
    }
}

#[test]
fn every_listed_setting_reaches_its_archetype() {
    for (name, contract) in ALL {
        for field in BASE_SETTINGS.iter().chain(contract.settings) {
            let mut control = make(name).unwrap();
            if let Err(error) = control.configure(field, &IpcValue::Nil) {
                assert!(
                    !refused(&error),
                    "{name}.{field} is listed but refused: {error}"
                );
            }
        }
    }
}

#[test]
fn a_setting_not_listed_is_refused() {
    let kit = NativeKit::default();
    for (name, _) in ALL {
        let mut settings = vec![("no_such_setting".to_owned(), IpcValue::Boolean(true))];
        let error = kit.create(name, &mut settings).err().unwrap();
        assert_eq!(error, format!("{name} has no setting `no_such_setting`"));
    }
    let (id, _, _) = kit.create("Shell", &mut Vec::new()).unwrap();
    assert!(
        kit.configure(id, "no_such_setting", &IpcValue::Nil)
            .is_err()
    );
}

#[test]
fn the_lists_are_well_formed() {
    let modifiers = ["ctrl", "shift", "alt", "super"];
    for (name, contract) in ALL {
        for list in [contract.settings, contract.signals, contract.keys] {
            for (i, entry) in list.iter().enumerate() {
                assert!(!list[..i].contains(entry), "{name}: {entry} twice");
            }
        }
        for key in contract.keys {
            let mut parts = key.rsplit('+');
            assert!(parts.next().is_some_and(|k| !k.is_empty()), "{name}: {key}");
            assert!(parts.all(|m| modifiers.contains(&m)), "{name}: {key}");
        }
    }
}

#[test]
fn a_key_is_found_by_name_chord_or_typed_text() {
    let words = |w: &[&str]| w.iter().map(|s| IpcValue::from(*s)).collect::<Vec<_>>();
    let selection = contract_of("Selection").unwrap();
    assert!(lists_key(selection, &words(&["Down", ""])));
    assert!(lists_key(selection, &words(&["a", "ctrl"])));
    assert!(lists_key(selection, &words(&["x", "", "x"])));
    assert!(!lists_key(selection, &words(&["F1", ""])));
    let split = contract_of("SplitButton").unwrap();
    assert!(lists_key(split, &words(&["main", "Right", ""])));
    let dock = contract_of("Dock").unwrap();
    assert!(lists_key(dock, &words(&["M", "ctrl+shift"])));
    assert!(!lists_key(dock, &words(&["m", "ctrl"])));
}

#[cfg(debug_assertions)]
#[test]
#[should_panic(expected = "Press raised `nonsense`")]
fn a_signal_not_listed_is_caught() {
    let mut effects = Effects::default();
    effects.raise("nonsense", Vec::new());
    audit("Press", "clicked", &[], &effects);
}

#[test]
fn the_module_lists_what_an_archetype_answers_to() {
    let functions = NativeKit::default().functions();
    let call = |name: &str, archetype: &str| {
        let (_, function) = functions.iter().find(|(n, _)| *n == name).unwrap();
        function(vec![archetype.into()]).unwrap().remove(0)
    };
    let list = |values: &[&str]| crate::module::list(values.iter().map(|v| (*v).into()).collect());
    assert_eq!(call("settings", "Control"), list(BASE_SETTINGS));
    assert_eq!(
        call("signals", "Control"),
        list(&["pressed", "released", "clicked"])
    );
    assert_eq!(call("keys", "Breakpoint"), list(&[]));
    assert_eq!(call("roles", "Plane"), list(&["slider"]));
    assert_eq!(call("slots", "Control"), list(&["background", "content"]));
    assert_eq!(call("slots", "Window"), list(crate::slots::WINDOW));
    let (_, base) = functions.iter().find(|(n, _)| *n == "base").unwrap();
    let base = base(Vec::new()).unwrap();
    assert_eq!(base[0], list(BASE_SETTINGS));
    assert_eq!(base[1], list(BASE_SIGNALS));
    assert_eq!(base[2], IpcValue::Boolean(cfg!(debug_assertions)));
}

#[test]
fn a_popup_lists_the_keys_its_menus_and_dialogs_take() {
    let popup = contract_of("Popup").unwrap();
    let key = |name: &str, typed: &str| lists_key(popup, &[name.into(), "".into(), typed.into()]);
    for name in [
        "Escape", "Up", "Down", "Left", "Right", "Home", "End", "Return",
    ] {
        assert!(key(name, ""), "{name}");
    }
    assert!(key("a", "a"), "a typed letter goes to the menu's typeahead");
    assert!(!key("Delete", ""));
}
