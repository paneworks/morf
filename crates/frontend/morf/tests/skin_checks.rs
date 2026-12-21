//! Validates all shipped skins and widget kits against `lib.kit.check`.

use morf::testing::{check_kit, check_skin};

#[test]
fn shipped_kits_pass_contract() {
    for kit in ["default", "adwaita"] {
        let report = check_kit(kit);
        assert!(
            report.is_ok(),
            "kit `{kit}` failed contract check:\n{}",
            report.errors.join("\n")
        );
    }
}

#[test]
fn shipped_skins_draw_every_shell_slot() {
    for skin in ["base", "adwaita", "pixel", "tsugumori", "material"] {
        let report = check_skin(skin);
        let note = report
            .notes
            .iter()
            .find_map(|note| note.split_once("shell coverage ").map(|(_, rest)| rest))
            .unwrap_or_else(|| panic!("skin `{skin}` reports no shell coverage"));
        let (drawn, rest) = note.split_once('/').expect("a count of slots drawn");
        let (slots, rest) = rest.split_once(" slots, ").expect("a count of slots");
        assert_eq!(
            drawn, slots,
            "skin `{skin}` leaves shell slots undrawn: {note}"
        );
        let own: usize = rest
            .split_whitespace()
            .next()
            .and_then(|n| n.parse().ok())
            .expect("a count of its own");
        assert!(
            skin == "base" || own > 0,
            "skin `{skin}` draws no shell slot itself: {note}"
        );
    }
}

#[test]
fn shipped_skins_pass_contract() {
    for skin in ["base", "adwaita", "pixel", "tsugumori", "material"] {
        let report = check_skin(skin);
        assert!(
            report.is_ok(),
            "skin `{skin}` failed contract check:\n{}",
            report.errors.join("\n")
        );
    }
}
