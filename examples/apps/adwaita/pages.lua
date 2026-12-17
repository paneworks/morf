-- The gallery's pages, in the order of libadwaita's demo (adwaita-1-demo):
-- each a builder `function(width, height)` giving a scrolled, clamped page
-- that opens with the widget's name and what it is for, then shows it the
-- way the demo does. `M.PAGES` lists them; `M.overlay(root)` gives the
-- toasts and dialogs the window they cover.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local composites = require("lib.kit.composites")
local popup = require("lib.kit.archetypes.popup")
local tokens = require("lib.kit.tokens")

local M = {}

local window_root
--- Hands the pages the node their dialogs and toasts cover.
function M.overlay(root) window_root = root end

-- A row of nodes that wraps, centred lines apart.
local function flow(width, list, gap)
  local f = ui.Flex { direction = "row", wrap = true, gap = gap or 12, width = width, justify = "center" }
  for _, node in ipairs(list) do ui.reparent(node, f) end
  return f
end

-- A caption over what it names.
local function captioned(text, node, width)
  return ui.Column { gap = 8, align = "center", width = width,
    widgets.label { text = text, variant = "heading", width = width, horizontal_alignment = "center" }, node }
end

-- A page as the demo has it: a status page with the widget's icon, name
-- and purpose over `groups` (nodes, or group specs), 24 px apart.
local function page(key, icon, title, description, groups)
  return function(width, height)
    local col = math.max(1, math.min(400, width - 24))
    local list = { gap = 24, width = col }
    for _, g in ipairs(groups(col)) do
      if type(g) == "table" and g.kind == nil and (g.rows or g.title) then
        local s = { width = col }
        for k, v in pairs(g) do s[k] = v end
        g = composites.preferences_group(s)
      end
      list[#list + 1] = g
    end
    return ui.Item { id = "gallery-" .. key, width = width, height = height,
      widgets.status_page { width = width, height = height, icon_name = icon, title = title,
        description = description, ui.Column(list) } }
  end
end

local function card(width, height, text, x, y)
  local node = widgets.box { variant = "card", width = width, height = height,
    widgets.label { text = text, variant = "title_2", anchors = { center_in = true } } }
  node.x, node.y = x or 0, y or 0
  return node
end

-- ---------------------------------------------------------------- pages --

local welcome = function(width, height)
  return ui.Item { id = "gallery-welcome", width = width, height = height,
    widgets.status_page { width = width, height = height,
      icon_name = "waving_hand", title = "Welcome to Adwaita Gallery",
      description = "This is a tour of the features the widget kit has to offer" } }
end

local navigation_view = page("navigation_view", "arrow_forward", "Navigation View",
  "A page-based navigation container.", function(w)
  local nav
  local function step(name, next_name)
    return function()
      return ui.Item { width = w, height = 260,
        widgets.button { id = next_name and ("gallery-nav-" .. next_name) or nil, anchors = { center_in = true },
          label = next_name and ("Open " .. next_name) or "Back to the start", variant = "pill",
          width = 200, height = 44, on_clicked = function()
            if next_name then nav.push(next_name) else nav.pop_to("first") end
          end } }
    end
  end
  local node
  node, nav = widgets.navigation_view { id = "gallery-navigation", width = w, height = 320, chrome = true,
    current = "first", titles = { first = "Page 1", second = "Page 2", third = "Page 3" },
    pages = { first = step("first", "second"), second = step("second", "third"), third = step("third") } }
  return { widgets.box { variant = "card", width = w, height = 320, node } }
end)

local split_views = page("split_views", "view_sidebar", "Split Views",
  "Widgets for creating adaptive split layouts.", function(w)
  local overlay_node, overlay
  local function side(items)
    return ui.Item { width = 180, height = 260,
      (require("lib.kit.archetypes.selection").make("sidebar_list", { items = items, current = 1, width = 168,
        x = 6, y = 6, item_width = 168, item_height = 34 })) }
  end
  local toggle = widgets.button { id = "gallery-split-toggle", icon = "view_sidebar", variant = "flat",
    accessible_name = "Toggle the sidebar", on_clicked = function() overlay.toggle_sidebar() end }
  overlay_node, overlay = widgets.overlay_split_view { width = w, height = 300, header_height = 46, sidebar_width = 180,
    header_bar = (widgets.header_bar { width = w, height = 46, title = "Overlay Split View", controls = false,
      variant = "flat", start = { toggle } }),
    sidebar = side { { label = "Inbox", icon = "inbox" }, { label = "Starred", icon = "star" },
      { label = "Sent", icon = "send" } },
    content = ui.Item { anchors = { fill = true },
      widgets.label { text = "Content", variant = "title_2", anchors = { center_in = true } } } }
  local nav_node = widgets.navigation_split_view { width = w, height = 300, breakpoints = { 300, 500 },
    sidebar_width = 180, sidebar = side { { label = "Wi-Fi", icon = "wifi" },
      { label = "Bluetooth", icon = "bluetooth" }, { label = "Display", icon = "desktop_windows" } },
    content = ui.Item { anchors = { fill = true },
      widgets.label { text = "Wi-Fi", variant = "title_2", anchors = { center_in = true } } } }
  return { captioned("Overlay split view", widgets.box { variant = "card", width = w, height = 300, overlay_node }, w),
    captioned("Navigation split view", widgets.box { variant = "card", width = w, height = 300, nav_node }, w) }
end)

local tab_view = page("tab_view", "tab", "Tab View", "A dynamic tabbed container.", function(w)
  local count = 3
  local function content(n)
    return function()
      return ui.Item { width = w, height = 220,
        widgets.label { text = "Tab " .. n, variant = "title_2", anchors = { center_in = true } } }
    end
  end
  local pages, view = widgets.tab_view { id = "gallery-tabs", width = w, height = 220,
    tabs = { { title = "Tab 1", content = content(1) }, { title = "Tab 2", content = content(2) },
      { title = "Tab 3", content = content(3) } },
    on_add = function() count = count + 1 return { title = "Tab " .. count, content = content(count) } end }
  local bar = composites.tab_bar { id = "gallery-tab-bar", view = view, width = w }
  pages.y = 44
  -- The pages on the window's tone under the bar's hairline, as in a window.
  local ground = ui.Rect { x = 1, y = 44, width = w - 2, height = 219, radius = 0, bottom_left_radius = 11,
    bottom_right_radius = 11, color = tokens.color("window_bg"),
    ui.Rect { width = w - 2, height = 1, color = tokens.color("headerbar_shade") } }
  return { widgets.box { variant = "card", width = w, height = 264, bar, ground, pages } }
end)

local toasts_page = page("toasts", "notifications", "Toasts", "Small messages, shown at the bottom.", function(w)
  local holder = ui.Item { width = w, height = 120 }
  local _, toasts = composites.toast_overlay { id = "gallery-toasts", root = window_root or holder, width = 360 }
  local undo = 0
  local function button(id, label, toast)
    return widgets.button { id = id, label = label, width = 180, on_clicked = function() toasts.add_toast(toast()) end }
  end
  ui.reparent(flow(w, {
    button("gallery-toast-simple", "Show a toast", function() return widgets.toast { title = "A simple toast" } end),
    button("gallery-toast-undo", "Toast with action", function()
      undo = undo + 1
      return widgets.toast { title = ("‘Item %d’ deleted"):format(undo), button_label = "Undo" }
    end),
    button("gallery-toast-high", "Urgent toast", function()
      return widgets.toast { title = "Something happened", priority = "high" }
    end),
  }), holder)
  return { holder }
end)

local banners = page("banners", "campaign", "Banner", "A bar with contextual information.", function(w)
  local shown = morf.signal("gallery.banner", true)
  local banner = composites.banner { id = "gallery-banner", width = w, title = "Metered connection — updates paused",
    button_label = "Network settings", button_style = "suggested", revealed = function() return shown:get() end }
  return { banner, (composites.preferences_group { width = w, rows = {
    { kind = "switch_row", id = "gallery-banner-shown", title = "Show the banner",
      active = function() return shown:get() end, on_toggled = function(on) shown:set(on) end } } }) }
end)

local carousel = page("carousel", "view_carousel", "Carousel", "A widget for paginated scrolling.", function(w)
  local node = widgets.carousel { id = "gallery-carousel", width = w, height = 260,
    pages = { card(w - 80, 220, "Swipe"), card(w - 80, 220, "or drag"), card(w - 80, 220, "or scroll") } }
  local lines = widgets.carousel { id = "gallery-carousel-lines", width = w, height = 200, indicator = "lines",
    orientation = "horizontal", pages = { card(w - 80, 160, "One"), card(w - 80, 160, "Two"), card(w - 80, 160, "Three") } }
  return { captioned("Dots", node, w), captioned("Lines", lines, w) }
end)

-- The demo's boxed lists, row for row.
local lists = page("lists", "list", "Boxed Lists", "Rows for the boxed list pattern", function()
  local function radio(on)
    return widgets.check_button { group = "gallery-lists-radio", checked = on, width = 24, height = 24,
      accessible_name = "Prefix" }
  end
  local function flat_icon(icon, name)
    return widgets.button { icon = icon, variant = "flat circular", width = 34, height = 34, accessible_name = name }
  end
  return {
    { rows = {
      { kind = "action_row", id = "gallery-row-action", title = "Rows Have a Title", subtitle = "They also have a subtitle" },
      { kind = "action_row", title = "Rows Can Have Suffix Widgets",
        suffix = widgets.button { label = "Action", width = 70, height = 34 } } } },
    { rows = {
      { kind = "action_row", title = "Rows Can Have Prefix Widgets", prefix = radio(true) },
      { kind = "action_row", title = "Rows Can Have Prefix Widgets", prefix = radio(false) } } },
    { title = "Entry Rows", separate_rows = true, rows = {
      { kind = "entry_row", title = "Entry Row" },
      { kind = "entry_row", title = "Entry With Confirmation", show_apply_button = true },
      { kind = "entry_row", title = "Entry With Suffix", suffix = flat_icon("content_copy", "Copy") },
      { kind = "password_entry_row", title = "Password Entry" } } },
    { title = "Spin Rows", rows = {
      { kind = "spin_row", title = "Spin Row", value = 50, from = 0, to = 100, step = 1 } } },
    { title = "Switch Rows", rows = {
      { kind = "switch_row", id = "gallery-row-switch", title = "Switch Row" } } },
    { title = "Combo Rows", rows = {
      { kind = "combo_row", title = "Combo Row", items = { "Foo", "Bar", "Baz" }, selected = 1 },
      { kind = "combo_row", title = "Enumeration Combo Row", subtitle = "This combo row was created from an enumeration",
        items = { "None", "Start", "End", "Center" }, selected = 1 } } },
    { title = "Expander Rows", rows = {
      { kind = "expander_row", title = "Expander Row", rows = { { kind = "action_row", title = "Nested Row" } } },
      { kind = "expander_row", title = "Expander Row With an Action", suffix = flat_icon("content_copy", "Copy"),
        rows = { { kind = "action_row", title = "Nested Row" } } },
      { kind = "expander_row", title = "Toggleable Expander Row", show_enable_switch = true,
        rows = { { kind = "action_row", title = "Nested Row" } } } } },
    { title = "Property Rows", rows = {
      { kind = "action_row", title = "Property Row", subtitle = "Value", variant = "property" } } },
    { title = "Groups With Suffix", header_suffix = widgets.button { variant = "flat", height = 34, width = 92,
      child = widgets.button_content { icon_name = "add", label = "Suffix" } }, rows = {
      { kind = "action_row", title = "Groups Can Have a Header Suffix" } } },
    { title = "Button Rows", separate_rows = true, rows = {
      { kind = "button_row", title = "Add Input Source", start_icon_name = "add" },
      { kind = "button_row", title = "Add Calendar", end_icon_name = "chevron_right" },
      { kind = "button_row", title = "Delete Event", variant = "destructive" },
      { kind = "button_row", title = "Search", variant = "suggested" } } },
  }
end)

local buttons = page("buttons", "smart_button", "Buttons", "Buttons in every style the stylesheet gives.", function(w)
  local function b(spec) spec.width = spec.width or 120 return widgets.button(spec) end
  return {
    captioned("Styles", flow(w, {
      b { label = "Regular" }, b { label = "Flat", variant = "flat" }, b { label = "Suggested", variant = "suggested" },
      b { label = "Destructive", variant = "destructive" }, b { label = "Opaque", variant = "opaque",
        color = function() return morf.color("#26a269") end },
    }), w),
    captioned("Shapes", flow(w, {
      b { label = "Pill", variant = "pill", width = 140, height = 44 },
      b { icon = "add", variant = "circular", accessible_name = "Add", width = 34 },
      b { icon = "edit", variant = "flat circular", accessible_name = "Edit", width = 34 },
      b { label = "Loading", loading = true },
    }), w),
    captioned("Split and menu buttons", flow(w, {
      (composites.split_button { id = "gallery-split", label = "_Open", use_underline = true, width = 140,
        items = { { label = "Open in New Window" }, { label = "Open Recent…" } }, tooltip = "Open a file",
        dropdown_tooltip = "More ways to open" }),
      (composites.split_button { label = "Save", width = 140, variant = "suggested", items = { { label = "Save As…" } } }),
      (composites.menu_button { label = "Menu", width = 120, items = { { label = "New" }, { label = "Open…" } } }),
    }), w),
    captioned("Button content", flow(w, {
      b { width = 160, accessible_name = "New Tab", child = widgets.button_content { icon_name = "add",
        label = "_New Tab", use_underline = true } },
      ui.Item { width = 200, height = 34, widgets.button_content { icon_name = "document_scanner",
        label = "A label that is long enough to shrink", can_shrink = true, width = 200 } },
    }), w),
  }
end)

local toggles = page("toggles", "toggle_on", "Toggle Groups", "A group of exclusive toggles.", function(w)
  local view = morf.signal("gallery.toggle", "list")
  return {
    captioned("Labels", widgets.toggle_group { id = "gallery-toggle-labels", toggles = {
      widgets.toggle { name = "day", label = "Day" }, widgets.toggle { name = "week", label = "Week" },
      widgets.toggle { name = "month", label = "Month" } }, active = 2, item_width = 90 }, w),
    captioned("Round", widgets.toggle_group { id = "gallery-toggle-round", variant = "round", toggles = {
      widgets.toggle { name = "day", label = "Day" }, widgets.toggle { name = "week", label = "Week" },
      widgets.toggle { name = "month", label = "Month" } }, active = 1, item_width = 90 }, w),
    captioned("Flat", widgets.toggle_group { id = "gallery-toggle-flat", variant = "flat", toggles = {
      widgets.toggle { name = "day", label = "Day" }, widgets.toggle { name = "week", label = "Week" },
      widgets.toggle { name = "month", label = "Month" } }, active = 3, item_width = 90 }, w),
    captioned("Icons", widgets.toggle_group { id = "gallery-toggle-icons",
      toggles = { widgets.toggle { name = "list", icon_name = "view_list", tooltip = "List" },
        widgets.toggle { name = "grid", icon_name = "grid_view", tooltip = "Grid" } },
      active_name = function() return view:get() end,
      on_active_changed = function(_, name) view:set(name) end, item_width = 50 }, w),
    captioned("As wide as what they show", widgets.toggle_group { id = "gallery-toggle-natural", homogeneous = false,
      toggles = { widgets.toggle { name = "a", label = "A" }, widgets.toggle { name = "medium", label = "Medium" },
        widgets.toggle { name = "long", label = "Rather long label" },
        widgets.toggle { name = "off", label = "Disabled", enabled = false } }, active = 1 }, w),
  }
end)

local view_switcher = page("view_switcher", "view_week", "View Switcher",
  "Widgets for switching between the views of a stack.", function(w)
  local VIEWS = { { label = "World", icon = "public" }, { label = "Alarms", icon = "alarm", badge = 3 },
    { label = "Stopwatch", icon = "timer" }, { label = "Timer", icon = "hourglass" } }
  local current = morf.signal("gallery.view", 1)
  local function bound(spec)
    spec.items, spec.current = VIEWS, function() return current:get() end
    spec.on_current_changed = function(i) current:set(i) end
    return spec
  end
  return {
    captioned("Wide", widgets.view_switcher(bound { id = "gallery-view-wide", item_width = 128, policy = "wide" }), w),
    captioned("Inline", widgets.inline_view_switcher(bound { id = "gallery-view-inline", item_width = 104 }), w),
    captioned("Inline, round", widgets.inline_view_switcher(bound { id = "gallery-view-inline-round", variant = "round",
      item_width = 104 }), w),
    captioned("Bar", widgets.view_switcher_bar(bound { id = "gallery-view-bar", item_width = 104 }), w),
  }
end)

local avatar = page("avatar", "account_circle", "Avatar",
  "A user avatar: initials on a colour from the name, an icon, or a picture.", function(w)
  local name = morf.signal("gallery.avatar", "Ada Lovelace")
  local entry = (widgets.entry { id = "gallery-avatar-name", width = 260, height = 40, placeholder = "Name",
    inset = { 10, 0, 10, 0 }, vertical_alignment = "center",
    text = name:get(), well = true, on_edited = function(text) name:set(text) end })
  local list = {}
  for _, who in ipairs { "Grace Hopper", "Alan Turing", "Margaret Hamilton", "Linus", "Katherine Johnson" } do
    list[#list + 1] = widgets.avatar { text = who, size = 48 }
  end
  list[#list + 1] = widgets.avatar { text = "No initials", size = 48, show_initials = false }
  return {
    captioned("Live", ui.Column { gap = 16, align = "center",
      widgets.avatar { id = "gallery-avatar", text = function() return name:get() end, size = 128 }, entry }, w),
    captioned("Names", flow(w, list), w),
  }
end)

local spinner = page("spinner", "progress_activity", "Spinner", "A widget showing a loading state.", function(w)
  return {
    captioned("Sizes", flow(w, { widgets.spinner { size = 16 }, widgets.spinner { size = 32 },
      widgets.spinner { size = 64 } }, 24), w),
    captioned("As a picture", widgets.status_page { width = w, height = 220, title = "Loading",
      paintable = widgets.spinner_paintable { id = "gallery-spinner-paintable", size = 64 },
      description = "A spinner where a status page's icon goes." }, w),
  }
end)

local clamp = page("clamp", "fit_width", "Clamp", "A widget that constrains its child's width.", function(w)
  -- A frame as wide as the scale says, the clamp inside it, and the width
  -- the clamp gives its child written on the child.
  local most = math.max(200, w - 40)
  local room = morf.signal("gallery.clamp.room", most)
  local panel = ui.Rect { height = 84, radius = 8, color = tokens.color("accent_bg", 0.12),
    border_width = 1, border_color = tokens.color("accent_bg", 0.45) }
  ui.reparent(widgets.label { anchors = { center_in = true }, variant = "heading", color = tokens.color("accent"),
    text = function() return string.format("%d px", math.floor((panel.layout_width or 0) + 0.5)) end }, panel)
  local frame = ui.Rect { x = function() return (w - room:get()) / 2 end, y = 20, width = function() return room:get() end,
    height = 108, radius = 12, color = tokens.color("window_fg", 0.03), border_width = 1,
    border_color = tokens.color("window_fg", 0.18),
    (widgets.clamp { x = 12, y = 12, width = function() return room:get() - 24 end, height = 84,
      maximum_size = 400, tightening_threshold = 300, child = panel }) }
  local card = widgets.box { variant = "card", width = w, height = 200, frame,
    widgets.label { x = 20, y = 146, text = "Available width", variant = "caption dim" },
    (widgets.scale { id = "gallery-clamp-room", x = 14, y = 160, width = w - 28, height = 34, from = 160, to = most,
      value = function() return room:get() end, on_moved = function(v) room:set(v) end,
      accessible_name = "Available width" }) }
  return { card, widgets.label { width = w, wrap = true, horizontal_alignment = "center", variant = "dim",
    text = "The child is never wider than 400 px, and eases toward that once the room passes 300 px." } }
end)

local wrap_box = page("wrap_box", "wrap_text", "Wrap Box", "Children in lines that wrap.", function(w)
  local tags = { child_spacing = 6, line_spacing = 6, width = w, justify = "none" }
  for _, word in ipairs { "GNOME", "libadwaita", "GTK", "Rust", "Lua", "Wayland", "Vulkan", "morf", "Adwaita Sans",
    "Accessibility", "Adaptive", "Design" } do
    tags[#tags + 1] = widgets.button { label = word, variant = "pill", height = 34 }
  end
  return { (widgets.wrap_box(tags)) }
end)

local styles = page("styles", "palette", "Style Classes", "The stylesheet's type, colours and surfaces.", function(w)
  local type_rows = { variant = "boxed_list", width = w }
  for _, class in ipairs { "title_1", "title_2", "title_3", "title_4", "heading", "body", "caption_heading", "caption",
    "monospace" } do
    local name = class:gsub("_", " ")
    type_rows[#type_rows + 1] = ui.Item { width = w, height = class == "title_1" and 56 or 44,
      widgets.label { text = name:sub(1, 1):upper() .. name:sub(2), variant = class, x = 14, width = w - 140,
        elide = "right", anchors = { vertical_center = true } },
      widgets.label { text = "." .. class:gsub("_", "-"), variant = "caption dim", width = 110,
        horizontal_alignment = "right", anchors = { right = true, right_margin = 14, vertical_center = true } } }
  end
  local type_list = widgets.box(type_rows)
  local colors = require("kit").tokens.colors
  local swatches = {}
  for _, name in ipairs { "accent_bg", "destructive_bg", "success_bg", "warning_bg", "error_bg" } do
    swatches[#swatches + 1] = ui.Column { gap = 4, align = "center",
      ui.Rect { width = 72, height = 48, radius = 9, color = colors[name] },
      widgets.label { text = name:gsub("_bg", ""), variant = "caption" } }
  end
  return {
    captioned("Typography", type_list, w),
    captioned("Colours", flow(w, swatches), w),
    captioned("Surfaces", flow(w, { card(140, 80, "card"),
      widgets.box { variant = "view", width = 140, height = 80, widgets.label { text = "view", anchors = { center_in = true } } },
      widgets.box { variant = "osd", width = 140, height = 80,
        widgets.label { text = "osd", anchors = { center_in = true } } } }), w),
  }
end)

-- A pill under a page's status page that opens what the page shows.
local function run(id, label, fn)
  return widgets.button { id = id, label = label, variant = "pill", width = 200, height = 44, on_clicked = fn }
end

local alert_dialog = page("alert_dialog", "chat_info", "Alert Dialog", "Adaptive alert dialog", function(w)
  local alert = widgets.alert_dialog { id = "gallery-alert", root = window_root, heading = "Save Changes?",
    body = "Open document contains unsaved changes. Changes which are not saved will be permanently lost.",
    responses = { { id = "cancel", label = "_Cancel" }, { id = "discard", label = "_Discard", appearance = "destructive" },
      { id = "save", label = "_Save", appearance = "suggested" } },
    default_response = "save", close_response = "cancel" }
  return { flow(w, { run("gallery-open-alert", "Alert Dialog", function() alert.open() end) }) }
end)

local dialogs = page("dialogs", "chat", "More Dialogs", "Adaptive dialogs, preferences and shortcuts.", function(w)
  local dialog = widgets.dialog { id = "gallery-dialog", root = window_root, title = "Dialog", width = 360,
    body = "A dialog floats over the window, or rises from the bottom as a sheet when the window is narrow.",
    buttons = { { label = "Close" } } }
  local _, prefs = composites.preferences_dialog { id = "gallery-preferences", root = window_root,
    title = "Preferences", search_enabled = true, pages = {
      { name = "General", icon = "tune", groups = { { title = "Look", rows = {
        { kind = "switch_row", title = "Dark style" }, { kind = "combo_row", title = "Accent",
          items = { "Blue", "Teal", "Pink" }, selected = 1 } } } } },
      { name = "Sound", icon = "volume_up", groups = { { title = "Output", rows = {
        { kind = "action_row", title = "Speakers" } } } } } } }
  local _, keys = composites.shortcuts_dialog { id = "gallery-shortcuts", root = window_root,
    title = "Keyboard Shortcuts", groups = {
      { title = "General", shortcuts = { { keys = "Ctrl+Q", description = "Quit" },
        { keys = "Ctrl+?", description = "Keyboard shortcuts" } } },
      { title = "Tabs", shortcuts = { { keys = "Ctrl+T", description = "New tab" },
        { keys = "Ctrl+W", description = "Close tab" } } } } }
  return { ui.Column { gap = 12, align = "center", width = w,
    run("gallery-open-dialog", "Dialog", function() dialog.open() end),
    run("gallery-open-preferences", "Preferences Dialog", function() prefs.open() end),
    run("gallery-open-shortcuts", "Shortcuts Dialog", function() keys.open() end) } }
end)

local about = page("about", "info", "About Dialog", "A dialog showing information about the application.",
  function(w)
  local _, dialog = composites.about_dialog { id = "gallery-about", root = window_root,
    app_name = "Adwaita Gallery", version = "1.0", icon = "palette", developer_name = "The morf authors",
    comments = "A tour of the libadwaita widgets in morf's widget kit.",
    developers = { "The morf authors" }, designers = { "GNOME Design Team" }, license_type = "mit_x11",
    copyright = "© 2026 The morf authors" }
  return { flow(w, { run("gallery-open-about", "About Dialog", function() dialog.open() end) }) }
end)

-- AdwBottomSheet: the page is the sheet's content, the bar at its foot
-- pulls the sheet up.
local bottom_sheet = function(width, height)
  local H = math.max(240, math.floor(height))
  local bar = ui.Item { width = width, height = 46,
    ui.Rect { anchors = { fill = true }, color = tokens.color("window_bg") },
    ui.Rect { width = width, height = 1, color = tokens.color("window_fg", 0.12) },
    widgets.label { text = "Pull Up Here", anchors = { center_in = true } } }
  local sheet = widgets.status_page { width = width, height = math.floor(H * 0.6) - 36, icon_name = "bottom_panel_open",
    title = "Bottom Sheet", description = "Drag it down, press outside it or Escape to close it.", variant = "compact" }
  local node = widgets.bottom_sheet { id = "gallery-bottom-sheet", width = width, height = H, sheet = sheet,
    bottom_bar = bar, bottom_bar_height = 46,
    content = widgets.status_page { width = width, height = H - 46, icon_name = "bottom_panel_open",
      title = "Bottom Sheet", description = "A bottom sheet with an optional bottom bar" } }
  return ui.Item { id = "gallery-bottom_sheet", width = width, height = H, node }
end

-- AdwMultiLayoutView: the same two children in a row when wide and a
-- column when narrow, by the toggle or the card's width.
local multi_layout_view = page("multi_layout_view", "dashboard", "Multi-Layout View",
  "A widget for switching between different layouts", function(w)
  local adaptive = require("lib.kit.archetypes.adaptive")
  local which = morf.signal("gallery.mlv", "wide")
  local function pane(text, color)
    return ui.Rect { radius = 9, color = tokens.color(color, 0.18), border_width = 1,
      border_color = tokens.color(color, 0.5), widgets.label { text = text, variant = "heading", anchors = { center_in = true } } }
  end
  local view, mlv = adaptive.multi_layout_view { id = "gallery-mlv", width = w - 24, height = 220,
    layouts = {
      adaptive.layout("wide", function(slot)
        return ui.Row { gap = 12, slot("list", { width = 140, height = 220, fill = true }),
          slot("detail", { width = w - 176, height = 220, fill = true }) }
      end),
      adaptive.layout("narrow", function(slot)
        return ui.Column { gap = 12, slot("detail", { width = w - 24, height = 136, fill = true }),
          slot("list", { width = w - 24, height = 72, fill = true }) }
      end) },
    children = { list = pane("Sidebar", "accent_bg"), detail = pane("Content", "success_bg") },
    layout_name = which:get() }
  morf.effect("gallery.mlv", function() mlv.layout_name = which:get() end, { owner = view })
  view.x, view.y = 12, 12
  return {
    flow(w, { (widgets.toggle_group { id = "gallery-mlv-layout", toggles = {
      widgets.toggle { name = "wide", label = "Wide" }, widgets.toggle { name = "narrow", label = "Narrow" } },
      active_name = function() return which:get() end, on_active_changed = function(_, name) which:set(name) end,
      item_width = 100 }) }),
    widgets.box { variant = "card", width = w, height = 244, view },
  }
end)

-- AdwTimedAnimation and AdwSpringAnimation moving a ball across, as the
-- demo's page does.
local animations = function(width, height)
  local animation = require("lib.kit.animation")
  local col = math.max(1, math.min(400, width - 24))
  local cfg = morf.state { kind = "timed", easing = 7, duration = 500, repeats = 1, reverse = false,
    alternate = false, damping = 1, mass = 1, stiffness = 100, clamp = false }
  local p = morf.signal("gallery.anim.p", 0)
  local ball = ui.Rect { width = 24, height = 24, radius = 12, color = tokens.color("success_bg"), y = 0,
    x = function() return math.floor(p:get() * (col - 24)) end }
  local running
  local easings = animation.easings
  local function make()
    if running then running.reset() end
    local target = animation.callback_target(function(v) p:set(v) end)
    if cfg.kind == "timed" then
      running = animation.timed { target = target, value_from = 0, value_to = 1, duration = cfg.duration,
        easing = easings[cfg.easing], repeat_count = cfg.repeats, reverse = cfg.reverse, alternate = cfg.alternate }
    else
      running = animation.spring { target = target, value_from = 0, value_to = 1, clamp = cfg.clamp,
        spring_params = animation.spring_params(cfg.damping, cfg.mass, cfg.stiffness) }
    end
    return running
  end
  local function playing() local _ = p:get() return running ~= nil and running.state() == "playing" end
  local controls = ui.Row { gap = 12, align = "center",
    widgets.button { id = "gallery-anim-reset", icon = "skip_previous", variant = "flat circular",
      accessible_name = "Reset", on_clicked = function() if running then running.reset() end p:set(0) end },
    widgets.button { id = "gallery-anim-play", variant = "circular suggested", width = 48, height = 48,
      icon = function() return playing() and "pause" or "play_arrow" end, accessible_name = "Play",
      on_clicked = function()
        if running and running.state() == "playing" then running.pause()
        elseif running and running.state() == "paused" then running.resume()
        else make().play() end
      end },
    widgets.button { id = "gallery-anim-skip", icon = "skip_next", variant = "flat circular", accessible_name = "Skip",
      on_clicked = function() (running or make()).skip() end } }
  local names = {}
  for i, e in ipairs(easings) do names[i] = e:gsub("_", " "):gsub("^%l", string.upper) end
  local function num(key) return function(v) cfg[key] = v end end
  local timed = composites.preferences_group { width = col, rows = {
    { kind = "combo_row", title = "Easing", items = names, selected = cfg.easing, on_changed = function(i) cfg.easing = i end },
    { kind = "spin_row", title = "Duration", value = cfg.duration, from = 0, to = 5000, step = 50, on_changed = num("duration") },
    { kind = "spin_row", title = "Repeat Count", value = cfg.repeats, from = 0, to = 100, step = 1, on_changed = num("repeats") },
    { kind = "switch_row", title = "Reverse", active = false, on_toggled = function(on) cfg.reverse = on end },
    { kind = "switch_row", title = "Alternate", active = false, on_toggled = function(on) cfg.alternate = on end } } }
  local spring = composites.preferences_group { width = col, rows = {
    { kind = "spin_row", title = "Damping Ratio", value = 1, from = 0, to = 10, step = 0.1, digits = 1, on_changed = num("damping") },
    { kind = "spin_row", title = "Mass", value = 1, from = 1, to = 100, step = 1, on_changed = num("mass") },
    { kind = "spin_row", title = "Stiffness", value = 100, from = 1, to = 1000, step = 10, on_changed = num("stiffness") },
    { kind = "switch_row", title = "Clamp", active = false, on_toggled = function(on) cfg.clamp = on end } } }
  timed.visible = function() return cfg.kind == "timed" end
  spring.visible = function() return cfg.kind == "spring" end
  local kinds = widgets.toggle_group { id = "gallery-anim-kind", toggles = {
    widgets.toggle { name = "timed", label = "Timed" }, widgets.toggle { name = "spring", label = "Spring" } },
    active_name = function() return cfg.kind end, item_width = 120,
    on_active_changed = function(_, name) cfg.kind = name if running then running.reset() end p:set(0) end }
  return ui.Item { id = "gallery-animations", width = width, height = height,
    widgets.status_page { width = width, height = height, title = "Animations", description = "Simple transitions",
      ui.Column { gap = 24, align = "center", width = col, ui.Item { width = col, height = 24, ball }, controls, kinds,
        ui.Item { width = col, height = function()
          return ((cfg.kind == "timed" and timed or spring).layout_height or 0)
        end, timed, spring } } } }
end

-- The sidebar's sections, as the demo has them; each page's `section`.
M.SECTIONS = { "", "Navigation", "Controls", "Display", "Dialogs", "Layout", "Miscellaneous" }

M.PAGES = {
  { key = "welcome", section = 1, title = "Welcome", icon = "waving_hand", build = welcome },
  { key = "navigation_view", section = 2, title = "Navigation View", icon = "arrow_forward", build = navigation_view },
  { key = "split_views", section = 2, title = "Split Views", icon = "view_sidebar", build = split_views },
  { key = "view_switcher", section = 2, title = "View Switcher", icon = "view_week", build = view_switcher },
  { key = "tab_view", section = 2, title = "Tab View", icon = "tab", build = tab_view },
  { key = "bottom_sheet", section = 2, title = "Bottom Sheet", icon = "bottom_panel_open", build = bottom_sheet },
  { key = "carousel", section = 2, title = "Carousel", icon = "view_carousel", build = carousel },
  { key = "lists", section = 3, title = "Boxed Lists", icon = "list", build = lists },
  { key = "toggles", section = 3, title = "Toggle Groups", icon = "toggle_on", build = toggles },
  { key = "buttons", section = 3, title = "Buttons", icon = "smart_button", build = buttons },
  { key = "banners", section = 4, title = "Banner", icon = "campaign", build = banners },
  { key = "toasts", section = 4, title = "Toasts", icon = "notifications", build = toasts_page },
  { key = "spinner", section = 4, title = "Spinner", icon = "progress_activity", build = spinner },
  { key = "avatar", section = 4, title = "Avatar", icon = "account_circle", build = avatar },
  { key = "alert_dialog", section = 5, title = "Alert Dialog", icon = "chat_info", build = alert_dialog },
  { key = "about", section = 5, title = "About Dialog", icon = "info", build = about },
  { key = "dialogs", section = 5, title = "More Dialogs", icon = "chat", build = dialogs },
  { key = "clamp", section = 6, title = "Clamp", icon = "fit_width", build = clamp },
  { key = "wrap_box", section = 6, title = "Wrap Box", icon = "wrap_text", build = wrap_box },
  { key = "multi_layout_view", section = 6, title = "Multi-Layout View", icon = "dashboard", build = multi_layout_view },
  { key = "styles", section = 7, title = "Style Classes", icon = "palette", build = styles },
  { key = "animations", section = 7, title = "Animations", icon = "animation", build = animations },
}

return M
