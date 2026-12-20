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
