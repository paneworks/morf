//! Validates all shipped skins and widget kits against `lib.kit.check`.

use morf::testing::{check_kit, check_skin, skin_report};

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
            ["base", "pixel"].contains(&skin) || own > 0,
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

#[test]
fn shipped_skins_report_by_section_verb_contrast_rects_cost_and_timing() {
    for skin in ["base", "adwaita", "pixel", "tsugumori", "material"] {
        let report = skin_report(skin).unwrap_or_else(|error| panic!("skin `{skin}`: {error}"));
        println!("{}\n", report.table.join("\n"));
        assert_eq!(report.refused, None, "skin `{skin}` is refused");
        for name in ["widgets", "windows", "shell"] {
            let section = report
                .section(name)
                .unwrap_or_else(|| panic!("skin `{skin}` reports no {name} section"));
            assert!(section.slots > 0, "skin `{skin}`: {name} has no slots");
            assert_eq!(
                section.slots - section.drawn,
                section.missing.len() as u64,
                "skin `{skin}`: {name}'s missing slots do not add up"
            );
            assert!(
                section.missing.is_empty(),
                "skin `{skin}` leaves {name} slots undrawn: {:?}",
                section.missing
            );
        }
        let short: Vec<_> = report
            .contrast
            .iter()
            .filter(|row| row.fails != "accepted")
            .collect();
        assert!(short.is_empty(), "skin `{skin}` fails contrast: {short:?}");
        assert!(
            report.timing.is_empty(),
            "skin `{skin}` writes timing inline: {:?}",
            report.timing
        );
        assert!(
            report.missing_verbs.is_empty(),
            "skin `{skin}` lacks verbs: {:?}",
            report.missing_verbs
        );
        let shaped: Vec<_> = report.rects.iter().filter(|row| row.shaped > 0).collect();
        assert!(
            shaped.is_empty(),
            "skin `{skin}` draws shapes with rectangles: {shaped:?}"
        );
        let built = report.costs.iter().filter(|cost| cost.error.is_none());
        assert!(
            built.clone().count() > 50 && built.clone().all(|cost| cost.fuel > 0),
            "skin `{skin}` builds too few controls to cost"
        );
        assert!(!report.table.is_empty(), "skin `{skin}` has no table");
    }
}
