//! Each archetype's contract, by name.

mod adw;
mod desktop;
mod editor;

use self::adw::*;
use self::desktop::*;
use self::editor::*;
use super::Contract;

const SELECTION_KEYS: &[&str] = &[
    "Left",
    "Right",
    "Up",
    "Down",
    "Page_Up",
    "Page_Down",
    "Home",
    "End",
    "space",
    "Return",
    "KP_Enter",
    "ctrl+a",
    "alt+Left",
    "alt+Right",
    "alt+Up",
    "alt+Down",
    "text",
];

const CONTROL: Contract = Contract {
    settings: &[],
    signals: &["clicked"],
    keys: &[],
};

const PRESS: Contract = Contract {
    settings: &[
        "checkable",
        "checked",
        "tristate",
        "partial",
        "group",
        "exclusive",
        "allow_none",
        "auto_repeat",
        "repeat_delay",
        "repeat_interval",
        "hold",
    ],
    signals: &[
        "clicked",
        "toggled",
        "long_pressed",
        "double_clicked",
        "hold_canceled",
        "schedule_hold",
        "schedule_repeat",
        "focus_request",
    ],
    keys: &["space", "Return", "KP_Enter", "Left", "Right", "Up", "Down"],
};

const RANGE: Contract = Contract {
    settings: &[
        "from",
        "to",
        "value",
        "first",
        "second",
        "step",
        "page_step",
        "handle_size",
        "drag_mode",
        "drag_travel",
        "angle_from",
        "angle_sweep",
        "snap",
        "orientation",
        "live",
        "inverted",
        "logarithmic",
        "wrap",
        "wrap_mode",
        "climb_rate",
        "numeric",
        "update_policy",
        "range",
    ],
    signals: &["moved", "value_changed", "wrapped", "invalid"],
    keys: &[
        "Left",
        "Right",
        "Up",
        "Down",
        "Page_Up",
        "Page_Down",
        "Home",
        "End",
        "Tab",
        "ISO_Left_Tab",
    ],
};

const PLANE: Contract = Contract {
    settings: &[
        "x_from",
        "x_to",
        "y_from",
        "y_to",
        "step_x",
        "step_y",
        "x",
        "y",
        "y_up",
        "spring",
        "polar",
        "rest_x",
        "rest_y",
        "constraint",
    ],
    signals: &["moved", "value_changed"],
    keys: &["Left", "Right", "Up", "Down", "Page_Up", "Page_Down"],
};

const SELECTION: Contract = Contract {
    settings: &[
        "count",
        "labels",
        "current",
        "selected",
        "mode",
        "orientation",
        "wrap",
        "follow_focus",
        "reorderable",
        "columns",
        "page",
        "disabled",
    ],
    signals: &[
        "current_changed",
        "selection_changed",
        "activated",
        "reorder",
    ],
    keys: SELECTION_KEYS,
};

const POPUP: Contract = Contract {
    settings: &[
        "modal",
        "dim",
        "focus_on_open",
        "restore_focus",
        "can_close",
        "presentation",
        "placement",
        "close_policy",
    ],
    signals: &["opened", "closed", "close_attempt"],
    keys: &[
        "Escape", "Up", "Down", "Left", "Right", "Home", "End", "Return", "text",
    ],
};

const TEXT_FIELD: Contract = Contract {
    settings: &[
        "text",
        "placeholder",
        "echo",
        "read_only",
        "max_length",
        "validator",
        "minimum",
        "maximum",
        "required",
        "revert_on_escape",
        "capture",
        "show_apply_button",
    ],
    signals: &[
        "edited",
        "accepted",
        "invalid",
        "text_changed",
        "apply",
        "set_text",
        "captured",
    ],
    keys: &["any"],
};

const SCROLL: Contract = Contract {
    settings: &[
        "scroll_policy_x",
        "scroll_policy_y",
        "snap",
        "item_size",
        "step",
    ],
    signals: &["scrolled", "scroll_to", "reached_start", "reached_end"],
    keys: &[
        "Left",
        "Right",
        "Up",
        "Down",
        "Page_Up",
        "Page_Down",
        "space",
        "Home",
        "End",
    ],
};

const COLLECTION: Contract = Contract {
    settings: &[
        "count",
        "labels",
        "current",
        "selected",
        "mode",
        "orientation",
        "wrap",
        "follow_focus",
        "reorderable",
        "columns",
        "page",
        "disabled",
        "layout",
        "columns_spec",
        "tree_rows",
        "end_margin",
    ],
    signals: &[
        "current_changed",
        "selection_changed",
        "activated",
        "reorder",
        "end_reached",
        "expanded_changed",
        "sort_changed",
        "column_resized",
    ],
    keys: SELECTION_KEYS,
};

const DISCLOSURE: Contract = Contract {
    settings: &["expanded", "enable_expansion", "animated", "group"],
    signals: &[
        "toggled",
        "expanded",
        "collapsed",
        "clicked",
        "focus_request",
    ],
    keys: &["space", "Return", "KP_Enter", "Left", "Right", "Up", "Down"],
};

const DRAG: Contract = Contract {
    settings: &[
        "mode",
        "axis",
        "threshold",
        "minimum",
        "maximum",
        "extent",
        "swipe_distance",
        "swipe_speed",
        "value",
    ],
    signals: &[
        "drag_started",
        "dragged",
        "moved",
        "dropped",
        "swiped",
        "confirmed",
        "reorder",
    ],
    keys: &[
        "Left",
        "Right",
        "Up",
        "Down",
        "alt+Left",
        "alt+Right",
        "alt+Up",
        "alt+Down",
        "Return",
        "KP_Enter",
    ],
};

const NAVIGATION: Contract = Contract {
    settings: &["mode", "pages", "current", "wrap", "next_page", "records"],
    signals: &[
        "current_changed",
        "pushed",
        "popped",
        "replaced",
        "get_next_page",
    ],
    keys: &[
        "alt+Left",
        "alt+Right",
        "XF86Back",
        "XF86Forward",
        "Escape",
        "ctrl+Tab",
        "ctrl+ISO_Left_Tab",
        "Left",
        "Right",
    ],
};

const SHELL: Contract = Contract {
    settings: &[
        "breakpoints",
        "layouts",
        "collapse_below",
        "inspector_below",
        "regions",
        "width",
        "sidebar",
        "split",
        "sidebar_width",
        "sidebar_width_fraction",
        "min_sidebar_width",
        "max_sidebar_width",
        "pin_sidebar",
        "collapsed",
        "show_sidebar",
        "show_content",
        "top_bar_style",
        "bottom_bar_style",
        "reveal_top_bars",
        "reveal_bottom_bars",
        "extend_content_to_top_edge",
        "extend_content_to_bottom_edge",
    ],
    signals: &[
        "breakpoint",
        "collapsed",
        "sidebar_toggled",
        "show_content",
        "region",
    ],
    keys: &[
        "F9",
        "ctrl+b",
        "F6",
        "Escape",
        "XF86Back",
        "alt+Left",
        "alt+Right",
    ],
};

/// Every archetype `NativeKit` makes, by name, with its contract.
pub(super) const ALL: &[(&str, &Contract)] = &[
    ("Control", &CONTROL),
    ("Press", &PRESS),
    ("Range", &RANGE),
    ("Plane", &PLANE),
    ("Selection", &SELECTION),
    ("Popup", &POPUP),
    ("TextField", &TEXT_FIELD),
    ("Scroll", &SCROLL),
    ("Collection", &COLLECTION),
    ("Disclosure", &DISCLOSURE),
    ("Drag", &DRAG),
    ("Navigation", &NAVIGATION),
    ("Shell", &SHELL),
    ("Canvas", &CANVAS),
    ("Dock", &DOCK),
    ("SwipeTracker", &SWIPE_TRACKER),
    ("Breakpoint", &BREAKPOINT),
    ("Sidebar", &SIDEBAR),
    ("Toasts", &TOASTS),
    ("Carousel", &CAROUSEL),
    ("Tabs", &TABS),
    ("AlertResponses", &ALERT_RESPONSES),
    ("SplitButton", &SPLIT_BUTTON),
    ("Panel", &PANEL),
    ("AppDock", &APP_DOCK),
    ("Launcher", &LAUNCHER),
    ("Workspaces", &WORKSPACES),
    ("TrayItem", &TRAY_ITEM),
    ("Notification", &NOTIFICATION),
    ("NotificationList", &NOTIFICATION_LIST),
    ("Osd", &OSD),
    ("QuickTile", &QUICK_TILE),
    ("AuthForm", &AUTH_FORM),
    ("Greeter", &GREETER),
    ("Keyboard", &KEYBOARD),
    ("WindowSwitcher", &WINDOW_SWITCHER),
    ("Backdrop", &BACKDROP),
];

/// Every archetype's contract.
pub(super) fn all() -> impl Iterator<Item = &'static Contract> {
    ALL.iter().map(|(_, contract)| *contract)
}

pub(super) fn of(archetype: &str) -> Option<&'static Contract> {
    ALL.iter()
        .find(|(name, _)| *name == archetype)
        .map(|(_, contract)| *contract)
}
