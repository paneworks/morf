-- The widget contract: what every theme answers to, as data.
--
-- The list is libadwaita's, with the GTK 4 widgets libadwaita styles: each
-- widget named after its Adw or GTK class in snake case without the
-- prefix (`AdwActionRow` is `action_row`), its variants the Adwaita style
-- classes it takes (`suggested`, `flat`, `pill`, ...). A theme defines the
-- tokens and a skin for each archetype, display widget and shell control;
-- the widgets themselves are built by `lib.kit.widgets` for every theme
-- alike.
--
--   api          the contract's version
--   tokens       the named colours, type, shape and motion a theme sets;
--                `roles`, the colours every skin names its own way, and
--                `space`, its spacing steps and heights
--   shape        what each structured `shape` token holds
--   vocabularies each vocabulary's own token names and the role each
--                stands for (`windows`: libadwaita's colour names)
--   widgets      `archetypes`, behaviours with no look (morf-kit), each
--                with the widgets made from it; `display`, widgets that
--                take no input; `composites`, built from archetypes
--                (lib.kit.composites); `editor`, the Canvas and Dock
--                archetypes, which a theme may skip
--   windows      an application's windows, dialogs and popups: their
--                `archetypes` and `composites`, and `chrome`, the
--                window's own slots a skin draws
--   shell        what a desktop shell draws: `archetypes`, its behaviours
--                with no look (morf-kit), each with the widgets made from
--                it; `composites`, each for the surface that needs it;
--                and `controls`, drawings a skin gives by name
--
-- An archetype's `roles`, `settings`, `state`, `signals`, `keys` and
-- `slots` are morf-kit's own (`morf.kit.native`), read when first asked
-- for.

local native = require("morf.kit.native")

local M = {}

--- The contract's version: raised whenever what a kit must give changes.
M.api = 1

-- ----------------------------------------------------------------- tokens --
--
-- libadwaita's named colours, snake case without `_color`; its type
-- classes; the radii and opacities its stylesheet is written in, and how a
-- skin's shapes are cut, edged, joined, outlined and lifted (`M.shape`);
-- its spring presets and easing names.

M.tokens = {
  colors = {
    "accent_bg", "accent_fg", "accent",
    "destructive_bg", "destructive_fg", "destructive",
    "success_bg", "success_fg", "success",
    "warning_bg", "warning_fg", "warning",
    "error_bg", "error_fg", "error",
    "window_bg", "window_fg",
    "view_bg", "view_fg",
    "headerbar_bg", "headerbar_fg", "headerbar_border", "headerbar_backdrop", "headerbar_shade",
    "sidebar_bg", "sidebar_fg", "sidebar_backdrop", "sidebar_border", "sidebar_shade",
    "secondary_sidebar_bg", "secondary_sidebar_fg", "secondary_sidebar_backdrop", "secondary_sidebar_border",
    "secondary_sidebar_shade",
    "card_bg", "card_fg", "card_shade",
    "dialog_bg", "dialog_fg",
    "popover_bg", "popover_fg", "popover_shade",
    "thumbnail_bg", "thumbnail_fg",
    "shade", "border", "scrollbar_outline",
  },
  type = { "title_1", "title_2", "title_3", "title_4", "heading", "body", "caption_heading", "caption",
    "monospace", "numeric" },
  shape = { "window_radius", "dialog_radius", "card_radius", "button_radius", "popover_radius",
    "border_opacity", "dim_opacity", "focus_ring_width", "corner", "edge", "edge_grid", "seam", "stroke", "depth" },
  motion = { "spring", "spring_snappy", "spring_gentle", "duration_short", "duration_normal", "duration_long",
    "easing" },
  -- The colours a skin's palette gives, by what each is for: the grounds
  -- (the window's, content's, side panels', cards', what floats, what
  -- stands on top, and the inverse one tooltips and toasts take), the ink
  -- on them, lines, a control's trough, knob and focus ring, the accent,
  -- each status as a fill, the ink on it and as text, shadows and scrims.
  roles = {
    "surface", "surface_content", "surface_side", "surface_raised", "surface_float", "surface_top",
    "surface_inverse",
    "ink", "ink_dim", "ink_faint", "ink_inverse",
    "line", "line_strong",
    "track", "knob", "focus",
    "accent_fill", "accent_ink", "accent_text", "accent_soft", "accent_soft_ink",
    "good", "good_ink", "good_text", "warn", "warn_ink", "warn_text",
    "bad", "bad_ink", "bad_text", "info", "info_ink", "info_text",
    "shade", "scrim",
  },
  -- Spacing steps and the heights controls, rows and header bars stand.
  space = { "xxs", "xs", "s", "m", "l", "xl", "control_height", "row_height", "header_height" },
}

--- What the structured shape tokens hold: `corner`, a `{ kind, radius }`
--- for each of `sizes` (`kind` one of `corners`; `steps` cuts a corner in
--- steps of `edge_grid`; `full` takes a radius past half the shorter
--- side); `edge`, one of `edges`, and `edge_grid`, the grid in px a
--- `grid` or `pixel` edge snaps to; `seam`, `{ profile, blend }` where shapes join
--- (`profile` one of `seams`, `blend` its radius); `stroke`, `{ width,
--- dash, dash_offset, trim_start, trim_end }` (dash and gap lengths, where
--- along them it starts, the part of the outline drawn);
--- `depth`, for each of `depths` (a drop shadow, a glow around, a shadow
--- within) the fields `depth` names, each `{ name, least, most }`;
--- `pill`, how what is round-ended is cut (one of `pills`), `lift`, how
--- a card stands off its ground (`lifts`), `field`, how a search entry
--- and a spin button are cut (`fields`), `fab`, how a floating action
--- button is cut (`fabs`), `flat` (true), nothing casts a shadow.
M.shape = {
  sizes = { "none", "small", "medium", "large", "full" },
  corners = { "round", "chamfer", "notch", "square", "steps" },
  edges = { "smooth", "hard", "grid", "pixel" },
  seams = { "quadratic", "circular", "chamfer", "stairs", "groove" },
  depths = { "shadow", "glow", "inner" },
  pills = { "round", "cut", "square" },
  lifts = { "shade", "outline" },
  fields = { "box", "pill" },
  fabs = { "disc", "box" },
  depth = { { "offset_y" }, { "blur", 0 }, { "spread" }, { "opacity", 0, 1 } },
}

-- ----------------------------------------------------------- vocabularies --
--
-- A vocabulary's own colour names, each standing for a role unless a skin
-- gives it a colour of its own.

local function statuses(map, from, to)
  map[from .. "_bg"], map[from .. "_fg"], map[from] = to, to .. "_ink", to .. "_text"
end

local windows = {
  accent_bg = "accent_fill", accent_fg = "accent_ink", accent = "accent_text",
  window_bg = "surface", window_fg = "ink", view_bg = "surface_content", view_fg = "ink",
  headerbar_bg = "surface_raised", headerbar_fg = "ink", headerbar_border = "ink", headerbar_backdrop = "surface",
  headerbar_shade = "shade",
  sidebar_bg = "surface_side", sidebar_fg = "ink", sidebar_backdrop = "surface_side", sidebar_border = "line",
  sidebar_shade = "shade",
  secondary_sidebar_bg = "surface_side", secondary_sidebar_fg = "ink", secondary_sidebar_backdrop = "surface_side",
  secondary_sidebar_border = "line", secondary_sidebar_shade = "shade",
  card_bg = "surface_raised", card_fg = "ink", card_shade = "shade",
  dialog_bg = "surface_top", dialog_fg = "ink",
  popover_bg = "surface_float", popover_fg = "ink", popover_shade = "shade",
  thumbnail_bg = "surface_raised", thumbnail_fg = "ink",
  shade = "shade", border = "line", scrollbar_outline = "surface",
}
statuses(windows, "destructive", "bad")
statuses(windows, "error", "bad")
statuses(windows, "success", "good")
statuses(windows, "warning", "warn")

M.vocabularies = { windows = { colors = windows } }

-- ------------------------------------------------------------- archetypes --
--
-- Each archetype: its Adw or GTK model and its widgets -- `name`, the
-- class it is, and `variants` (style classes) where it takes any; its
-- roles, settings, state, signals, keys and slots come from morf-kit.

local function w(name, adw, variants) return { name = name, adw = adw, variants = variants } end

-- An archetype's lists, each read from morf-kit once.
local NATIVE = {
  roles = native.roles, settings = native.settings, signals = native.signals, keys = native.keys,
  slots = native.slots,
  state = function(name)
    local id, state = native.new(name, {})
    native.drop(id)
    local fields = {}
    for field in pairs(state) do fields[#fields + 1] = field end
    table.sort(fields)
    return fields
  end,
}

local function archetype(name, entry)
  entry.name = name
  return setmetatable(entry, { __index = function(self, field)
    local read = NATIVE[field]
    if not read then return nil end
    local value = read(name)
    rawset(self, field, value)
    return value
  end })
end

local function c(name, adw, parts, variants, drawn)
  return { name = name, adw = adw, parts = parts, variants = variants, drawn = drawn }
end

-- ---------------------------------------------------------------- widgets --
--
-- Controls and what is built from them.

M.widgets = {}

M.widgets.archetypes = {
  Press = archetype("Press", { adw = "GtkButton",
    widgets = {
      w("button", "GtkButton", { "suggested", "destructive", "flat", "raised", "opaque", "pill", "circular", "osd" }),
      w("toggle_button", "GtkToggleButton", { "flat" }),
      w("check_button", "GtkCheckButton", { "selection_mode" }),
      w("switch", "GtkSwitch"),
      w("link_button", "GtkLinkButton"),
      w("menu_item", "GtkPopoverMenu"),
      w("tab_button", "AdwTabButton"),
    } }),
  Range = archetype("Range", { adw = "GtkRange",
    widgets = {
      w("scale", "GtkScale", { "osd" }),
      w("spin_button", "GtkSpinButton"),
      w("scrollbar", "GtkScrollbar", { "overlay" }),
    } }),
  -- (Only inside color_chooser: its colour plane.)
  Plane = archetype("Plane", { adw = "GtkColorChooserWidget", widgets = {} }),
  Selection = archetype("Selection", { adw = "AdwToggleGroup",
    widgets = {
      w("toggle_group", "AdwToggleGroup"),
      w("view_switcher", "AdwViewSwitcher"),
      w("inline_view_switcher", "AdwInlineViewSwitcher"),
      w("view_switcher_bar", "AdwViewSwitcherBar"),
      w("stack_switcher", "GtkStackSwitcher"),
      w("carousel_indicator_dots", "AdwCarouselIndicatorDots"),
      w("carousel_indicator_lines", "AdwCarouselIndicatorLines"),
      w("view_switcher_sidebar", "AdwViewSwitcherSidebar"),
    } }),
  TextField = archetype("TextField", { adw = "GtkEditable",
    widgets = {
      w("entry", "GtkEntry"),
      w("password_entry", "GtkPasswordEntry"),
      w("search_entry", "GtkSearchEntry"),
      w("text_view", "GtkTextView"),
      w("editable_label", "GtkEditableLabel"),
    } }),
  Scroll = archetype("Scroll", { adw = "GtkScrolledWindow",
    widgets = {
      w("scrolled_window", "GtkScrolledWindow", { "undershoot_top", "undershoot_bottom" }),
    } }),
  Collection = archetype("Collection", { adw = "GtkListView",
    widgets = {
      w("list_view", "GtkListView", { "navigation_sidebar", "rich_list" }),
      w("grid_view", "GtkGridView"),
      w("column_view", "GtkColumnView", { "data_table" }),
      w("list_box", "GtkListBox", { "boxed_list", "boxed_list_separate" }),
      w("flow_box", "GtkFlowBox"),
      w("tree_expander", "GtkTreeExpander"),
    } }),
  Disclosure = archetype("Disclosure", { adw = "GtkExpander",
    widgets = {
      w("expander", "GtkExpander"),
      w("revealer", "GtkRevealer"),
    } }),
  Drag = archetype("Drag", { adw = "GtkGesture",
    modes = { "move", "resize", "split", "reorder", "swipe", "transfer" },
    widgets = {
      w("paned", "GtkPaned", { "wide" }),
      w("window_handle", "GtkWindowHandle"),
      w("drag_source", "GtkDragSource"),
      w("drop_target", "GtkDropTarget"),
    } }),
  Navigation = archetype("Navigation", { adw = "AdwNavigationView",
    widgets = {
      w("navigation_view", "AdwNavigationView"),
      w("view_stack", "AdwViewStack"),
      w("stack", "GtkStack"),
      w("carousel", "AdwCarousel"),
      w("tab_view", "AdwTabView"),
    } }),
}

-- Widgets that take no input, each skinned by name like everything else.
M.widgets.display = {
  w("label", "GtkLabel", { "title_1", "title_2", "title_3", "title_4", "heading", "body", "caption",
    "caption_heading", "monospace", "numeric", "dim", "accent", "success", "warning", "error" }),
  w("image", "GtkImage"),
  w("avatar", "AdwAvatar"),
  w("spinner", "AdwSpinner"),
  w("progress_bar", "GtkProgressBar", { "osd" }),
  w("level_bar", "GtkLevelBar"),
  w("battery"),
  w("separator", "GtkSeparator", { "spacer" }),
  w("status_page", "AdwStatusPage", { "compact", "spinner" }),
  w("shortcut_label", "GtkShortcutLabel"),
  w("window_title", "AdwWindowTitle"),
  w("button_content", "AdwButtonContent"),
  w("box", "GtkBox", { "card", "linked", "toolbar", "osd", "boxed_list", "view" }),
  w("frame", "GtkFrame"),
}

-- Built from archetypes (library/lib/kit/composites/), shared by every
-- theme; `parts` are the archetypes each is made of. Those with no Adw or
-- GTK class (`adw` nil) are the kit's own; those `drawn` a skin draws by
-- name (`kit.skins.<name>`), the rest draw themselves.
M.widgets.composites = {
  c("accordion", nil, { "Disclosure" }, nil, true),
  c("action_row", "AdwActionRow", { "Press" }, { "property" }),
  c("activity_timeline", nil, {}),
  c("badge", nil, {}),
  c("banner", "AdwBanner", { "Disclosure", "Press" }),
  c("bar_chart", nil, { "Selection" }),
  c("breadcrumb", nil, { "Press" }),
  c("button_row", "AdwButtonRow", { "Press" }),
  c("calendar", "GtkCalendar", { "Selection", "Press" }),
  c("chip", nil, { "Press" }),
  c("code_view", nil, { "Press" }),
  c("color_chooser", "GtkColorChooserWidget", { "Plane", "Range", "Selection", "TextField" }),
  c("combo_row", "AdwComboRow", { "Press", "Popup", "Selection" }),
  c("command_palette", nil, { "Popup", "TextField", "Scroll" }),
  c("context_menu", nil, { "Popup" }),
  c("donut_chart", nil, {}),
  c("drawing_canvas", nil, { "Canvas", "Press" }),
  c("drop_down", "GtkDropDown", { "Press", "Popup", "Selection" }),
  c("drop_zone", nil, { "Press" }),
  c("emoji_chooser", "GtkEmojiChooser", { "TextField", "Selection", "Popup" }),
  c("entry_row", "AdwEntryRow", { "TextField" }),
  c("expander_row", "AdwExpanderRow", { "Disclosure", "Press" }),
  c("file_chooser", "GtkFileChooserWidget", { "Shell", "Collection", "Navigation", "TextField" }),
  c("floating_button", nil, { "Press" }, { "suggested", "destructive", "card", "osd" }),
  c("floating_toolbar", nil, { "Press" }, { "osd" }),
  c("font_chooser", "GtkFontChooserWidget", { "TextField", "Collection" }),
  c("infinite_canvas", nil, { "Canvas", "Press" }),
  c("info_bar", "GtkInfoBar", { "Press" }),
  c("kanban", nil, { "Press" }),
  c("media_controls", "GtkMediaControls", { "Press", "Range" }),
  c("menu_bar", nil, { "Selection", "Popup" }),
  c("menu_button", "GtkMenuButton", { "Press", "Popup" }, { "flat", "circular", "pill", "suggested" }),
  c("overlay", "GtkOverlay", {}),
  c("pagination", nil, { "Press" }),
  c("password_entry_row", "AdwPasswordEntryRow", { "TextField" }),
  c("pin_input", nil, { "TextField" }),
  c("preferences_group", "AdwPreferencesGroup", { "Collection" }),
  c("preferences_page", "AdwPreferencesPage", { "Scroll" }),
  c("preferences_row", "AdwPreferencesRow", {}),
  c("progress_ring", nil, {}),
  c("range_slider", nil, { "Range" }, nil, true),
  c("rating", nil, { "Range" }, nil, true),
  c("search_bar", "GtkSearchBar", { "TextField", "Disclosure" }),
  c("shortcuts_item", "AdwShortcutsItem", {}),
  c("shortcuts_section", "AdwShortcutsSection", { "Collection" }),
  c("side_sheet", nil, { "Popup", "Press" }),
  c("sidebar", "AdwSidebar", { "Selection", "Disclosure" }),
  c("skeleton", nil, {}),
  c("sparkline", nil, {}),
  c("spin_row", "AdwSpinRow", { "Range" }),
  c("split_button", "AdwSplitButton", { "Press", "Popup" }, { "suggested", "destructive", "flat" }),
  c("stepper", nil, { "Selection" }),
  c("switch_row", "AdwSwitchRow", { "Press" }),
  c("tab_bar", "AdwTabBar", { "Selection", "Drag", "Press" }),
  c("tab_overview", "AdwTabOverview", { "Collection", "Popup" }),
  c("tag_input", nil, { "TextField", "Press" }),
  c("time_picker", nil, { "Press" }),
  c("date_picker", nil, { "Press", "Popup", "Selection" }),
}

-- A world a viewport looks into, and panels the user rearranges: mara's
-- graph, canvas, board, map and image views, its shelves and tabbed panes.
M.widgets.editor = {
  Canvas = archetype("Canvas", {
    tools = { "select", "pan", "point", "line", "rect", "ellipse", "polyline", "polygon", "freehand", "connect",
      "brush", "zoom" },
    widgets = { w("zoomable_canvas"), w("node_graph"), w("whiteboard"), w("diagram"), w("map_view"),
      w("image_viewer"), w("chart_inspector"), w("timeline_track"), w("drawing_board") } }),
  Dock = archetype("Dock", {
    widgets = { w("dock_area"), w("shelf_dock"), w("tabbed_container"), w("document_tabs"), w("tool_windows") } }),
}

-- ---------------------------------------------------------------- windows --
--
-- An application's windows and what opens over them.

M.windows = {}

M.windows.archetypes = {
  Popup = archetype("Popup", { adw = "GtkPopover",
    widgets = {
      w("popover", "GtkPopover"),
      w("popover_menu", "GtkPopoverMenu"),
      w("popover_menu_bar", "GtkPopoverMenuBar"),
      w("tooltip", "GtkTooltip"),
      w("dialog", "AdwDialog"),
      w("alert_dialog", "AdwAlertDialog"),
      w("bottom_sheet", "AdwBottomSheet"),
    } }),
  Shell = archetype("Shell", { adw = "AdwApplicationWindow",
    widgets = {
      w("application_window", "AdwApplicationWindow"),
      w("header_bar", "AdwHeaderBar", { "flat" }),
      w("toolbar_view", "AdwToolbarView", { "raised", "flat" }),
      w("navigation_split_view", "AdwNavigationSplitView"),
      w("overlay_split_view", "AdwOverlaySplitView"),
      w("breakpoint_bin", "AdwBreakpointBin"),
      w("clamp", "AdwClamp"),
      w("multi_layout_view", "AdwMultiLayoutView"),
    } }),
}

-- The window's own pieces a skin draws as `skins.Window`, one drawing a
-- slot (morf-kit's slots for `Window`): its shadow and frame, the header
-- bar's ground, a title button's glyph, a resize edge, and the grounds a
-- dialog, a popover, a menu, a tooltip and a drop-down list are drawn on.
M.windows.chrome = { name = "Window", slots = native.slots("Window") }

M.windows.composites = {
  c("about_dialog", "AdwAboutDialog", { "Popup", "Navigation" }),
  c("preferences_dialog", "AdwPreferencesDialog", { "Popup", "Navigation", "Selection" }),
  c("shortcuts_dialog", "AdwShortcutsDialog", { "Popup", "Collection", "TextField" }),
  c("toast_overlay", "AdwToastOverlay", { "Popup", "Press" }),
}

-- ------------------------------------------------------------------ shell --
--
-- What a desktop shell draws; nothing joins without a surface that needs it.

M.shell = {}

-- The bars, docks, notices, session screens and backdrops of a desktop,
-- each with what it is for (`surface`).
M.shell.archetypes = {
  Panel = archetype("Panel", { surface = "a bar along an edge of the screen", widgets = { w("panel") } }),
  AppDock = archetype("AppDock", { surface = "a dock or taskbar of applications",
    widgets = { w("app_dock"), w("taskbar") } }),
  Launcher = archetype("Launcher", { surface = "an application launcher or run prompt", widgets = { w("launcher") } }),
  Workspaces = archetype("Workspaces", { surface = "a bar's workspace indicator",
    widgets = { w("workspace_indicator") } }),
  TrayItem = archetype("TrayItem", { surface = "a StatusNotifier item in a bar", widgets = { w("tray_icon") } }),
  Notification = archetype("Notification", { surface = "one notification, a popup's or a centre's",
    widgets = { w("notification_card") } }),
  NotificationList = archetype("NotificationList", { surface = "the notification centre",
    widgets = { w("notification_center") } }),
  Osd = archetype("Osd", { surface = "volume and brightness pop-ups", widgets = { w("level_osd") } }),
  QuickTile = archetype("QuickTile", { surface = "quick settings", widgets = { w("quick_tile") } }),
  AuthForm = archetype("AuthForm", { surface = "the lock screen and a polkit agent",
    widgets = { w("lock_form"), w("auth_dialog") } }),
  Greeter = archetype("Greeter", { surface = "a display manager's login screen", widgets = { w("greeter") } }),
  Keyboard = archetype("Keyboard", { surface = "an on-screen keyboard", widgets = { w("osk") } }),
  WindowSwitcher = archetype("WindowSwitcher", { surface = "Alt+Tab", widgets = { w("window_switcher") } }),
  Backdrop = archetype("Backdrop", { surface = "the wallpaper", widgets = { w("wallpaper") } }),
}

M.shell.composites = {
  { name = "notification", surface = "the notification popups and centre",
    parts = { "Popup", "Collection", "Notification" } },
  { name = "osd", surface = "volume and brightness pop-ups", parts = { "Osd" } },
  { name = "tray_item", surface = "a StatusNotifier item in a bar", parts = { "TrayItem", "Popup" } },
}

-- Drawings a skin gives by name (`kit.skins.<name>`), called with `args`:
-- `t` a Press's state where a control has one, `spec` its settings.
M.shell.controls = {
  { name = "shell_icon", args = { "name", "size", "color", "props" }, draws = "an icon by name" },
  { name = "shell_state_ink", args = { "spec" }, draws = "a toggle tile's ink as a binding, by `spec.on`" },
  { name = "shell_card", args = { "spec" }, draws = "a card that holds a group of controls" },
  { name = "shell_tile", args = { "spec" }, draws = "a quick-settings toggle tile" },
  { name = "shell_tabs", args = { "t", "spec" }, draws = "a tab bar" },
  { name = "shell_button", args = { "t", "spec" }, draws = "a button, as the skin's Press draws one" },
  { name = "shell_switch", args = { "t", "spec" }, draws = "a switch, as the skin's Press draws one" },
  { name = "shell_slider", args = { "t", "spec" }, draws = "a slider with its icon and reading" },
}

-- ------------------------------------------------------------------ index --

--- Every archetype of the widgets and windows sections, by name.
function M.archetypes()
  local out = {}
  for _, section in ipairs { M.widgets, M.windows } do
    for name, entry in pairs(section.archetypes) do out[name] = entry end
  end
  return out
end

--- Every composite: the widgets', the windows' and the shell's.
function M.composites()
  local out = {}
  for _, list in ipairs { M.widgets.composites, M.windows.composites, M.shell.composites } do
    for _, entry in ipairs(list) do out[#out + 1] = entry end
  end
  return out
end

--- Where `name` is: its group (`archetypes`, `editor`, `shell`,
--- `display`, `composites` or `controls`), its entry and, for an
--- archetype's widget, the archetype.
function M.locate(name)
  for group, archetypes in pairs { archetypes = M.archetypes(), editor = M.widgets.editor, shell = M.shell.archetypes } do
    for archetype, entry in pairs(archetypes) do
      for _, widget in ipairs(entry.widgets) do
        if widget.name == name then return group, widget, archetype end
      end
    end
  end
  for group, list in pairs { display = M.widgets.display, composites = M.composites(), controls = M.shell.controls } do
    for _, entry in ipairs(list) do
      if entry.name == name then return group, entry end
    end
  end
end

return M
