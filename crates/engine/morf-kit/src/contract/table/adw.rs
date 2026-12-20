//! The contracts of the archetypes that model one Adw object each.

use super::Contract;

pub(super) const SWIPE_TRACKER: Contract = Contract {
    settings: &[
        "snap_points",
        "progress",
        "distance",
        "cancel_progress",
        "orientation",
        "reversed",
        "allow_mouse_drag",
        "allow_long_swipes",
        "lower_overshoot",
        "upper_overshoot",
    ],
    signals: &["prepare", "begin_swipe", "update_swipe", "end_swipe"],
    keys: &[],
};

pub(super) const BREAKPOINT: Contract = Contract {
    settings: &["conditions", "width", "height", "text_scale"],
    signals: &["apply", "unapply"],
    keys: &[],
};

pub(super) const SIDEBAR: Contract = Contract {
    settings: &["items", "mode", "selected"],
    signals: &["selected", "activated"],
    keys: &["Up", "Down", "Home", "End", "Return", "KP_Enter", "space"],
};

pub(super) const TOASTS: Contract = Contract {
    settings: &[],
    signals: &["shown", "hidden", "dismissed", "button_clicked"],
    keys: &[],
};

pub(super) const CAROUSEL: Contract = Contract {
    settings: &[
        "n_pages",
        "position",
        "interactive",
        "allow_mouse_drag",
        "allow_long_swipes",
        "allow_scroll_wheel",
        "spacing",
        "reveal_duration",
        "scroll_params",
        "orientation",
        "wrap",
    ],
    signals: &["page_changed", "animate", "wheel_pause"],
    keys: &["Left", "Right", "Up", "Down", "Home", "End"],
};

pub(super) const TABS: Contract = Contract {
    settings: &["shortcuts", "confirm_close"],
    signals: &[
        "selected",
        "attached",
        "detached",
        "reordered",
        "close_page",
        "closed",
    ],
    keys: &[
        "ctrl+Tab",
        "ctrl+ISO_Left_Tab",
        "ctrl+Page_Up",
        "ctrl+Page_Down",
        "ctrl+Home",
        "ctrl+End",
        "alt+0",
        "alt+1",
        "alt+2",
        "alt+3",
        "alt+4",
        "alt+5",
        "alt+6",
        "alt+7",
        "alt+8",
        "alt+9",
    ],
};

pub(super) const ALERT_RESPONSES: Contract = Contract {
    settings: &["responses", "default_response", "close_response"],
    signals: &["response"],
    keys: &["Escape", "Return", "KP_Enter"],
};

pub(super) const SPLIT_BUTTON: Contract = Contract {
    settings: &["direction"],
    signals: &["clicked", "toggle_menu", "focus_part"],
    keys: &["Escape", "Left", "Right", "Up", "Down"],
};
