-- libadwaita's API against morf: one row per class, interface, struct,
-- enum, bitfield and function of the reference (ADWAITA_PLAN.md §1),
-- reported on by `lib.kit.check.adwaita`.
--
-- A row: `class` (the Adw name), `kind`, `since` (the release it came
-- in), `name` (the morf name: snake case, no prefix), `archetype` (the
-- Rust archetype holding its logic), `api` (`module.field` it is reached
-- by when the contract does not hold it), `status` ("done", "partial",
-- "missing") and `gaps` (what a partial or missing row lacks, by plan
-- section).

local M = {}

M.reference = { version = "1.11.alpha", read = "2026-12-16",
  url = "https://gnome.pages.gitlab.gnome.org/libadwaita/doc/main/" }

local rows = {}
M.rows = rows

local function row(kind, class, since, name, status, extra)
  local r = { kind = kind, class = "Adw" .. class, since = since, name = name, status = status }
  for k, v in pairs(extra or {}) do r[k] = v end
  r.gaps = r.gaps or {}
  rows[#rows + 1] = r
  return r
end
local function class(...) return row("class", ...) end
local function enum(...) return row("enum", ...) end

-- Windows and chrome.
class("Application", "1.0", "application", "partial", { api = "lib.kit.app.application",
  gaps = { "§5 breakpoints on the window" } })
class("ApplicationWindow", "1.0", "application_window", "partial", { archetype = "Shell",
  gaps = { "§5 breakpoints on the window" } })
class("Window", "1.0", "window", "partial", { api = "lib.kit.app.window", gaps = { "§5 breakpoints on the window" } })
class("HeaderBar", "1.0", "header_bar", "partial", { archetype = "Shell",
  gaps = { "§6 centering policy", "§6 start and end title buttons", "§6 decoration layout",
    "§6 back button tied to can_pop" } })
class("WindowTitle", "1.0", "window_title", "done")
class("ToolbarView", "1.4", "toolbar_view", "partial", { archetype = "Shell",
  gaps = { "ToolbarStyle flat, raised and raised border", "revealing the top and bottom bars",
    "content extending to the edges" } })
class("Bin", "1.0", "bin", "missing", { gaps = { "§2 an alias of ui.Item" } })

-- Adaptive layout.
class("Breakpoint", "1.4", "breakpoint", "partial", { archetype = "Shell",
  gaps = { "§5 setters applied and reverted on any container" } })
class("BreakpointBin", "1.4", "breakpoint_bin", "partial", { archetype = "Shell",
  gaps = { "§5 height and aspect-ratio conditions", "§5 and/or", "§5 px/pt/sp units" } })
row("struct", "BreakpointCondition", "1.4", "breakpoint_condition", "missing",
  { gaps = { "§5 conditions parsed in Adw's syntax" } })
class("Clamp", "1.0", "clamp", "partial", { archetype = "Shell",
  gaps = { "§5 maximum size and tightening threshold as a layout" } })
class("ClampLayout", "1.0", "clamp_layout", "missing", { gaps = { "§5 the clamp as a layout" } })
class("ClampScrollable", "1.0", "clamp_scrollable", "missing", { gaps = { "§5 the scrollable form" } })
class("MultiLayoutView", "1.6", "multi_layout_view", "partial", { archetype = "Shell",
  gaps = { "§5 layouts by name", "§5 slots moved between layouts" } })
class("Layout", "1.6", "layout", "missing", { gaps = { "§5 a named layout" } })
class("LayoutSlot", "1.6", "layout_slot", "missing", { gaps = { "§5 a slot a layout places a child in" } })
class("WrapBox", "1.7", "wrap_box", "partial", { gaps = { "§5 child and line spacing", "§5 JustifyMode",
  "§5 WrapPolicy", "§5 natural line length" } })
class("WrapLayout", "1.7", "wrap_layout", "partial", { gaps = { "§5 the wrap box as a layout" } })
class("NavigationSplitView", "1.4", "navigation_split_view", "partial", { archetype = "Shell",
  gaps = { "§6 sidebar width fraction with min and max", "§6 show_content", "§6 collapsing into navigation pages" } })
class("OverlaySplitView", "1.4", "overlay_split_view", "partial", { archetype = "Shell",
  gaps = { "§6 pin_sidebar", "§6 sidebar position", "§4 show and hide swipes" } })

-- Navigation.
class("NavigationView", "1.4", "navigation_view", "partial", { archetype = "Navigation",
  gaps = { "§6 push and pop by tag", "§6 replace", "§6 pop on Escape", "§4 back swipe", "§6 get_next_page" } })
class("NavigationPage", "1.4", "navigation_page", "missing", { archetype = "Navigation",
  gaps = { "§6 pages with tag, title and can_pop" } })
class("ViewStack", "1.0", "view_stack", "partial", { archetype = "Navigation",
  gaps = { "§6 page title, icon, badge number, needs_attention, visible", "§6 homogeneous sizing" } })
class("ViewStackPage", "1.0", "view_stack_page", "missing", { archetype = "Navigation",
  gaps = { "§6 page metadata" } })
class("ViewStackPages", "1.4", "view_stack_pages", "missing", { archetype = "Navigation",
  gaps = { "§6 the pages as a selection model" } })
class("ViewSwitcher", "1.0", "view_switcher", "partial", { archetype = "Selection",
  gaps = { "§6 ViewSwitcherPolicy narrow and wide" } })
class("InlineViewSwitcher", "1.7", "inline_view_switcher", "partial", { archetype = "Selection",
  gaps = { "§6 InlineViewSwitcherDisplayMode" } })
class("ViewSwitcherBar", "1.0", "view_switcher_bar", "partial", { archetype = "Selection",
  gaps = { "§6 revealing the bar on narrow" } })
class("ViewSwitcherSidebar", "1.9", "view_switcher_sidebar", "missing", { archetype = "Selection",
  gaps = { "§2 the sidebar form" } })
class("Sidebar", "1.9", "sidebar", "partial", { gaps = { "§6 SidebarMode", "§6 items and sections as Rust state" } })
class("SidebarItem", "1.9", "sidebar_item", "missing", { gaps = { "§6 an item of a sidebar" } })
class("SidebarSection", "1.9", "sidebar_section", "missing", { gaps = { "§6 a section of a sidebar" } })
class("Carousel", "1.0", "carousel", "partial", { archetype = "Navigation",
  gaps = { "§8 fractional position", "§8 spacing", "§8 wheel", "§8 long swipes", "§8 reveal duration" } })
class("CarouselIndicatorDots", "1.0", "carousel_indicator_dots", "partial", { archetype = "Selection",
  gaps = { "§8 following the fractional position" } })
class("CarouselIndicatorLines", "1.0", "carousel_indicator_lines", "partial", { archetype = "Selection",
  gaps = { "§8 following the fractional position" } })
class("TabView", "1.0", "tab_view", "partial", { archetype = "Navigation",
  gaps = { "§9 pinned pages", "§9 close confirmation", "§9 indicator, loading and attention",
    "§9 TabViewShortcuts", "§9 transfer between views" } })
class("TabPage", "1.0", "tab_page", "missing", { gaps = { "§9 a page record" } })
class("TabBar", "1.0", "tab_bar", "partial", { gaps = { "§9 autohide, expand tabs, inverted, start and end actions" } })
class("TabButton", "1.3", "tab_button", "partial", { archetype = "Press", gaps = { "§9 page count and attention" } })
class("TabOverview", "1.3", "tab_overview", "partial", { gaps = { "§9 search, a new-tab button" } })

-- Rows and preferences.
class("PreferencesRow", "1.0", "preferences_row", "missing", { gaps = { "§11 the row base by its name" } })
class("ActionRow", "1.0", "action_row", "partial", { archetype = "Press",
  gaps = { "§11 line limits", "§11 selectable subtitle", "§11 activatable widget", "§11 prefix and suffix" } })
class("SwitchRow", "1.4", "switch_row", "partial", { archetype = "Press", gaps = { "§11 property parity" } })
class("ComboRow", "1.0", "combo_row", "partial", { gaps = { "§11 use_subtitle, enable_search, a label function" } })
class("EntryRow", "1.2", "entry_row", "partial", { archetype = "TextField",
  gaps = { "§11 show_apply_button and apply" } })
class("PasswordEntryRow", "1.2", "password_entry_row", "partial", { archetype = "TextField",
  gaps = { "§11 property parity" } })
class("SpinRow", "1.4", "spin_row", "partial", { archetype = "Range",
  gaps = { "§11 climb rate, digits, numeric, snap to ticks, update policy, wrap" } })
class("ExpanderRow", "1.0", "expander_row", "partial", { archetype = "Disclosure",
  gaps = { "§11 enable_expansion and its switch", "§11 prefix and suffix" } })
class("ButtonRow", "1.6", "button_row", "partial", { archetype = "Press", gaps = { "§11 start and end icons" } })
class("PreferencesGroup", "1.0", "preferences_group", "partial",
  { gaps = { "§11 header suffix", "§11 description", "§11 separate rows" } })
class("PreferencesPage", "1.0", "preferences_page", "partial", { gaps = { "§10 page icon and name for a dialog's switcher" } })
class("PreferencesDialog", "1.5", "preferences_dialog", "partial",
  { gaps = { "§10 search over rows", "§10 subpages", "§10 toasts inside it" } })

-- Dialogs and sheets.
class("Dialog", "1.5", "dialog", "partial", { archetype = "Popup",
  gaps = { "§10 DialogPresentationMode", "§10 can_close with close_attempt", "§10 content size", "§10 follows_content_size" } })
class("AlertDialog", "1.5", "alert_dialog", "partial", { archetype = "Popup",
  gaps = { "§10 responses with appearance and enabled", "§10 default and close response", "§10 choose", "§10 extra child" } })
class("AboutDialog", "1.5", "about_dialog", "partial",
  { gaps = { "§10 release notes", "§10 credit and legal sections", "§10 troubleshooting" } })
class("ShortcutsDialog", "1.8", "shortcuts_dialog", "done")
class("ShortcutsSection", "1.8", "shortcuts_section", "missing", { gaps = { "§2 the section by its name" } })
class("ShortcutsItem", "1.8", "shortcuts_item", "missing", { gaps = { "§2 the item by its name" } })
class("ShortcutLabel", "1.8", "shortcut_label", "done")
class("BottomSheet", "1.6", "bottom_sheet", "partial", { archetype = "Popup",
  gaps = { "§10 a non-modal sheet", "§10 bottom bar and drag handle", "§4 opening and closing by swipe" } })

-- Feedback.
class("Toast", "1.0", "toast", "missing", { gaps = { "§7 a toast record with priority, timeout and signals" } })
class("ToastOverlay", "1.0", "toast_overlay", "partial", { gaps = { "§7 the queue in Rust", "§7 one toast at a time" } })
class("Banner", "1.3", "banner", "partial", { gaps = { "§7 BannerButtonStyle" } })
class("StatusPage", "1.0", "status_page", "done")
class("Spinner", "1.6", "spinner", "done")
class("SpinnerPaintable", "1.6", "spinner_paintable", "missing", { gaps = { "§13 a spinner as an image" } })
class("Avatar", "1.0", "avatar", "partial", { gaps = { "§13 colour from the text", "§13 custom image" } })

-- Buttons.
class("ButtonContent", "1.0", "button_content", "partial", { gaps = { "§12 can_shrink", "§12 use_underline" } })
class("SplitButton", "1.0", "split_button", "partial", { gaps = { "§12 its focus and keys in Rust" } })
class("Toggle", "1.7", "toggle", "missing", { gaps = { "§12 a toggle's icon, label and tooltip" } })
class("ToggleGroup", "1.7", "toggle_group", "partial", { archetype = "Selection",
  gaps = { "§12 active by name", "§12 homogeneous", "§12 can_shrink" } })

-- Style and motion.
class("StyleManager", "1.0", "style_manager", "partial", { gaps = { "§3 one owner with an app override of the scheme" } })
class("Animation", "1.0", "animation", "partial", { gaps = { "§4 Adw parameter names on morf.animation" } })
class("TimedAnimation", "1.0", "timed_animation", "partial", { gaps = { "§4 repeat count, reverse, alternate" } })
class("SpringAnimation", "1.0", "spring_animation", "partial", { gaps = { "§4 damping ratio, mass, epsilon, clamp" } })
row("struct", "SpringParams", "1.0", "spring_params", "missing", { gaps = { "§4 spring parameters" } })
class("AnimationTarget", "1.0", "animation_target", "partial", { gaps = { "§4 targets by kind" } })
class("CallbackAnimationTarget", "1.0", "callback_animation_target", "missing", { gaps = { "§4 a callback target" } })
class("PropertyAnimationTarget", "1.2", "property_animation_target", "partial", { gaps = { "§4 by its Adw name" } })
class("NoneAnimationTarget", "1.9", "none_animation_target", "missing", { gaps = { "§4 a target that does nothing" } })
class("SwipeTracker", "1.0", "swipe_tracker", "missing", { gaps = { "§4 snap points, overshoot, long swipes" } })
row("interface", "Swipeable", "1.0", "swipeable", "missing", { gaps = { "§4 what a swipe tracker drives" } })

-- Enumerations and bitfields.
enum("AccentColor", "1.6", "accent_color", "missing", { gaps = { "§3 the nine named accents" } })
enum("AnimationState", "1.0", "animation_state", "missing", { gaps = { "§4 idle, paused, playing, finished" } })
enum("BannerButtonStyle", "1.7", "banner_button_style", "missing", { gaps = { "§7 default and suggested" } })
enum("BreakpointConditionLengthType", "1.4", "breakpoint_condition_length_type", "partial",
  { gaps = { "§5 min and max height" } })
enum("BreakpointConditionRatioType", "1.4", "breakpoint_condition_ratio_type", "missing",
  { gaps = { "§5 min and max aspect ratio" } })
enum("CenteringPolicy", "1.0", "centering_policy", "missing", { gaps = { "§6 loose and strict" } })
enum("ColorScheme", "1.0", "color_scheme", "partial", { gaps = { "§3 the five schemes with an app override" } })
enum("DialogPresentationMode", "1.5", "dialog_presentation_mode", "missing",
  { gaps = { "§10 auto, floating and bottom sheet" } })
enum("Easing", "1.0", "easing", "partial", { gaps = { "§4 every easing by its Adw name" } })
enum("InlineViewSwitcherDisplayMode", "1.7", "inline_view_switcher_display_mode", "missing",
  { gaps = { "§6 labels, icons, both" } })
enum("JustifyMode", "1.7", "justify_mode", "missing", { gaps = { "§5 none, fill, spread" } })
enum("LengthUnit", "1.4", "length_unit", "partial", { gaps = { "§5 px, pt and sp in breakpoints" } })
enum("NavigationDirection", "1.0", "navigation_direction", "partial", { gaps = { "§8 back and forward by name" } })
enum("PackDirection", "1.7", "pack_direction", "missing", { gaps = { "§5 start to end and end to start" } })
enum("ResponseAppearance", "1.2", "response_appearance", "missing", { gaps = { "§10 default, suggested, destructive" } })
enum("SidebarMode", "1.9", "sidebar_mode", "missing", { gaps = { "§6 sidebar and page" } })
row("bitfield", "TabViewShortcuts", "1.2", "tab_view_shortcuts", "missing", { gaps = { "§9 the shortcut set" } })
enum("ToastPriority", "1.0", "toast_priority", "missing", { gaps = { "§7 normal and high" } })
enum("ToolbarStyle", "1.4", "toolbar_style", "partial", { gaps = { "flat, raised and raised border" } })
enum("ViewSwitcherPolicy", "1.0", "view_switcher_policy", "missing", { gaps = { "§6 narrow and wide" } })
enum("WrapPolicy", "1.7", "wrap_policy", "missing", { gaps = { "§5 minimum and natural" } })

-- Functions.
row("function", "_lerp", "1.0", "lerp", "missing", { gaps = { "§4 lerp" } })
row("function", "_rgba_to_standalone", "1.6", "rgba_to_standalone", "missing", { gaps = { "§3 the standalone colour" } })
row("function", "_get_enable_animations", "1.0", "get_enable_animations", "partial",
  { gaps = { "§4 by its Adw name over morf.prefers.reduced_motion" } })
row("function", "_show_about_dialog", "1.5", "show_about_dialog", "missing", { gaps = { "§10 show_about_dialog" } })
row("function", "_show_about_dialog_from_appdata", "1.5", "show_about_dialog_from_appdata", "missing",
  { gaps = { "§10 AppStream input, an open question" } })

--- What the plan leaves out (§0 rule 6), with why.
M.excluded = {
  { class = "AdwAboutWindow", why = "deprecated 1.6" },
  { class = "AdwFlap", why = "deprecated 1.4" },
  { class = "AdwLeaflet", why = "deprecated 1.4" },
  { class = "AdwLeafletPage", why = "deprecated 1.4" },
  { class = "AdwMessageDialog", why = "deprecated 1.6" },
  { class = "AdwPreferencesWindow", why = "deprecated 1.6" },
  { class = "AdwSqueezer", why = "deprecated 1.4" },
  { class = "AdwSqueezerPage", why = "deprecated 1.4" },
  { class = "AdwViewSwitcherTitle", why = "deprecated 1.4" },
  { class = "AdwEnumListModel", why = "deprecated 1.10" },
  { class = "AdwEnumListItem", why = "deprecated 1.10" },
  { class = "AdwFlapFoldPolicy", why = "deprecated 1.4" },
  { class = "AdwFlapTransitionType", why = "deprecated 1.4" },
  { class = "AdwFoldThresholdPolicy", why = "deprecated 1.4" },
  { class = "AdwLeafletTransitionType", why = "deprecated 1.4" },
  { class = "AdwSqueezerTransitionType", why = "deprecated 1.4" },
  { class = "adw_show_about_window", why = "deprecated 1.6" },
  { class = "adw_show_about_window_from_appdata", why = "deprecated 1.6" },
  { class = "AdwCssClassBinding", why = "a reactive binding on a variant does this" },
  { class = "adw_bind_property_to_css_class", why = "a reactive binding on a variant does this" },
  { class = "adw_bind_property_to_css_class_full", why = "a reactive binding on a variant does this" },
  { class = "adw_bind_property_to_css_class_with_closures", why = "a reactive binding on a variant does this" },
  { class = "adw_init", why = "GTK and GObject set-up" },
  { class = "adw_is_initialized", why = "GTK and GObject set-up" },
  { class = "adw_get_major_version", why = "the library's own version" },
  { class = "adw_get_minor_version", why = "the library's own version" },
  { class = "adw_get_micro_version", why = "the library's own version" },
}

for _, r in ipairs(rows) do
  if r.kind == "function" then r.class = "adw" .. r.class:sub(4) end
end

--- The row of an Adw class (`AdwNavigationView`) or of a morf name.
function M.find(key)
  for _, r in ipairs(rows) do
    if r.class == key or r.name == key then return r end
  end
end

return M
