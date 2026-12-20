//! What a control is to a screen reader: the role its archetype and widget
//! give it, the role of the items it makes (a tab list's tabs, a list's
//! rows), and the accessible states read off its live state.
//!
//! Roles are the engine's names (`morf_scene::accessible`): snake case,
//! `"button"`, `"check_box"`, `"tab_list"`, ... The glue sets them on the
//! control's node; a configuration's own `accessible_role` wins.

use morf_value::IpcValue;

/// An archetype's roles: the one its widgets play unless named here, the
/// one a checkable press plays, and each named widget's own.
struct Roles {
    default: &'static str,
    checkable: Option<&'static str>,
    widgets: &'static [(&'static str, &'static str)],
}

fn roles(archetype: &str) -> Roles {
    let plain = |default| Roles {
        default,
        checkable: None,
        widgets: &[],
    };
    let named = |default, widgets| Roles {
        default,
        checkable: None,
        widgets,
    };
    match archetype {
        "Press" => Roles {
            default: "button",
            checkable: Some("toggle_button"),
            widgets: &[
                ("switch", "switch"),
                ("check_button", "check_box"),
                ("link_button", "link"),
                ("menu_item", "menu_item"),
                ("toggle_button", "toggle_button"),
            ],
        },
        "Range" => named(
            "slider",
            &[("spin_button", "spin_button"), ("scrollbar", "scroll_bar")],
        ),
        "Plane" => plain("slider"),
        "Selection" => named(
            "tab_list",
            &[
                ("toggle_group", "radio_group"),
                ("day_grid", "grid"),
                ("swatch_grid", "grid"),
                ("emoji_grid", "grid"),
                ("sidebar_list", "list_box"),
                ("menu_bar", "menu_bar"),
                ("bar_chart", "list_box"),
            ],
        ),
        "Popup" => named(
            "dialog",
            &[
                ("popover_menu", "menu"),
                ("popover_menu_bar", "menu"),
                ("tooltip", "tooltip"),
                ("dropdown", "list_box"),
                ("alert_dialog", "alert_dialog"),
                ("toast", "status"),
                ("notification", "status"),
                ("banner", "alert"),
            ],
        ),
        "TextField" => named(
            "text_field",
            &[
                ("password_entry", "password_text"),
                ("search_entry", "search_field"),
                ("text_view", "text_area"),
            ],
        ),
        "Scroll" => plain("scroll_pane"),
        "Collection" => named(
            "list",
            &[
                ("grid_view", "grid"),
                ("flow_box", "grid"),
                ("column_view", "table"),
                ("tree_expander", "tree"),
            ],
        ),
        "Disclosure" => named("button", &[("revealer", "group")]),
        "Drag" => named("group", &[("paned", "splitter"), ("window_handle", "grip")]),
        "Navigation" => named("group", &[("tab_view", "tab_panel")]),
        "Shell" => plain("application"),
        "Canvas" => named("group", &[("image_viewer", "image")]),
        "Panel" | "AppDock" => plain("toolbar"),
        "Launcher" => plain("dialog"),
        "Workspaces" => plain("tab_list"),
        "TrayItem" => plain("button"),
        "Notification" => plain("status"),
        "NotificationList" => plain("list"),
        "Osd" => plain("meter"),
        "QuickTile" => plain("toggle_button"),
        "AuthForm" => plain("form"),
        "Greeter" => plain("radio_group"),
        "WindowSwitcher" => plain("list_box"),
        "Backdrop" => plain("image"),
        _ => plain("group"),
    }
}

/// The role of a control of `archetype` drawn as `widget`; `checkable` makes
/// a plain press a toggle button.
pub fn role_of(archetype: &str, widget: &str, checkable: bool) -> &'static str {
    let roles = roles(archetype);
    roles
        .widgets
        .iter()
        .find(|(name, _)| *name == widget)
        .map(|(_, role)| *role)
        .or(roles.checkable.filter(|_| checkable))
        .unwrap_or(roles.default)
}

/// Every role a control of `archetype` plays, whatever its widget: the
/// default first.
pub fn roles_of(archetype: &str) -> Vec<&'static str> {
    let roles = roles(archetype);
    let mut out = vec![roles.default];
    let named = roles.widgets.iter().map(|(_, role)| *role);
    for role in roles.checkable.into_iter().chain(named) {
        if !out.contains(&role) {
            out.push(role);
        }
    }
    out
}

/// The role of each item a control of `archetype` drawn as `widget` makes,
/// or `None` when it makes none.
pub fn item_role(archetype: &str, widget: &str) -> Option<&'static str> {
    Some(match (archetype, role_of(archetype, widget, false)) {
        ("Selection" | "Collection", "tab_list") => "tab",
        ("Selection" | "Collection", "radio_group") => "radio_button",
        ("Selection" | "Collection", "grid") => "grid_cell",
        ("Selection" | "Collection", "navigation") => "link",
        ("Selection" | "Collection", "list_box") => "list_box_option",
        ("Selection", "menu_bar") => "menu_item",
        ("Collection", "list") => "list_item",
        ("Collection", "table" | "tree_grid") => "row",
        ("Collection", "tree") => "tree_item",
        ("Popup", "menu") => "menu_item",
        ("Popup", "list_box") => "list_box_option",
        ("AppDock", _) | ("Keyboard", _) => "button",
        ("Launcher", _) | ("WindowSwitcher", _) => "list_box_option",
        ("Workspaces", _) => "tab",
        ("NotificationList", _) => "list_item",
        ("Greeter", _) => "radio_button",
        _ => return None,
    })
}

/// The accessible states a control's live state says, as the entries of
/// its node's `accessible` table: `checked` (true, false or `"mixed"`),
/// `expanded`, `disabled`, `pressed`, `read_only`, `modal`, `value`,
/// `minimum`, `maximum`, `step`, `orientation`, `placeholder`. A state the
/// archetype does not have is left out.
pub fn states_of(
    archetype: &str,
    role: &str,
    state: &[(String, IpcValue)],
) -> Vec<(String, IpcValue)> {
    let get = |name: &str| state.iter().find(|(k, _)| k == name).map(|(_, v)| v);
    let truth = |name: &str| matches!(get(name), Some(IpcValue::Boolean(true)));
    let mut out: Vec<(String, IpcValue)> = Vec::new();
    let mut put = |k: &str, v: IpcValue| out.push((k.to_owned(), v));
    if let Some(IpcValue::Boolean(enabled)) = get("enabled") {
        put("disabled", (!enabled).into());
    }
    match archetype {
        "Press" => {
            let checkable = truth("checkable")
                || matches!(
                    role,
                    "switch" | "check_box" | "radio_button" | "toggle_button"
                )
                || matches!(role, "menu_item_check" | "menu_item_radio");
            if checkable {
                if truth("partial") {
                    put("checked", "mixed".into());
                } else {
                    put("checked", truth("checked").into());
                }
            }
            if role == "button" && truth("down") {
                put("pressed", true.into());
            }
        }
        "Range" | "Plane" => {
            let number = |name: &str| match get(name) {
                Some(IpcValue::Number(n)) => Some(*n),
                Some(IpcValue::Integer(n)) => Some(*n as f64),
                _ => None,
            };
            let (value, from, to, step) = if archetype == "Plane" {
                (
                    number("x"),
                    number("x_from"),
                    number("x_to"),
                    number("step_x"),
                )
            } else {
                (
                    number("value"),
                    number("from"),
                    number("to"),
                    number("step"),
                )
            };
            if let Some(v) = value {
                put("value", v.into());
            }
            if let (Some(a), Some(b)) = (from, to) {
                put("minimum", a.min(b).into());
                put("maximum", a.max(b).into());
            }
            if let Some(s) = step.filter(|s| *s > 0.0) {
                put("step", s.into());
            }
            if let Some(IpcValue::String(o)) = get("orientation") {
                put("orientation", o.clone().into());
            }
        }
        "TextField" => {
            if let Some(IpcValue::String(text)) = get("text") {
                // A password's characters are never read out.
                if role != "password_text" {
                    put("value", text.clone().into());
                }
            }
            put("read_only", truth("read_only").into());
            if let Some(IpcValue::String(p)) = get("placeholder") {
                put("placeholder", p.clone().into());
            }
        }
        "Disclosure" => put("expanded", truth("expanded").into()),
        "Popup" => put("modal", truth("modal").into()),
        "Collection" | "Selection" => {
            if let Some(IpcValue::String(o)) = get("orientation") {
                put("orientation", o.clone().into());
            }
        }
        _ => {}
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roles_follow_the_widget() {
        assert_eq!(role_of("Press", "button", false), "button");
        assert_eq!(role_of("Press", "button", true), "toggle_button");
        assert_eq!(role_of("Press", "switch", false), "switch");
        assert_eq!(role_of("Selection", "view_switcher", false), "tab_list");
        assert_eq!(item_role("Selection", "view_switcher"), Some("tab"));
        assert_eq!(item_role("Collection", "column_view"), Some("row"));
        assert_eq!(item_role("Press", "button"), None);
        assert_eq!(
            role_of("TextField", "password_entry", false),
            "password_text"
        );
        assert_eq!(
            roles_of("Press"),
            [
                "button",
                "toggle_button",
                "switch",
                "check_box",
                "link",
                "menu_item"
            ]
        );
        assert_eq!(roles_of("Scroll"), ["scroll_pane"]);
    }

    #[test]
    fn states_read_the_live_state() {
        let state = vec![
            ("enabled".to_owned(), IpcValue::Boolean(true)),
            ("checked".to_owned(), IpcValue::Boolean(true)),
        ];
        let out = states_of("Press", "switch", &state);
        assert!(out.contains(&("checked".to_owned(), IpcValue::Boolean(true))));
        assert!(out.contains(&("disabled".to_owned(), IpcValue::Boolean(false))));
        let field = vec![("text".to_owned(), IpcValue::String("hunter2".into()))];
        assert!(
            states_of("TextField", "password_text", &field)
                .iter()
                .all(|(k, _)| k != "value")
        );
    }
}
