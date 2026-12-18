-- Every non-deprecated method of libadwaita 1.10 and 1.11, looked for on
-- what the kit's constructor for its class returns: a handle's function,
-- or the plain name a getter goes by. Prints what is missing.
--
--     morf test --no-dbus library/tests/kit_adwaita_methods_spec.lua

local test = morf.test
local LIMIT = 253

local HOST = [==[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local adaptive = require("lib.kit.archetypes.adaptive")
  local navigation = require("lib.kit.archetypes.navigation")
  local animation = require("lib.kit.animation")
  local METHODS = {
  AboutDialog = { "add_acknowledgement_section", "add_credit_section", "add_legal_section", "add_link", "add_other_app", "get_appdata_resource_path", "get_application_icon", "get_application_name", "get_artists", "get_comments", "get_copyright", "get_debug_info", "get_debug_info_filename", "get_designers", "get_developer_name", "get_developers", "get_documenters", "get_issue_url", "get_license", "get_license_type", "get_other_apps_title", "get_release_notes", "get_release_notes_version", "get_support_url", "get_translator_credits", "get_version", "get_website", "set_application_icon", "set_application_name", "set_artists", "set_comments", "set_copyright", "set_debug_info", "set_debug_info_filename", "set_designers", "set_developer_name", "set_developers", "set_documenters", "set_issue_url", "set_license", "set_license_type", "set_other_apps_title", "set_release_notes", "set_release_notes_version", "set_support_url", "set_translator_credits", "set_version", "set_website" },
  ActionRow = { "activate", "add_prefix", "add_suffix", "get_activatable_widget", "get_body", "get_subtitle", "get_subtitle_lines", "get_subtitle_selectable", "get_title_lines", "remove", "set_activatable_widget", "set_body", "set_subtitle", "set_subtitle_lines", "set_subtitle_selectable", "set_title_lines" },
  AlertDialog = { "add_response", "add_responses", "choose", "choose_finish", "format_body", "format_body_markup", "format_heading", "format_heading_markup", "get_body", "get_body_use_markup", "get_close_response", "get_default_response", "get_extra_child", "get_heading", "get_heading_use_markup", "get_prefer_wide_layout", "get_response_appearance", "get_response_enabled", "get_response_label", "has_response", "remove_response", "set_body", "set_body_use_markup", "set_close_response", "set_default_response", "set_extra_child", "set_heading", "set_heading_use_markup", "set_prefer_wide_layout", "set_response_appearance", "set_response_enabled", "set_response_label" },
  Animation = { "get_follow_enable_animations_setting", "get_state", "get_target", "get_value", "get_widget", "pause", "play", "reset", "resume", "set_follow_enable_animations_setting", "set_target", "skip" },
  Application = { "get_style_manager" },
  ApplicationWindow = { "add_breakpoint", "get_adaptive_preview", "get_content", "get_current_breakpoint", "get_dialogs", "get_visible_dialog", "set_adaptive_preview", "set_content" },
  Avatar = { "draw_to_texture", "get_custom_image", "get_icon_name", "get_show_initials", "get_size", "get_text", "set_custom_image", "set_icon_name", "set_show_initials", "set_size", "set_text" },
  Banner = { "get_button_label", "get_button_style", "get_revealed", "get_title", "get_use_markup", "set_button_label", "set_button_style", "set_revealed", "set_title", "set_use_markup" },
  Bin = { "get_child", "set_child" },
  BottomSheet = { "get_align", "get_bottom_bar", "get_bottom_bar_height", "get_can_close", "get_can_open", "get_content", "get_full_width", "get_modal", "get_open", "get_reveal_bottom_bar", "get_sheet", "get_sheet_height", "get_show_drag_handle", "set_align", "set_bottom_bar", "set_can_close", "set_can_open", "set_content", "set_full_width", "set_modal", "set_open", "set_reveal_bottom_bar", "set_sheet", "set_show_drag_handle" },
  Breakpoint = { "add_setter", "add_setters", "add_setters_valist", "add_settersv", "get_condition", "set_condition" },
  BreakpointBin = { "add_breakpoint", "get_child", "get_current_breakpoint", "remove_breakpoint", "set_child" },
  BreakpointCondition = { "copy", "free", "to_string" },
  ButtonContent = { "get_can_shrink", "get_icon_name", "get_label", "get_use_underline", "set_can_shrink", "set_icon_name", "set_label", "set_use_underline" },
  ButtonRow = { "get_end_icon_name", "get_start_icon_name", "set_end_icon_name", "set_start_icon_name" },
  Carousel = { "append", "get_allow_long_swipes", "get_allow_mouse_drag", "get_allow_scroll_wheel", "get_interactive", "get_n_pages", "get_nth_page", "get_position", "get_reveal_duration", "get_scroll_params", "get_spacing", "insert", "prepend", "remove", "reorder", "scroll_to", "set_allow_long_swipes", "set_allow_mouse_drag", "set_allow_scroll_wheel", "set_interactive", "set_reveal_duration", "set_scroll_params", "set_spacing" },
  CarouselIndicatorDots = { "get_carousel", "set_carousel" },
  CarouselIndicatorLines = { "get_carousel", "set_carousel" },
  Clamp = { "get_child", "get_maximum_size", "get_tightening_threshold", "get_unit", "set_child", "set_maximum_size", "set_tightening_threshold", "set_unit" },
  ClampLayout = { "get_maximum_size", "get_tightening_threshold", "get_unit", "set_maximum_size", "set_tightening_threshold", "set_unit" },
  ClampScrollable = { "get_child", "get_maximum_size", "get_tightening_threshold", "get_unit", "set_child", "set_maximum_size", "set_tightening_threshold", "set_unit" },
  ComboRow = { "get_enable_search", "get_expression", "get_factory", "get_header_factory", "get_list_factory", "get_model", "get_search_match_mode", "get_selected", "get_selected_item", "get_use_subtitle", "set_enable_search", "set_expression", "set_factory", "set_header_factory", "set_list_factory", "set_model", "set_search_match_mode", "set_selected", "set_use_subtitle" },
  CssClassBinding = { "get_flags", "get_source", "get_source_property", "get_target", "get_target_css_class", "unbind" },
  Dialog = { "add_breakpoint", "close", "force_close", "get_can_close", "get_child", "get_content_height", "get_content_width", "get_current_breakpoint", "get_default_widget", "get_focus", "get_follows_content_size", "get_presentation_mode", "get_title", "present", "set_can_close", "set_child", "set_content_height", "set_content_width", "set_default_widget", "set_focus", "set_follows_content_size", "set_presentation_mode", "set_title" },
  EntryRow = { "add_prefix", "add_suffix", "get_activates_default", "get_attributes", "get_enable_emoji_completion", "get_input_hints", "get_input_purpose", "get_max_length", "get_show_apply_button", "get_text_length", "grab_focus_without_selecting", "remove", "set_activates_default", "set_attributes", "set_enable_emoji_completion", "set_input_hints", "set_input_purpose", "set_max_length", "set_show_apply_button" },
  ExpanderRow = { "add_prefix", "add_row", "add_suffix", "get_enable_expansion", "get_expanded", "get_show_enable_switch", "get_subtitle", "get_subtitle_lines", "get_title_lines", "remove", "set_enable_expansion", "set_expanded", "set_show_enable_switch", "set_subtitle", "set_subtitle_lines", "set_title_lines" },
  HeaderBar = { "get_centering_policy", "get_decoration_layout", "get_show_back_button", "get_show_end_title_buttons", "get_show_start_title_buttons", "get_show_title", "get_title_widget", "pack_end", "pack_start", "remove", "set_centering_policy", "set_decoration_layout", "set_show_back_button", "set_show_end_title_buttons", "set_show_start_title_buttons", "set_show_title", "set_title_widget" },
  InlineViewSwitcher = { "get_can_shrink", "get_display_mode", "get_homogeneous", "get_stack", "set_can_shrink", "set_display_mode", "set_homogeneous", "set_stack" },
  Layout = { "get_content", "get_name", "set_name" },
  LayoutSlot = { "get_slot_id" },
  MultiLayoutView = { "add_layout", "get_child", "get_layout", "get_layout_by_name", "get_layout_name", "remove_layout", "set_child", "set_layout", "set_layout_name" },
  NavigationPage = { "get_can_pop", "get_child", "get_tag", "get_title", "set_can_pop", "set_child", "set_tag", "set_title" },
  NavigationSplitView = { "get_collapsed", "get_content", "get_max_sidebar_width", "get_min_sidebar_width", "get_show_content", "get_sidebar", "get_sidebar_position", "get_sidebar_width_fraction", "get_sidebar_width_unit", "set_collapsed", "set_content", "set_max_sidebar_width", "set_min_sidebar_width", "set_show_content", "set_sidebar", "set_sidebar_position", "set_sidebar_width_fraction", "set_sidebar_width_unit" },
  NavigationView = { "add", "find_page", "get_animate_transitions", "get_hhomogeneous", "get_navigation_stack", "get_pop_on_escape", "get_previous_page", "get_vhomogeneous", "get_visible_page", "get_visible_page_tag", "pop", "pop_to_page", "pop_to_tag", "push", "push_by_tag", "remove", "replace", "replace_with_tags", "set_animate_transitions", "set_hhomogeneous", "set_pop_on_escape", "set_vhomogeneous" },
  OverlaySplitView = { "get_collapsed", "get_content", "get_enable_hide_gesture", "get_enable_show_gesture", "get_max_sidebar_width", "get_min_sidebar_width", "get_pin_sidebar", "get_show_sidebar", "get_sidebar", "get_sidebar_position", "get_sidebar_width_fraction", "get_sidebar_width_unit", "set_collapsed", "set_content", "set_enable_hide_gesture", "set_enable_show_gesture", "set_max_sidebar_width", "set_min_sidebar_width", "set_pin_sidebar", "set_show_sidebar", "set_sidebar", "set_sidebar_position", "set_sidebar_width_fraction", "set_sidebar_width_unit" },
  PreferencesDialog = { "add", "add_toast", "get_search_enabled", "get_visible_page", "get_visible_page_name", "pop_subpage", "push_subpage", "remove", "set_search_enabled", "set_visible_page", "set_visible_page_name" },
  PreferencesGroup = { "add", "bind_model", "get_description", "get_header_suffix", "get_row", "get_separate_rows", "get_title", "remove", "set_description", "set_header_suffix", "set_separate_rows", "set_title" },
  PreferencesPage = { "add", "get_banner", "get_description", "get_description_centered", "get_group", "get_icon_name", "get_name", "get_title", "get_use_underline", "insert", "remove", "scroll_to_top", "set_banner", "set_description", "set_description_centered", "set_icon_name", "set_name", "set_title", "set_use_underline" },
  PreferencesRow = { "get_title", "get_title_selectable", "get_use_markup", "get_use_underline", "set_title", "set_title_selectable", "set_use_markup", "set_use_underline" },
  PropertyAnimationTarget = { "get_object", "get_pspec" },
  ShortcutLabel = { "get_accelerator", "get_disabled_text", "set_accelerator", "set_disabled_text" },
  ShortcutsDialog = { "add" },
  ShortcutsItem = { "get_accelerator", "get_action_name", "get_direction", "get_subtitle", "get_title", "set_accelerator", "set_action_name", "set_direction", "set_subtitle", "set_title" },
  ShortcutsSection = { "add", "get_title", "set_title" },
  Sidebar = { "append", "get_drop_preload", "get_filter", "get_item", "get_items", "get_menu_model", "get_mode", "get_placeholder", "get_prefix", "get_section", "get_sections", "get_selected", "get_selected_item", "get_suffix", "insert", "prepend", "remove", "remove_all", "set_drop_preload", "set_filter", "set_menu_model", "set_mode", "set_placeholder", "set_prefix", "set_selected", "set_suffix", "setup_drop_target" },
  SidebarItem = { "get_drag_motion_activate", "get_enabled", "get_icon_name", "get_icon_paintable", "get_index", "get_prefix", "get_section", "get_section_index", "get_subtitle", "get_subtitle_lines", "get_suffix", "get_title", "get_title_lines", "get_tooltip", "get_use_underline", "get_visible", "set_drag_motion_activate", "set_enabled", "set_icon_name", "set_icon_paintable", "set_prefix", "set_subtitle", "set_subtitle_lines", "set_suffix", "set_title", "set_title_lines", "set_tooltip", "set_use_underline", "set_visible" },
  SidebarSection = { "append", "bind_model", "get_item", "get_items", "get_menu_model", "get_sidebar", "get_suffix", "get_title", "insert", "prepend", "remove", "remove_all", "set_menu_model", "set_suffix", "set_title" },
  SpinRow = { "configure", "get_adjustment", "get_climb_rate", "get_digits", "get_numeric", "get_snap_to_ticks", "get_update_policy", "get_value", "get_wrap", "set_adjustment", "set_climb_rate", "set_digits", "set_numeric", "set_range", "set_snap_to_ticks", "set_update_policy", "set_value", "set_wrap", "update" },
  SpinnerPaintable = { "get_widget", "set_widget" },
  SplitButton = { "get_can_shrink", "get_child", "get_direction", "get_dropdown_tooltip", "get_icon_name", "get_label", "get_menu_model", "get_popover", "get_use_underline", "popdown", "popup", "set_can_shrink", "set_child", "set_direction", "set_dropdown_tooltip", "set_icon_name", "set_label", "set_menu_model", "set_popover", "set_use_underline" },
  SpringAnimation = { "calculate_value", "calculate_velocity", "get_clamp", "get_epsilon", "get_estimated_duration", "get_initial_velocity", "get_spring_params", "get_value_from", "get_value_to", "get_velocity", "set_clamp", "set_epsilon", "set_initial_velocity", "set_spring_params", "set_value_from", "set_value_to" },
  SpringParams = { "get_damping", "get_damping_ratio", "get_mass", "get_stiffness", "ref", "unref" },
  StatusPage = { "get_child", "get_description", "get_icon_name", "get_paintable", "get_title", "set_child", "set_description", "set_icon_name", "set_paintable", "set_title" },
  StyleManager = { "get_accent_color", "get_accent_color_rgba", "get_color_scheme", "get_dark", "get_display", "get_document_font_name", "get_high_contrast", "get_monospace_font_name", "get_system_supports_accent_colors", "get_system_supports_color_schemes", "set_color_scheme" },
  SwipeTracker = { "get_allow_long_swipes", "get_allow_mouse_drag", "get_allow_window_handle", "get_enabled", "get_lower_overshoot", "get_reversed", "get_swipeable", "get_upper_overshoot", "set_allow_long_swipes", "set_allow_mouse_drag", "set_allow_window_handle", "set_enabled", "set_lower_overshoot", "set_reversed", "set_upper_overshoot", "shift_position" },
  Swipeable = { "get_cancel_progress", "get_distance", "get_progress", "get_snap_points", "get_swipe_area" },
  SwitchRow = { "get_active", "set_active" },
  TabBar = { "get_autohide", "get_end_action_widget", "get_expand_tabs", "get_extra_drag_preferred_action", "get_extra_drag_preload", "get_inverted", "get_is_overflowing", "get_start_action_widget", "get_tabs_revealed", "get_view", "set_autohide", "set_end_action_widget", "set_expand_tabs", "set_extra_drag_preload", "set_inverted", "set_start_action_widget", "set_view", "setup_extra_drop_target" },
  TabButton = { "get_view", "set_view" },
  TabOverview = { "get_child", "get_enable_new_tab", "get_enable_search", "get_extra_drag_preferred_action", "get_extra_drag_preload", "get_inverted", "get_open", "get_search_active", "get_secondary_menu", "get_show_end_title_buttons", "get_show_start_title_buttons", "get_view", "set_child", "set_enable_new_tab", "set_enable_search", "set_extra_drag_preload", "set_inverted", "set_open", "set_secondary_menu", "set_show_end_title_buttons", "set_show_start_title_buttons", "set_view", "setup_extra_drop_target" },
  TabPage = { "get_child", "get_icon", "get_indicator_activatable", "get_indicator_icon", "get_indicator_tooltip", "get_keyword", "get_live_thumbnail", "get_loading", "get_needs_attention", "get_parent", "get_pinned", "get_selected", "get_thumbnail_xalign", "get_thumbnail_yalign", "get_title", "get_tooltip", "invalidate_thumbnail", "set_icon", "set_indicator_activatable", "set_indicator_icon", "set_indicator_tooltip", "set_keyword", "set_live_thumbnail", "set_loading", "set_needs_attention", "set_thumbnail_xalign", "set_thumbnail_yalign", "set_title", "set_tooltip" },
  TabView = { "add_page", "add_shortcuts", "append", "append_pinned", "close_other_pages", "close_page", "close_page_finish", "close_pages_after", "close_pages_before", "get_default_icon", "get_is_transferring_page", "get_menu_model", "get_n_pages", "get_n_pinned_pages", "get_nth_page", "get_page", "get_page_position", "get_pages", "get_selected_page", "get_shortcuts", "insert", "insert_pinned", "invalidate_thumbnails", "prepend", "prepend_pinned", "remove_shortcuts", "reorder_backward", "reorder_first", "reorder_forward", "reorder_last", "reorder_page", "select_next_page", "select_previous_page", "set_default_icon", "set_menu_model", "set_page_pinned", "set_selected_page", "set_shortcuts", "transfer_page" },
  TimedAnimation = { "get_alternate", "get_duration", "get_easing", "get_repeat_count", "get_reverse", "get_value_from", "get_value_to", "set_alternate", "set_duration", "set_easing", "set_repeat_count", "set_reverse", "set_value_from", "set_value_to" },
  Toast = { "dismiss", "get_action_name", "get_action_target_value", "get_button_label", "get_custom_title", "get_priority", "get_timeout", "get_title", "get_use_markup", "set_action_name", "set_action_target", "set_action_target_value", "set_button_label", "set_custom_title", "set_detailed_action_name", "set_priority", "set_timeout", "set_title", "set_use_markup" },
  ToastOverlay = { "add_toast", "dismiss_all", "get_child", "set_child" },
  Toggle = { "get_child", "get_description", "get_enabled", "get_icon_name", "get_index", "get_label", "get_name", "get_tooltip", "get_use_underline", "set_child", "set_description", "set_enabled", "set_icon_name", "set_label", "set_name", "set_tooltip", "set_use_underline" },
  ToggleGroup = { "add", "get_active", "get_active_name", "get_can_shrink", "get_homogeneous", "get_n_toggles", "get_toggle", "get_toggle_by_name", "get_toggles", "remove", "remove_all", "set_active", "set_active_name", "set_can_shrink", "set_homogeneous" },
  ToolbarView = { "add_bottom_bar", "add_top_bar", "get_bottom_bar_height", "get_bottom_bar_style", "get_content", "get_extend_content_to_bottom_edge", "get_extend_content_to_top_edge", "get_reveal_bottom_bars", "get_reveal_top_bars", "get_top_bar_height", "get_top_bar_style", "remove", "set_bottom_bar_style", "set_content", "set_extend_content_to_bottom_edge", "set_extend_content_to_top_edge", "set_reveal_bottom_bars", "set_reveal_top_bars", "set_top_bar_style" },
  ViewStack = { "add", "add_named", "add_titled", "add_titled_with_icon", "get_child_by_name", "get_enable_transitions", "get_hhomogeneous", "get_page", "get_pages", "get_transition_duration", "get_transition_running", "get_vhomogeneous", "get_visible_child", "get_visible_child_name", "remove", "set_enable_transitions", "set_hhomogeneous", "set_transition_duration", "set_vhomogeneous", "set_visible_child", "set_visible_child_name" },
  ViewStackPage = { "get_badge_number", "get_child", "get_icon_name", "get_name", "get_needs_attention", "get_section_title", "get_starts_section", "get_title", "get_use_underline", "get_visible", "set_badge_number", "set_icon_name", "set_name", "set_needs_attention", "set_section_title", "set_starts_section", "set_title", "set_use_underline", "set_visible" },
  ViewStackPages = { "get_selected_page", "set_selected_page" },
  ViewSwitcher = { "get_policy", "get_stack", "set_policy", "set_stack" },
  ViewSwitcherBar = { "get_reveal", "get_stack", "set_reveal", "set_stack" },
  ViewSwitcherSidebar = { "get_filter", "get_mode", "get_placeholder", "get_prefix", "get_stack", "get_suffix", "set_filter", "set_mode", "set_placeholder", "set_prefix", "set_stack", "set_suffix" },
  Window = { "add_breakpoint", "get_adaptive_preview", "get_content", "get_current_breakpoint", "get_dialogs", "get_visible_dialog", "set_adaptive_preview", "set_content" },
  WindowTitle = { "get_subtitle", "get_title", "set_subtitle", "set_title" },
  WrapBox = { "append", "get_align", "get_child_spacing", "get_child_spacing_unit", "get_justify", "get_justify_last_line", "get_line_homogeneous", "get_line_spacing", "get_line_spacing_unit", "get_natural_line_length", "get_natural_line_length_unit", "get_pack_direction", "get_wrap_policy", "get_wrap_reverse", "insert_child_after", "prepend", "remove", "remove_all", "reorder_child_after", "set_align", "set_child_spacing", "set_child_spacing_unit", "set_justify", "set_justify_last_line", "set_line_homogeneous", "set_line_spacing", "set_line_spacing_unit", "set_natural_line_length", "set_natural_line_length_unit", "set_pack_direction", "set_wrap_policy", "set_wrap_reverse" },
  WrapLayout = { "get_align", "get_child_spacing", "get_child_spacing_unit", "get_justify", "get_justify_last_line", "get_line_homogeneous", "get_line_spacing", "get_line_spacing_unit", "get_natural_line_length", "get_natural_line_length_unit", "get_pack_direction", "get_wrap_policy", "get_wrap_reverse", "set_align", "set_child_spacing", "set_child_spacing_unit", "set_justify", "set_justify_last_line", "set_line_homogeneous", "set_line_spacing", "set_line_spacing_unit", "set_natural_line_length", "set_natural_line_length_unit", "set_pack_direction", "set_wrap_policy", "set_wrap_reverse" },
}

  local root = ui.Item { width = 900, height = 700 }
  local function place(...)
    for i = 1, select("#", ...) do
      local v = select(i, ...)
      if type(v) == "userdata" then pcall(ui.reparent, v, root) end
    end
    return ...
  end
  local _, stack = w.view_stack { width = 200, height = 100, current = "a",
    pages = { a = navigation.page { title = "A", child = ui.Item {} } }, order = { "a" } }
  local _, car = w.carousel { width = 200, height = 100, pages = { ui.Item {}, ui.Item {} } }
  local view_node, view = w.tab_view { width = 300, height = 100, tabs = { { title = "A" } } }
  place(view_node)
  local RECIPES = {
    Application = function() return require("lib.kit.app") end,
    Window = function() return require("lib.kit.app") end,
    ApplicationWindow = function() return require("lib.kit.app") end,
    Breakpoint = function() return adaptive.breakpoint("max-width: 400px") end,
    BreakpointCondition = function()
      return { copy = adaptive.condition_copy, free = adaptive.condition_free, to_string = adaptive.condition_to_string }
    end,
    Layout = function() return adaptive.layout("wide", function() end) end,
    LayoutSlot = function() return adaptive.layout_slot("main", {}) end,
    WrapLayout = function() return adaptive.wrap_layout {} end,
    ClampLayout = function() return adaptive.clamp_layout {} end,
    NavigationPage = function() return navigation.page { title = "P", child = ui.Item {} } end,
    ViewStackPage = function() return stack.pages()[1], stack end,
    ViewStackPages = function() return navigation.stack_pages(stack) end,
    ViewSwitcherSidebar = function() return w.view_switcher_sidebar { stack = stack, width = 200, height = 200 } end,
    CarouselIndicatorDots = function() return w.carousel_indicator_dots { carousel = car } end,
    CarouselIndicatorLines = function() return w.carousel_indicator_lines { carousel = car } end,
    TabPage = function() return view.get_nth_page(1) end,
    TabBar = function() return c.tab_bar { view = view, width = 300 } end,
    TabButton = function() return w.tab_button { view = view } end,
    TabOverview = function() return c.tab_overview { view = view, width = 300, height = 200 } end,
    AlertDialog = function() return w.alert_dialog { heading = "H", responses = { { id = "ok", label = "OK" } } } end,
    BottomSheet = function() return w.bottom_sheet { sheet = ui.Item { width = 10, height = 10 }, content = ui.Item {} } end,
    Toast = function() return w.toast { title = "T" } end,
    SpinnerPaintable = function() return w.spinner_paintable {} end,
    Toggle = function() return w.toggle { name = "a", label = "A" } end,
    StyleManager = function() return require("lib.kit.style") end,
    Animation = function() return animation.timed { value_from = 0, value_to = 1, duration = 10 } end,
    TimedAnimation = function() return animation.timed { value_from = 0, value_to = 1, duration = 10 } end,
    SpringAnimation = function() return animation.spring { value_from = 0, value_to = 1,
      spring_params = animation.spring_params(1, 1, 100) } end,
    SpringParams = function() return animation.spring_params(1, 1, 100) end,
    AnimationTarget = function() return animation.property_target(ui.Item {}, "opacity") end,
    PropertyAnimationTarget = function() return animation.property_target(ui.Item {}, "opacity") end,
    CallbackAnimationTarget = function() return animation.callback_target(function() end) end,
    NoneAnimationTarget = function() return animation.none_target() end,
    SwipeTracker = function() return require("lib.kit.swipe").track(ui.Item { width = 10, height = 10 },
      { snap_points = { 0, 1 }, progress = function() return 0 end, distance = 10 }) end,
    Swipeable = function() return car end,
    Carousel = function() return w.carousel { width = 200, height = 100, pages = { ui.Item {}, ui.Item {} } } end,
    Bin = function() return w.bin { child = ui.Item {} } end,
    CssClassBinding = function() return w.bind_property_to_css_class(morf.state { on = true }, "on", "x") end,
  }
  local function make(name, row)
    if RECIPES[name] then return RECIPES[name]() end
    local spec = { width = 300, height = 200, title = "T" }
    local f = rawget(w, row.name) or w[row.name]
    if not f then pcall(function() f = c[row.name] end) end
    if not f then error("no constructor " .. row.name) end
    return f(spec)
  end
  local has
  has = function(obj, m)
    if type(obj) == "table" then
      if type(obj[m]) == "function" then return true end
      local bare = m:match("^get_(.+)$") or m:match("^is_(.+)$")
      if bare and type(obj[bare]) == "function" then return true end
      return false
    end
    if type(obj) == "userdata" then
      local kept = w.handle(obj)
      if kept and has(kept, m) then return true end
      local ok, v = pcall(function() return obj[m] end)
      return ok and type(v) == "function"
    end
    return false
  end
  local report, failed, count = {}, {}, 0
  local names = {}
  for _, row in ipairs(require("lib.kit.adwaita").rows) do
    if row.kind == "class" or row.kind == "struct" or row.kind == "interface" then
      names[#names + 1] = { row.class:sub(4), row }
    end
  end
  names[#names + 1] = { "SpringParams", { name = "spring_params" } }
  names[#names + 1] = { "Swipeable", { name = "swipeable" } }
  for _, entry in ipairs(names) do
    local name, row = entry[1], entry[2]
    local want = METHODS[name]
    if want then
      local out = table.pack(pcall(function() return place(make(name, row)) end))
      if not out[1] then
        failed[#failed + 1] = name .. ": " .. tostring(out[2])
      else
        local missing = {}
        for _, m in ipairs(want) do
          local found = false
          for i = 2, out.n do if has(out[i], m) then found = true break end end
          if not found then missing[#missing + 1] = m end
        end
        count = count + #missing
        if #missing > 0 then report[#report + 1] = name .. " (" .. #missing .. "/" .. #want .. "): " .. table.concat(missing, " ") end
      end
    end
  end
  morf.ipc.report = function() return table.concat(report, "\n"), table.concat(failed, "\n"), count end
]==]

test.it("every method is on its class's handle", function()
  test.load { source = HOST, size = { 900, 700 } }
  test.settle(30)
  local report, failed, count = test.ipc("report")
  test.note("MISSING " .. count .. "\n" .. report)
  test.note("FAILED\n" .. failed)
  test.eq(failed, "")
  for _, line in ipairs(test.logs()) do
    local s = type(line) == "table" and (line.message or line.text) or line
    if tostring(s):match("error") then test.note("LOG " .. tostring(s)) end
  end
  -- Lowered as methods come; never raised.
  test.truthy(count <= LIMIT, count .. " methods missing, more than " .. LIMIT)
end)
