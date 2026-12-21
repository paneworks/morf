//! The contracts of the desktop shell's archetypes.

use super::Contract;

pub(super) const PANEL: Contract = Contract {
    settings: &[
        "edge",
        "size",
        "exclusive",
        "autohide",
        "hide_delay",
        "peek",
    ],
    signals: &["revealed", "zone_changed"],
    keys: &[],
};

pub(super) const APP_DOCK: Contract = Contract {
    settings: &[
        "items",
        "focused",
        "edge",
        "autohide",
        "hide_delay",
        "magnify",
        "reach",
    ],
    signals: &["activated", "launched", "context", "revealed"],
    keys: &[
        "Left",
        "Right",
        "Up",
        "Down",
        "Home",
        "End",
        "Return",
        "KP_Enter",
        "space",
        "Menu",
        "shift+F10",
    ],
};

pub(super) const LAUNCHER: Contract = Contract {
    settings: &[
        "query", "count", "current", "wrap", "page", "skip", "stepping",
    ],
    signals: &[
        "query_changed",
        "current_changed",
        "activated",
        "dismissed",
        "step_requested",
    ],
    keys: &[
        "Up",
        "Down",
        "Tab",
        "ISO_Left_Tab",
        "ctrl+n",
        "ctrl+p",
        "Page_Up",
        "Page_Down",
        "Return",
        "KP_Enter",
        "Escape",
    ],
};

pub(super) const WORKSPACES: Contract = Contract {
    settings: &[
        "count",
        "current",
        "occupied",
        "urgent",
        "orientation",
        "wrap",
        "target",
    ],
    signals: &[
        "activated",
        "reactivated",
        "secondary_pressed",
        "rename_requested",
        "reorder_requested",
    ],
    keys: &["Left", "Right", "Up", "Down", "Home", "End"],
};

pub(super) const TRAY_ITEM: Contract = Contract {
    settings: &["status", "item_is_menu", "has_menu"],
    signals: &[
        "activated",
        "secondary_activated",
        "menu_requested",
        "scrolled",
    ],
    keys: &["Return", "KP_Enter", "space", "Menu", "shift+F10"],
};

pub(super) const NOTIFICATION: Contract = Contract {
    settings: &["urgency", "timeout", "actions", "resident", "expanded"],
    signals: &[
        "activated",
        "action_invoked",
        "dismissed",
        "toggled",
        "long_pressed",
    ],
    keys: &[
        "Delete",
        "BackSpace",
        "Escape",
        "Return",
        "KP_Enter",
        "space",
    ],
};

pub(super) const NOTIFICATION_LIST: Contract = Contract {
    settings: &["grouped", "peek", "owned", "headers", "has_more", "undo"],
    signals: &[
        "dismissed",
        "cleared",
        "activated",
        "group_toggled",
        "undo",
        "load_more",
        "section_action",
        "section_toggled",
        "group_action",
    ],
    keys: &[
        "Up",
        "Down",
        "Home",
        "End",
        "Delete",
        "BackSpace",
        "Return",
        "KP_Enter",
        "space",
        "Left",
        "Right",
    ],
};

pub(super) const OSD: Contract = Contract {
    settings: &["kind", "level", "maximum", "muted", "timeout"],
    signals: &["shown", "hidden"],
    keys: &[],
};

pub(super) const QUICK_TILE: Contract = Contract {
    settings: &["active", "toggleable", "has_detail", "detail_open"],
    signals: &["toggled", "detail_toggled", "long_pressed"],
    keys: &["space", "Return", "KP_Enter", "Left", "Right"],
};

pub(super) const AUTH_FORM: Contract = Contract {
    settings: &["fingerprint", "max_attempts", "lockout"],
    signals: &[
        "submitted",
        "accepted",
        "rejected",
        "locked",
        "ready",
        "cleared",
    ],
    keys: &["Return", "KP_Enter", "Escape"],
};

pub(super) const GREETER: Contract = Contract {
    settings: &["users", "sessions", "user", "session", "wrap"],
    signals: &["user_changed", "user_activated", "session_changed"],
    keys: &["Left", "Right", "Home", "End", "alt+Up", "alt+Down"],
};

pub(super) const KEYBOARD: Contract = Contract {
    settings: &["mode", "numbers", "lock_within"],
    signals: &["struck"],
    keys: &[],
};

pub(super) const WINDOW_SWITCHER: Contract = Contract {
    settings: &["count", "current", "wrap", "columns"],
    signals: &["opened", "current_changed", "activated", "canceled"],
    keys: &[
        "Tab",
        "ISO_Left_Tab",
        "Left",
        "Right",
        "Up",
        "Down",
        "Home",
        "End",
        "Return",
        "KP_Enter",
        "Escape",
    ],
};

pub(super) const BACKDROP: Contract = Contract {
    settings: &[
        "fit",
        "dim",
        "blur",
        "width",
        "height",
        "source_width",
        "source_height",
    ],
    signals: &["changed"],
    keys: &[],
};
