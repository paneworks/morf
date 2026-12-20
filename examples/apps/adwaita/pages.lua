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
local style_manager = require("lib.kit.style")

local M = {}

local function val(v) if type(v) == "function" then return v() end return v end

local window_root, active_toasts, palette_opener
local current_page = morf.signal("gallery.current_page", "welcome")
--- Hands the pages the node their dialogs and toasts cover.
function M.overlay(root, open_palette) window_root = root palette_opener = open_palette end
--- Dismisses page-scoped toasts when switching away from the toasts page.
function M.on_page(key)
  current_page:set(key)
  if active_toasts and key ~= "toasts" then active_toasts.dismiss_all() end
end

-- A row of nodes that wraps, centred lines apart.
local function flow(width, list, gap)
  local f = ui.Flex { direction = "row", wrap = true, gap = gap or 12, width = width, justify = "center", align = "center" }
  for _, node in ipairs(list) do ui.reparent(node, f) end
  return f
end

-- A caption over what it names.
local function captioned(text, node, width)
  return ui.Column { gap = 8, align = "center", width = width,
    widgets.label { text = text, variant = "heading", width = width, horizontal_alignment = "center" }, node }
end

-- A pill that runs a demo, as the demo's pages have.
local function run(id, label, fn, width)
  return widgets.button { id = id, label = label, variant = "pill", width = width, height = 44, on_clicked = fn }
end

-- A page as the demo has it: a status page with the widget's icon, name
-- and purpose over `groups` (nodes, or group specs), 24 px apart.
-- `icon` is an icon name, or `{ paintable = function(col) end, variant }`;
-- `wide` lets the column take the status page's 600 px.
local function page(key, icon, title, description, groups, wide)
  return function(width, height)
    local cap = wide and 600 or 400
    local col = type(width) == "function"
      and function() return math.max(1, math.min(cap, width() - 24)) end
      or math.max(1, math.min(cap, width - 24))
    local list = { gap = 24, width = col }
    for _, g in ipairs(groups(col)) do
      if type(g) == "table" and g.kind == nil and (g.rows or g.title) then
        local s = { width = col }
        for k, v in pairs(g) do s[k] = v end
        g = composites.preferences_group(s)
      end
      list[#list + 1] = g
    end
    local look = type(icon) == "table" and icon or { icon_name = icon }
    local status = { width = width, height = height, icon_name = look.icon_name, variant = look.variant,
      paintable = look.paintable and look.paintable(col) or nil, title = title, description = description }
    if #list > 0 then status[1] = ui.Column(list) end
    return ui.Item { id = "gallery-" .. key, width = width, height = height, widgets.status_page(status) }
  end
end

-- A demo in a dialog of its own, as the demo opens its windows: a header
-- with `title` and a close button over what `build(width, height, close)`
-- returns. `build` may return header_bar fields as its second value, or
-- false to draw its own header over the whole dialog. Returns `open`.
local function demo_dialog(id, title, W, H, build)
  local dialog
  local function close() dialog.close() end
  return function()
    if not dialog then
      local HEAD = tokens.space("header_height") or 47
      local body, header, extra = build(W, H - HEAD, close)
      local root
      if header == false then
        root = ui.Item { width = W, height = H, body }
      else
        local spec = { id = id .. "-header", width = W, height = HEAD, title = title, controls = false, variant = "flat",
          ["end"] = { widgets.button { id = id .. "-close", icon = "close", variant = "flat circular titlebutton",
            width = 32, height = 32, accessible_name = "Close", on_clicked = close } } }
        for k, v in pairs(header or {}) do spec[k] = v end
        if spec.navigation then spec.title = nil end
        root = ui.Item { width = W, height = H, widgets.header_bar(spec),
          ui.Item { y = HEAD, width = W, height = H - HEAD, clip = true, body } }
      end
      local spec = { id = id, root = window_root, title = title, width = W, height = H, content = root }
      for k, v in pairs(extra or {}) do spec[k] = v end
      dialog = widgets.dialog(spec)
    end
    dialog.open()
  end
end

local function card(width, height, text, x, y)
  local node = widgets.box { variant = "card", width = width, height = height,
    widgets.label { text = text, variant = "heading", anchors = { center_in = true } } }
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
  "A page-based navigation container", function(w)
  local open = demo_dialog("gallery-navigation-demo", "Navigation View", 480, 420, function(W, H)
    local nav
    local function step(next_name)
      return function()
        return ui.Item { width = W, height = H,
          widgets.button { id = next_name and ("gallery-nav-" .. next_name) or "gallery-nav-start",
            anchors = { center_in = true }, variant = "pill", height = 44,
            label = next_name and ("Open " .. next_name:gsub("^%l", string.upper)) or "Back to the Start",
            on_clicked = function() if next_name then nav.push(next_name) else nav.pop_to_tag("first") end end } }
      end
    end
    local navigation = require("lib.kit.archetypes.navigation")
    local node
    node, nav = widgets.navigation_view { id = "gallery-navigation", width = W, height = H, current = "first",
      pages = { first = navigation.page { title = "Page 1", child = step("second") },
        second = navigation.page { title = "Page 2", can_pop = true, child = step("third") },
        third = navigation.page { title = "Page 3", can_pop = true, child = step() } } }
    return node, { navigation = nav }
  end)
  return { flow(w, { run("gallery-open-navigation", "Run the Demo", open) }) }
end)

local split_views = page("split_views", "view_sidebar", "Split Views",
  "Widgets that display sidebar and content", function(w)
  local function side(items, width, on_changed)
    return ui.Item { width = width, height = 400,
      (require("lib.kit.archetypes.selection").make("sidebar_list", { items = items, current = 1, width = width - 12,
        x = 6, y = 6, item_width = width - 12, item_height = 42, on_current_changed = on_changed })) }
  end
  local function centred(text)
    return ui.Item { anchors = { fill = true },
      widgets.label { text = text, variant = "title_2", anchors = { center_in = true } } }
  end
  local open_nav = demo_dialog("gallery-nav-split-demo", "Navigation Split View", 720, 480, function(W, H, close)
    local head = tokens.space("header_height") or 47
    local nav_items = { { label = "Wi-Fi", icon = "wifi" }, { label = "Bluetooth", icon = "bluetooth" },
      { label = "Display", icon = "desktop_windows" } }
    local picked = morf.signal("gallery.nav_split.item", 1)
    local sidebar_pane = ui.Item { width = 220, height = H + head,
      widgets.header_bar { width = 220, height = head, title = "Sidebar", controls = false, variant = "flat" },
      ui.Item { y = head, width = 220, height = H, side(nav_items, 220, function(i) picked:set(i) end) } }
    local content_w = W - 220
    local content_pane = ui.Item { width = content_w, height = H + head,
      widgets.header_bar { width = content_w, height = head,
        title = function() local it = nav_items[picked:get()] return it and it.label or "Content" end,
        controls = false, variant = "flat",
        ["end"] = { widgets.button { id = "gallery-nav-split-demo-close", icon = "close",
          variant = "flat circular titlebutton", width = 32, height = 32,
          accessible_name = "Close", on_clicked = close } } },
      ui.Item { y = head, width = content_w, height = H,
        centred(function() local it = nav_items[picked:get()] return it and it.label or "" end) } }
    return (widgets.navigation_split_view { width = W, height = H + head, breakpoints = { 300, 500 },
      sidebar_width = 220, sidebar = sidebar_pane, content = content_pane }), false
  end)
  local open_overlay = demo_dialog("gallery-overlay-split-demo", "Overlay Split View", 720, 480, function(W, H, close)
    local head = tokens.space("header_height") or 47
    local overlay_node, overlay
    local overlay_items = { { label = "Inbox", icon = "inbox" }, { label = "Starred", icon = "star" },
      { label = "Sent", icon = "send" } }
    local picked = morf.signal("gallery.overlay_split.item", 1)
    local toggle = widgets.button { id = "gallery-split-toggle", icon = "view_sidebar", variant = "flat",
      accessible_name = "Toggle the sidebar", on_clicked = function() overlay.toggle_sidebar() end }
    overlay_node, overlay = widgets.overlay_split_view { width = W, height = H + head, header_height = head,
      sidebar_width = 220,
      header_bar = (widgets.header_bar { width = W, height = head, title = "Overlay Split View", controls = false,
        variant = "flat", start = { toggle }, ["end"] = { widgets.button { id = "gallery-overlay-split-demo-close",
          icon = "close", variant = "flat circular titlebutton", width = 32, height = 32,
          accessible_name = "Close", on_clicked = close } } }),
      sidebar = side(overlay_items, 220, function(i) picked:set(i) end),
      content = centred(function() local it = overlay_items[picked:get()] return it and it.label or "Content" end) }
    return overlay_node, false
  end)
  local btn_w = type(w) == "function" and function() return math.min(w(), 264) end or math.min(w, 264)
  return { ui.Column { gap = 18, align = "center", width = w,
    run("gallery-open-nav-split", "Navigation Split View", open_nav, btn_w),
    run("gallery-open-overlay-split", "Overlay Split View", open_overlay, btn_w) } }
end)

local tab_view = page("tab_view", "tab", "Tab View", "A modern tab widget", function(w)
  local open = demo_dialog("gallery-tabs-demo", "Tab View", 640, 460, function(W, H)
    local count = 3
    local bar_h = 38
    local function content(n)
      return function()
        return ui.Item { width = W, height = H - bar_h,
          widgets.label { text = "Tab " .. n, variant = "title_1", anchors = { center_in = true } } }
      end
    end
    local pages, view = widgets.tab_view { id = "gallery-tabs", width = W, height = H - bar_h,
      tabs = { { title = "Tab 1", content = content(1) }, { title = "Tab 2", content = content(2) },
        { title = "Tab 3", content = content(3) } },
      on_add = function() count = count + 1 return { title = "Tab " .. count, content = content(count) } end,
      default_icon = "tab",
      menu_model = function(page)
        local v, at = page.view, page.view.page_position(page) or 1
        return {
          { label = page.pinned and "Unpin Tab" or "Pin Tab", on_clicked = function() v.set_page_pinned(page, not page.pinned) end },
          { label = "Move Left", enabled = at > 1 + (page.pinned and 0 or v.n_pinned_pages()),
            on_clicked = function() v.reorder_backward(page) end },
          { label = "Move Right", enabled = at < (page.pinned and v.n_pinned_pages() or v.n_pages()),
            on_clicked = function() v.reorder_forward(page) end },
          { label = "Close Other Tabs", enabled = v.n_pages() > 1, on_clicked = function() v.close_other_pages(page) end },
          { label = "Close", enabled = not page.pinned, on_clicked = function() v.close_page(page) end },
        }
      end }
    local bar = composites.tab_bar { id = "gallery-tab-bar", view = view, width = W, height = bar_h }
    pages.y = bar_h
    return ui.Item { width = W, height = H,
      ui.Rect { width = W, height = bar_h, color = tokens.role("surface_top") },
      ui.Rect { y = 0, width = W, height = 1, color = tokens.color("border") },
      bar, pages,
      ui.Rect { y = bar_h, width = W, height = 1, color = tokens.color("border") } }
  end)
  return { flow(w, { run("gallery-open-tabs", "Run the Demo", open) }) }
end)

local toasts_page = function(width, height)
  local col = type(width) == "function"
    and function() return math.max(1, math.min(400, width() - 24)) end
    or math.max(1, math.min(400, width - 24))
  local toasts
  local deleted, undo_shown, undo_toast = 0, morf.signal("gallery.toast.undo", false), nil
  local function show(id, fn) return widgets.button { id = id, label = "Show", height = 34, on_clicked = fn } end
  local undo = widgets.button { icon = "delete", variant = "flat circular", accessible_name = "Dismiss",
    enabled = function() return undo_shown:get() end,
    on_clicked = function()
      if undo_toast then undo_toast.dismiss() undo_toast = nil end
      undo_shown:set(false)
    end }
  local group = composites.preferences_group { width = col, rows = {
    { kind = "action_row", title = "Simple Toast", suffix = show("gallery-toast-simple", function()
      toasts.add_toast(widgets.toast { title = "Simple Toast" }) end) },
    { kind = "action_row", title = "Toast With an Action", suffix = { undo, show("gallery-toast-undo", function()
      deleted = deleted + 1
      undo_shown:set(true)
      undo_toast = toasts.add_toast(widgets.toast { title = ("‘Lorem Ipsum’ deleted (%d)"):format(deleted),
        button_label = "_Undo", use_underline = true,
        on_button_clicked = function() undo_shown:set(false) undo_toast = nil end,
        on_dismissed = function() undo_shown:set(false) undo_toast = nil end })
    end) }, suffix_width = 80 },
    { kind = "action_row", title = "Toast With a Detailed Action", suffix = show("gallery-toast-action", function()
      local actions = require("lib.kit.actions")
      if not actions.has("gallery.restore") then
        actions.add("gallery.restore", function(target)
          toasts.add_toast(widgets.toast { title = ("Restored %s"):format(tostring(target)) })
        end)
      end
      local t = widgets.toast { title = "‘notes.txt’ moved to the trash", button_label = "_Restore", use_underline = true }
      t.set_detailed_action_name("gallery.restore::notes.txt")
      toasts.add_toast(t) end) },
    { kind = "action_row", title = "Toast With a Long Title", suffix = show("gallery-toast-long", function()
      toasts.add_toast(widgets.toast { title = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do " ..
        "eiusmod tempor incididunt ut labore et dolore magnam aliquam quaerat voluptatem." })
    end) },
    { kind = "action_row", title = "Dismiss all Toasts", suffix = widgets.button { id = "gallery-toast-dismiss",
      label = "Dismiss", height = 34, on_clicked = function() toasts.dismiss_all() end } } } }
  local status = widgets.status_page { width = width, height = height, icon_name = "notifications",
    title = "Toasts", description = "Transient in-app notifications", ui.Column { gap = 24, width = col, group } }
  local overlay_node
  overlay_node, toasts = composites.toast_overlay { id = "gallery-toasts", child = status, width = width, height = height }
  active_toasts = toasts
  return ui.Item { id = "gallery-toasts", width = width, height = height, overlay_node }
end

-- AdwBanner across the top of the page, set from the rows under it.
local banners = function(width, height)
  local st = morf.state { shown = true, title = "Metered connection — updates paused",
    button = "_Network Settings", with_button = true, suggested = false }
  local banner = composites.banner { id = "gallery-banner", width = width, use_underline = true,
    title = function() return st.title end,
    button_label = function() return st.with_button and st.button or nil end,
    button_style = function() return st.suggested and "suggested" or "default" end,
    revealed = function() return st.shown end }
  local col = type(width) == "function"
    and function() return math.max(1, math.min(400, width() - 24)) end
    or math.max(1, math.min(400, width - 24))
  local rows = composites.preferences_group { width = col, rows = {
    { kind = "switch_row", id = "gallery-banner-shown", title = "Show Banner",
      active = function() return st.shown end, on_toggled = function(on) st.shown = on end },
    { kind = "entry_row", title = "Title", text = st.title, on_changed = function(t) st.title = t end },
    { kind = "entry_row", title = "Button", text = st.button, on_changed = function(t) st.button = t end,
      suffix = widgets.switch { id = "gallery-banner-with-button", active = true,
        on_toggled = function(on) st.with_button = on end,
        accessible_name = "Show the button" }, suffix_width = 56 },
    { kind = "switch_row", id = "gallery-banner-suggested", title = "Suggested Style",
      active = function() return st.suggested end,
      on_toggled = function(on) st.suggested = on end } } }
  local function top() return banner.layout_height or 0 end
  local function body_h() return val(height) - top() end
  return ui.Item { id = "gallery-banners", width = width, height = height, banner,
    ui.Item { y = top, width = width, height = body_h,
      widgets.status_page { width = width, height = body_h, icon_name = "campaign",
        title = "Banner", description = "A bar with contextual information", rows } } }
end

-- The whole page a carousel: the page's status, its settings, and another
-- page; a change of orientation or indicator builds it again where it was.
local function carousel(width, height)
  local st = morf.state { orientation = 1, indicator = 1, wheel = true, long = false }
  local holder = ui.Item { id = "gallery-carousel-page", width = width, height = height }
  local shown, car, at = nil, nil, 1
  local function build()
    if car then at = car.current() end
    if shown then ui.destroy(shown, true) end
    local col = type(width) == "function"
      and function() return math.max(1, math.min(400, width() - 24)) end
      or math.max(1, math.min(400, width - 24))
    local settings = function(w, h)
      local group = composites.preferences_group { width = col, rows = {
          { kind = "combo_row", id = "gallery-carousel-orientation", title = "Orientation",
            items = { "Horizontal", "Vertical" }, selected = st.orientation,
            on_changed = function(i) st.orientation = i end },
          { kind = "combo_row", id = "gallery-carousel-indicator", title = "Page Indicators",
            items = { "Dots", "Lines" }, selected = st.indicator, on_changed = function(i) st.indicator = i end },
          { kind = "switch_row", id = "gallery-carousel-wheel", title = "Scroll Wheel",
            active = function() return st.wheel end, on_toggled = function(on) st.wheel = on end },
          { kind = "switch_row", id = "gallery-carousel-long", title = "Long Swipes",
            active = function() return st.long end, on_toggled = function(on) st.long = on end } } }
      return ui.Item { width = w, height = h,
        ui.Item { x = function() return math.floor((val(w) - val(col)) / 2) end, width = col,
          height = function() return group.layout_height or 0 end,
          y = function() return math.floor((val(h) - (group.layout_height or 0)) / 2) end, group } }
    end
    local another = function(w, h)
      return ui.Item { width = w, height = h,
        ui.Column { anchors = { center_in = true }, gap = 24, align = "center",
          widgets.label { text = "Another Page", variant = "title_1" },
          widgets.button { id = "gallery-carousel-return", label = "Return to the First Page", variant = "pill suggested",
            height = 44, on_clicked = function() car.scroll_to(1, true) end } } }
    end
    local status = function(w, h)
      return widgets.status_page { width = w, height = h, icon_name = "view_carousel", title = "Carousel",
        description = "A widget for paginated scrolling" }
    end
    shown, car = widgets.carousel { id = "gallery-carousel", width = width, height = height, arrows = false,
      orientation = st.orientation == 2 and "vertical" or "horizontal",
      indicator = st.indicator == 2 and "lines" or "dots", allow_scroll_wheel = st.wheel,
      allow_long_swipes = st.long, current = at, pages = { status, settings, another } }
    ui.reparent(shown, holder)
  end
  build()
  local made = st.orientation .. st.indicator .. tostring(st.wheel) .. tostring(st.long)
  morf.effect("gallery.carousel." .. tostring(holder), function()
    local now = st.orientation .. st.indicator .. tostring(st.wheel) .. tostring(st.long)
    if now ~= made then
      made = now
      morf.time.timer(1, build, false)
    end
  end, { owner = holder })
  return holder
end

-- The demo's boxed lists, row for row.
local lists = page("lists", "list", "Boxed Lists", "Rows for the boxed list pattern", function(col)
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
        suffix = widgets.button { label = "Action", height = 34 } },
      { kind = "action_row", title = "Rows Can Have a Body", subtitle = "Under the subtitle",
        body = widgets.label { text = "A body is any widget, laid out under the title and subtitle.", variant = "caption",
          wrap = true, width = type(col) == "function" and function() return math.max(1, col() - 28) end or (col - 28) } } } },
    { rows = {
      { kind = "action_row", title = "Rows Can Have Prefix Widgets", prefix = radio(true) },
      { kind = "action_row", title = "Rows Can Have Prefix Widgets", prefix = radio(false) } } },
    { title = "Entry Rows", separate_rows = true, rows = {
      { kind = "entry_row", title = "Entry Row" },
      { kind = "entry_row", title = "Entry With Confirmation", show_apply_button = true },
      { kind = "entry_row", title = "Entry With Suffix", suffix = flat_icon("content_copy", "Copy") },
      { kind = "entry_row", id = "gallery-entry-emoji", title = "Emoji Completion (type :smile)",
        enable_emoji_completion = true, root = window_root },
      { kind = "entry_row", title = "Uppercase Entry", input_hints = { "uppercase_chars" },
        attributes = { weight = 700 } },
      { kind = "password_entry_row", title = "Password Entry" } } },
    { title = "Spin Rows", rows = {
      { kind = "spin_row", title = "Spin Row", value = 50, from = 0, to = 100, step = 1 },
      { kind = "spin_row", title = "Spin Row With an Adjustment", digits = 1,
        adjustment = { value = 5, lower = 0, upper = 10, step_increment = 0.5, page_increment = 2 } } } },
    { title = "Switch Rows", rows = {
      { kind = "switch_row", id = "gallery-row-switch", title = "Switch Row" } } },
    { title = "Combo Rows", rows = {
      { kind = "combo_row", title = "Combo Row", items = { "Foo", "Bar", "Baz" }, selected = 1 },
      { kind = "combo_row", title = "Enumeration Combo Row", subtitle = "This combo row was created from an enumeration",
        subtitle_lines = 0, items = { "None", "Start", "End", "Center" }, selected = 1 },
      { kind = "combo_row", id = "gallery-combo-sections", title = "Combo Row With Sections", selected = 1,
        items = { { label = "Apple", section = "Fruit" }, { label = "Pear", section = "Fruit" },
          { label = "Carrot", section = "Vegetables" }, { label = "Leek", section = "Vegetables" } },
        factory = function(item) return widgets.label { text = item.label, variant = "accent" } end,
        header_factory = function(section)
          return widgets.label { text = section, variant = "caption_heading dim", x = 10, anchors = { vertical_center = true } }
        end } } },
    { title = "Expander Rows", rows = {
      { kind = "expander_row", title = "Expander Row", rows = { { kind = "action_row", title = "Nested Row" } } },
      { kind = "expander_row", title = "Expander Row With an Action", suffix = flat_icon("content_copy", "Copy"),
        rows = { { kind = "action_row", title = "Nested Row" } } },
      { kind = "expander_row", title = "Toggleable Expander Row", show_enable_switch = true,
        rows = { { kind = "action_row", title = "Nested Row" } } } } },
    { title = "Property Rows", rows = {
      { kind = "action_row", title = "Property Row", subtitle = "Value", variant = "property" } } },
    { title = "Groups With Suffix", header_suffix = widgets.button { variant = "flat", height = 34,
      child = widgets.button_content { icon_name = "add", label = "Suffix" } }, rows = {
      { kind = "action_row", title = "Groups Can Have a Header Suffix" } } },
    { title = "Button Rows", separate_rows = true, rows = {
      { kind = "button_row", title = "Add Input Source", start_icon_name = "add" },
      { kind = "button_row", title = "Add Calendar", end_icon_name = "chevron_right" },
      { kind = "button_row", title = "Delete Event", variant = "destructive" },
      { kind = "button_row", title = "Search", variant = "suggested" } } },
  }
end)

local buttons = page("buttons", "smart_button", "Buttons", "Button helper widgets", function(w)
  local function b(spec) spec.width = spec.width or 136 return widgets.button(spec) end
  local MENU = { { label = "Open in New Window" }, { label = "Open Recent…" } }
  local function splits(flat)
    local v = flat and "flat" or nil
    return ui.Row { gap = 12, align = "center",
      (composites.split_button { id = flat and "gallery-split-flat" or "gallery-split-icon", icon = "folder_open",
        variant = v, items = MENU, accessible_name = "Open" }),
      (composites.split_button { label = "Open", variant = v, items = MENU }),
      (composites.split_button { variant = v, items = MENU, child = widgets.button_content { icon_name = "folder_open",
        label = "Open" } }) }
  end
  return {
    ui.Column { gap = 12, align = "center", width = w, splits(false), splits(true) },
    captioned("Styles", flow(w, {
      b { label = "Regular" }, b { label = "Flat", variant = "flat" }, b { label = "Suggested", variant = "suggested" },
      b { label = "Destructive", variant = "destructive" }, b { label = "Opaque", variant = "opaque",
        color = tokens.color("success_bg") },
    }), w),
    captioned("Shapes", flow(w, {
      b { label = "Pill", variant = "pill", width = 140, height = 44 },
      b { icon = "add", variant = "circular", accessible_name = "Add", width = 34 },
      b { icon = "edit", variant = "flat circular", accessible_name = "Edit", width = 34 },
      b { label = "Loading", loading = function() return current_page:get() == "buttons" end },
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
      b { width = 200, accessible_name = "A label that is long enough to shrink",
        child = widgets.button_content { icon_name = "document_scanner",
          label = "A label that is long enough to shrink", can_shrink = true, width = 168 } },
    }), w),
  }
end)

local toggles = page("toggles", "toggle_on", "Toggle Groups", "A group of toggle buttons", function(w)
  local function icons(list)
    local out = {}
    for i, name in ipairs(list) do out[i] = widgets.toggle { name = name, icon_name = name, tooltip = name } end
    return out
  end
  local function group(id, toggles, extra)
    local spec = { id = id, toggles = toggles, active = 1 }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return (widgets.toggle_group(spec))
  end
  return {
    { rows = {
      { kind = "action_row", title = "Group with Labels", suffix = group("gallery-toggle-labels", {
        widgets.toggle { name = "24", label = "24-hour" }, widgets.toggle { name = "12", label = "AM / PM" } }) },
      { kind = "action_row", title = "Group with Icons",
        suffix = group("gallery-toggle-icons", icons { "grid_view", "view_list", "view_column" }) },
      { kind = "action_row", title = "Flat Group", suffix = group("gallery-toggle-flat",
        icons { "format_align_left", "format_align_center", "format_align_right", "format_align_justify" },
        { variant = "flat" }) },
      { kind = "action_row", title = "Round Group", suffix = group("gallery-toggle-round",
        icons { "photo_camera", "videocam" }, { variant = "round" }) } } },
    { title = "Sizing", rows = {
      { kind = "action_row", title = "Homogeneous", suffix = group("gallery-toggle-homogeneous", {
        widgets.toggle { name = "day", label = "Day" }, widgets.toggle { name = "week", label = "Week" },
        widgets.toggle { name = "month", label = "Month" } }, { homogeneous = true, active = 2 }) },
      { kind = "action_row", title = "Disabled Toggle", suffix = group("gallery-toggle-natural", {
        widgets.toggle { name = "on", label = "On" }, widgets.toggle { name = "off", label = "Off", enabled = false } }) } } },
  }
end)

local view_switcher = page("view_switcher", "view_week", "View Switcher",
  "Widgets to switch the window's view", function(w)
  local VIEWS = { { label = "World", icon = "public" }, { label = "Alarms", icon = "alarm", badge = 3 },
    { label = "Stopwatch", icon = "timer" }, { label = "Timer", icon = "hourglass" } }
  local current = morf.signal("gallery.view", 1)
  local function bound(spec)
    spec.items, spec.current = VIEWS, function() return current:get() end
    spec.on_current_changed = function(i) current:set(i) end
    return spec
  end
  local open = demo_dialog("gallery-view-demo", "View Switcher", 640, 460, function(W, H)
    local bar_h = 54
    local bar = widgets.view_switcher_bar(bound { id = "gallery-view-bar", width = W, height = bar_h,
      item_width = math.floor(W / #VIEWS), item_height = bar_h, reveal = true })
    bar.y = H - bar_h
    local body = ui.Item { width = W, height = H,
      ui.Item { width = W, height = H - bar_h,
        ui.Column { anchors = { center_in = true }, gap = 18, align = "center",
          widgets.label { variant = "title_1", text = function() return VIEWS[current:get()].label end },
          widgets.inline_view_switcher(bound { id = "gallery-view-inline", item_width = 132 }),
          (widgets.inline_view_switcher(bound { id = "gallery-view-inline-round", variant = "round", item_width = 132 })) } },
      bar }
    return body, { title_widget = widgets.view_switcher(bound { id = "gallery-view-wide", item_width = 112,
      policy = "wide" }), centering_policy = "strict" }
  end)
  return { flow(w, { run("gallery-open-view-switcher", "Run the Demo", open) }) }
end)

local CONTACTS = { "Owen Franco", "Charlotte Lawrence", "Aiko Tanaka", "Mateo Ruiz", "Nadia Petrova",
  "Kwame Mensah", "Ingrid Larsen", "Priya Raman", "Tomás Oliveira", "Lena Hoffmann", "Yusuf Demir", "Sofia Rossi" }

-- AdwAvatar at the size the spin row gives, from the rows under it, over a
-- list of contacts.
local function avatar(width, height)
  local st = morf.state { name = "Rachid Galinier", initials = true, size = 128, file = "" }
  local holder = ui.Item { width = function() return st.size end, height = function() return st.size end }
  local shown, built
  local function build(size)
    if shown then ui.destroy(shown, true) end
    built = size
    shown = widgets.avatar { id = "gallery-avatar-image", size = size, text = function() return st.name end,
      show_initials = function() return st.initials end, custom_image = function() return st.file end }
    ui.reparent(shown, holder)
  end
  build(st.size)
  morf.effect("gallery.avatar.size." .. tostring(holder), function()
    if st.size ~= built then morf.time.timer(1, function() if st.size ~= built then build(st.size) end end, false) end
  end, { owner = holder })
  local picker
  local function choose()
    if not picker then
      local chooser = composites.file_chooser { id = "gallery-avatar-chooser", width = 640, height = 440,
        mode = "open", path = "~", filters = { { name = "Images", patterns = { "png", "jpg", "jpeg", "webp", "svg" } } },
        on_accepted = function(path) st.file = path picker.close() end,
        on_cancelled = function() picker.close() end }
      picker = widgets.dialog { id = "gallery-avatar-file", root = window_root, width = 640, height = 440,
        content = chooser }
    end
    picker.open()
  end
  local function base(path) return path:match("[^/]+$") or path end
  local file_button = widgets.button { id = "gallery-avatar-file-button", height = 34, on_clicked = choose,
    accessible_name = "Choose a picture",
    child = widgets.button_content { icon_name = "folder_open",
      label = function() return st.file == "" and "(None)" or base(st.file) end } }
  local clear = widgets.button { id = "gallery-avatar-file-clear", icon = "delete", variant = "flat circular",
    accessible_name = "Remove the picture", enabled = function() return st.file ~= "" end,
    on_clicked = function() st.file = "" end }
  return page("avatar", { paintable = function() return holder end }, "Avatar",
    "A user avatar with generated fallback", function(w)
    local people = { variant = "boxed_list", width = w }
    local name_w = type(w) == "function" and function() return math.max(1, w() - 76) end or (w - 76)
    for _, who in ipairs(CONTACTS) do
      people[#people + 1] = ui.Item { width = w, height = 68,
        widgets.avatar { x = 12, y = 14, size = 40, text = who },
        widgets.label { x = 64, width = name_w, text = who, elide = "right", anchors = { vertical_center = true } } }
    end
    return {
      { rows = {
        { kind = "entry_row", id = "gallery-avatar-name", title = "Text", text = st.name,
          on_changed = function(t) st.name = t end },
        { kind = "switch_row", id = "gallery-avatar-initials", title = "Show Initials",
          active = function() return st.initials end, on_toggled = function(on) st.initials = on end },
        { kind = "action_row", title = "File", suffix = { file_button, clear } },
        { kind = "spin_row", id = "gallery-avatar-size", title = "Size", value = st.size, from = 24, to = 320,
          step = 8, on_changed = function(v) st.size = math.floor(v) end } } },
      widgets.box(people),
    }
  end)(width, height)
end

local spinner = page("spinner", { variant = "spinner", paintable = function()
  return widgets.spinner_paintable { id = "gallery-spinner-paintable", size = 64,
    active = function() return current_page:get() == "spinner" end }
end }, "Spinner", "A modern spinner widget", function() return {} end)

-- The page itself clamped by the rows on it (AdwClamp's own settings);
-- the group is built again at each new width.
local function clamp(width, height)
  local adaptive = require("lib.kit.archetypes.adaptive")
  local UNITS = adaptive.length_units
  local st = morf.state { max = 400, threshold = 300, unit = 3 }
  local limits = { maximum_size = function() return st.max end,
    tightening_threshold = function() return st.threshold end, unit = function() return UNITS[st.unit] end }
  local function room() return math.max(1, val(width) - 24) end
  local function inner() return math.max(1, math.floor(adaptive.clamp_size(limits, room()))) end
  local group = composites.preferences_group { width = inner, rows = {
    { kind = "spin_row", id = "gallery-clamp-max", title = "Maximum Width", value = st.max, from = 0, to = 10000,
      step = 10, on_changed = function(v) st.max = v end },
    { kind = "spin_row", id = "gallery-clamp-threshold", title = "Tightening Threshold", value = st.threshold,
      from = 0, to = 10000, step = 10, on_changed = function(v) st.threshold = v end },
    { kind = "combo_row", id = "gallery-clamp-unit", title = "Unit", items = UNITS, selected = st.unit,
      on_changed = function(i) st.unit = i end } } }
  local shown = ui.Item { id = "gallery-clamp-box", width = inner,
    height = function() return group.layout_height or 0 end, group }
  local function clamped_w() return math.min(val(width), inner() + 24) end
  return ui.Item { id = "gallery-clamp", width = width, height = height,
    ui.Item { x = function() return math.floor((val(width) - clamped_w()) / 2) end, width = clamped_w, height = height,
      widgets.status_page { width = clamped_w, height = height, icon_name = "fit_width", title = "Clamp",
        description = "This page is clamped to smoothly grow up to a maximum width", shown } } }
end

local WORDS = { "Lorem", "Ipsum", "Dolor", "Sit", "Amet", "Consectetur", "Adipiscing", "Elit", "Sed", "Do",
  "Eiusmod", "Tempor", "Incididunt", "Ut", "Labore", "Et", "Dolore", "Magna", "Aliqua" }

-- Tags in an AdwWrapBox: each closes itself, the last button adds one.
local function wrap_box(width, height)
  local tags, st = {}, morf.state { version = 0 }
  local serial = 0
  local function add(word)
    serial = serial + 1
    tags[#tags + 1] = { id = serial, word = word }
    st.version = st.version + 1
  end
  for i = 1, 10 do add(WORDS[i]) end
  return page("wrap_box", "wrap_text", "Wrap Box", "A box-like widget that can wrap into multiple lines",
    function(w)
    local box
    local function tag(item)
      local close = widgets.button { id = "gallery-wrap-close-" .. item.id, icon = "close", variant = "flat circular",
        width = 24, height = 24,
        accessible_name = "Remove " .. item.word,
        on_clicked = function()
          for i = 1, #tags do if tags[i].id == item.id then table.remove(tags, i) break end end
          st.version = st.version + 1
        end }
      local label = widgets.label { text = item.word }
      local row = ui.Row { x = 12, gap = 4, align = "center", anchors = { vertical_center = true }, label, close }
      return ui.Rect { height = 32,
        radius = function() local br = tokens.shape("button_radius") or 0 return br >= 9 and 16 or br end,
        color = function()
          if tokens.extra("halo") then return tokens.role("surface_side")() end
          return tokens.color("card_bg")()
        end,
        border_width = 1,
        border_color = function()
          if tokens.extra("halo") then return tokens.role("line_strong")() end
          return tokens.color("border")()
        end,
        width = function() return (row.layout_width or 0) + 16 end, row }
    end
    local plus = widgets.button { id = "gallery-wrap-add", icon = "add", variant = "circular", width = 32, height = 32,
      accessible_name = "Add a tag", on_clicked = function() add(WORDS[(serial % #WORDS) + 1]) end }
    local holder = ui.Item { width = w, height = function() return box and box.layout_height or 0 end }
    local shown
    local function rebuild_tags()
      local items = {}
      for i = 1, #tags do items[i] = tags[i] end
      ui.reparent(plus, holder)
      if shown then ui.destroy(shown, true) end
      local spec = { id = "gallery-wrap", child_spacing = 6, line_spacing = 6, width = w, justify = "none" }
      for _, item in ipairs(items) do spec[#spec + 1] = tag(item) end
      spec[#spec + 1] = plus
      shown = widgets.wrap_box(spec)
      box = shown
      ui.reparent(shown, holder)
    end
    rebuild_tags()
    local seen = st.version
    morf.effect("gallery.wrap.tags." .. tostring(holder), function()
      local v = st.version
      if v == seen then return end
      seen = v
      morf.time.timer(1, rebuild_tags, false)
    end, { owner = holder })
    return { holder }
  end, true)(width, height)
end

-- The style classes, in a dialog of their own as the demo opens them.
local function style_content(w)
  local type_rows = { variant = "boxed_list", width = w }
  for _, class in ipairs { "title_1", "title_2", "title_3", "title_4", "heading", "body", "caption_heading", "caption",
    "monospace" } do
    local name = class:gsub("_", " ")
    type_rows[#type_rows + 1] = ui.Item { width = w, height = class == "title_1" and 56 or 44,
      widgets.label { text = name:sub(1, 1):upper() .. name:sub(2), variant = class, x = 14, width = w - 170,
        elide = "right", anchors = { vertical_center = true } },
      widgets.label { text = "." .. class:gsub("_", "-"), variant = "caption dim", width = 140,
        horizontal_alignment = "right", anchors = { right = true, right_margin = 14, vertical_center = true } } }
  end
  local type_list = widgets.box(type_rows)
  local colors = require("kit").tokens.colors
  local swatches = {}
  for _, name in ipairs { "accent_bg", "destructive_bg", "success_bg", "warning_bg", "error_bg" } do
    swatches[#swatches + 1] = ui.Column { gap = 4, align = "center",
      ui.Rect { width = 72, height = 48, radius = tokens.shape("button_radius"), color = colors[name] },
      widgets.label { text = name:gsub("_bg", ""), variant = "caption" } }
  end
  return {
    captioned("Typography", type_list, w),
    captioned("Colours", flow(w, swatches), w),
    captioned("Surfaces", flow(w, { card(132, 80, "card"),
      widgets.box { variant = "view", width = 132, height = 80, radius = tokens.shape("card_radius"),
        border_width = 1, border_color = tokens.color("border"),
        widgets.label { text = "view", variant = "heading", anchors = { center_in = true } } },
      widgets.box { variant = "osd", width = 132, height = 80,
        widgets.label { text = "osd", variant = "heading", anchors = { center_in = true } } } }), w),
  }
end

local function styles(width, height)
  local open = demo_dialog("gallery-styles", "Style Classes", 480, 600, function(W, H)
    local col = { gap = 24, width = W - 48, align = "center" }
    for _, n in ipairs(style_content(W - 48)) do col[#col + 1] = n end
    local column = ui.Column(col)
    column.x, column.y = 24, 24
    local content = ui.Item { width = W, height = function() return (column.layout_height or 0) + 48 end, column }
    return (widgets.scrolled_window { width = W, height = H, clip = true, variant = "undershoot_top undershoot_bottom", content })
  end)
  return page("styles", "palette", "Style Classes", "Various widget styles available for use", function(w)
    return { flow(w, { run("gallery-open-styles", "Run the Demo", open) }) }
  end)(width, height)
end

-- A pill under a page's status page that opens what the page shows.

local alert_dialog = page("alert_dialog", "chat_info", "Alert Dialog", "Adaptive alert dialog", function(w)
  local alert
  local function open()
    if not alert then
      alert = widgets.alert_dialog { id = "gallery-alert", root = window_root, heading = "Save Changes?",
        body = "Open document contains unsaved changes. Changes which are not saved will be permanently lost.",
        responses = { { id = "cancel", label = "_Cancel" }, { id = "discard", label = "_Discard", appearance = "destructive" },
          { id = "save", label = "_Save", appearance = "suggested" } },
        default_response = "save", close_response = "cancel" }
    end
    alert.open()
  end
  return { flow(w, { run("gallery-open-alert", "Alert Dialog", open) }) }
end)

local dialogs = page("dialogs", "chat", "More Dialogs", "Adaptive dialogs, preferences and shortcuts.", function(w)
  local dialog, prefs, keys
  local function open_dialog()
    if not dialog then
      dialog = widgets.dialog { id = "gallery-dialog", root = window_root, title = "Dialog", width = 360,
        body = "A dialog floats over the window, or rises from the bottom as a sheet when the window is narrow.",
        buttons = { { label = "Close" } } }
    end
    dialog.open()
  end
  local named = morf.signal("gallery.renamed", "Untitled Document")
  local rename = demo_dialog("gallery-rename", "Rename", 360, 172, function(W, H, close)
    local entry, field = widgets.entry { id = "gallery-rename-entry", x = 12, y = 12, width = W - 24, height = 36,
      text = named:get(), activates_default = true }
    local function apply() if field.text ~= "" then named:set(field.text) end close() end
    local body = ui.Item { width = W, height = H, entry,
      ui.Item { y = 64, width = W, height = 46,
        (widgets.button { id = "gallery-rename-apply", label = "_Rename", use_underline = true, variant = "suggested pill",
          width = W - 24, x = 12, height = 44, on_clicked = apply }) } }
    return body, nil, { focus_widget = field, default_widget = apply }
  end)
  local function open_prefs()
    if not prefs then
      _, prefs = composites.preferences_dialog { id = "gallery-preferences", root = window_root,
        title = "Preferences", search_enabled = true, pages = {
          { name = "General", icon = "tune", description = "How the gallery looks and what it shows.",
            description_centered = true, groups = { { title = "Look", rows = {
            { kind = "switch_row", title = "Dark style" }, { kind = "combo_row", title = "Accent",
              items = { "Blue", "Teal", "Green", "Yellow", "Orange", "Red", "Pink", "Purple", "Slate" }, selected = 1,
              enable_search = true, search_match_mode = "prefix" } } },
            { title = "About", rows = { { kind = "action_row", title = "Version", subtitle = "morf 0.6.6",
              subtitle_selectable = true }, { kind = "action_row", title = "gallery@morf.dev", subtitle = "Contact",
              title_selectable = true } } },
            { title = "Fonts", description = "As the desktop sets them", rows = {
              { kind = "action_row", title = "Document", subtitle = function() return style_manager.document_font_name() end },
              { kind = "action_row", title = "Monospace", subtitle = function() return style_manager.monospace_font_name() end },
              { kind = "action_row", title = "System accent", subtitle = function()
                return style_manager.system_supports_accent_colors() and "Offered by the desktop" or "Not offered" end } } } } },
          { name = "Sound", icon = "volume_up", groups = { { title = "Output", rows = {
            { kind = "action_row", title = "Speakers" } } } } } } }
    end
    prefs.open()
  end
  local function open_keys()
    if not keys then
      _, keys = composites.shortcuts_dialog { id = "gallery-shortcuts", root = window_root,
        title = "Keyboard Shortcuts", groups = {
          { title = "General", shortcuts = { { keys = "Ctrl+Q", description = "Quit" },
            { keys = "Ctrl+?", description = "Keyboard shortcuts" } } },
          { title = "Tabs", shortcuts = { { keys = "Ctrl+T", description = "New tab" },
            { keys = "Ctrl+W", description = "Close tab" } } } } }
    end
    keys.open()
  end
  local btn_w = type(w) == "function" and function() return math.min(w(), 220) end or math.min(w, 220)
  return { ui.Column { gap = 12, align = "center", width = w,
    run("gallery-open-dialog", "Dialog", open_dialog, btn_w),
    ui.Column { gap = 4, align = "center", width = w,
      run("gallery-open-rename", "Rename Dialog", rename, btn_w),
      (widgets.label { id = "gallery-renamed", text = function() return named:get() end, variant = "dim",
        horizontal_alignment = "center", width = w }) },
    run("gallery-open-preferences", "Preferences Dialog", open_prefs, btn_w),
    run("gallery-open-shortcuts", "Shortcuts Dialog", open_keys, btn_w) } }
end)

local about = page("about", "info", "About Dialog", "An about dialog",
  function(w)
  local dialog
  local function open()
    if not dialog then
      _, dialog = composites.about_dialog { id = "gallery-about", root = window_root,
        app_name = "Adwaita Gallery", version = "1.0", icon = "palette", developer_name = "The morf authors",
        comments = "A tour of the libadwaita widgets in morf's widget kit.",
        developers = { "The morf authors" }, designers = { "GNOME Design Team" }, license_type = "mit_x11",
        copyright = "© 2026 The morf authors",
        other_apps = { { appid = "dev.morf.Notes", name = "Notes", summary = "Write things down" },
          { appid = "dev.morf.Clock", name = "Clock", summary = "Alarms and timers" } } }
    end
    dialog.open()
  end
  return { flow(w, { run("gallery-open-about", "Run Demo", open) }) }
end)

-- AdwBottomSheet: the page is the sheet's content, the bar at its foot
-- pulls the sheet up.
local bottom_sheet = function(width, height)
  local function H() return math.max(240, math.floor(val(height))) end
  local bar = ui.Item { width = width, height = 46,
    ui.Rect { anchors = { fill = true }, color = tokens.color("headerbar_bg") },
    ui.Rect { width = width, height = 1, color = tokens.color("border") },
    ui.Row { anchors = { center_in = true }, gap = 6, align = "center",
      widgets.image { icon = "expand_less", pixel_size = 18, color = tokens.color("window_fg", 0.65) },
      widgets.label { text = "Pull Up Here" } } }
  local handle
  local sheet = ui.Item { width = width, height = 246,
    widgets.image { icon = "expand_more", pixel_size = 192, color = tokens.color("window_fg", 0.55),
      anchors = { center_in = true } },
    widgets.button { id = "gallery-bottom-sheet-close", icon = "close", variant = "flat circular titlebutton",
      x = type(width) == "function" and function() return width() - 44 end or (width - 44),
      y = 8, width = 32, height = 32, accessible_name = "Close",
      on_clicked = function() handle.close() end } }
  local node
  node, handle = widgets.bottom_sheet { id = "gallery-bottom-sheet", width = width, height = H, sheet = sheet,
    bottom_bar = bar, bottom_bar_height = 46,
    content = widgets.status_page { width = width, height = function() return H() - 46 end, icon_name = "bottom_panel_open",
      title = "Bottom Sheet", description = "A bottom sheet with an optional bottom bar" } }
  return ui.Item { id = "gallery-bottom_sheet", width = width, height = H, node }
end

-- AdwMultiLayoutView: the same two children in a row when wide and a
-- column when narrow, by the toggle or the card's width.
local multi_layout_view = page("multi_layout_view", "dashboard", "Multi-Layout View",
  "A widget for switching between different layouts", function(w)
  local adaptive = require("lib.kit.archetypes.adaptive")
  local open = demo_dialog("gallery-mlv-demo", "Multi-Layout View", 640, 460, function(W, H)
    local which = morf.signal("gallery.mlv", "wide")
    local function pane(text, color)
      return ui.Rect { radius = tokens.shape("card_radius"), color = tokens.color(color, 0.18), border_width = 1,
        border_color = tokens.color(color, 0.5), widgets.label { text = text, variant = "heading", anchors = { center_in = true } } }
    end
    local IW, IH = W - 24, H - 24
    local view, mlv = adaptive.multi_layout_view { id = "gallery-mlv", width = IW, height = IH,
      layouts = {
        adaptive.layout("wide", function(slot)
          return ui.Row { gap = 12, slot("list", { width = 200, height = IH, fill = true }),
            slot("detail", { width = IW - 212, height = IH, fill = true }) }
        end),
        adaptive.layout("narrow", function(slot)
          return ui.Column { gap = 12, slot("detail", { width = IW, height = IH - 112, fill = true }),
            slot("list", { width = IW, height = 100, fill = true }) }
        end) },
      children = { list = pane("Sidebar", "accent_bg"), detail = pane("Content", "success_bg") },
      layout_name = which:get() }
    morf.effect("gallery.mlv", function() mlv.layout_name = which:get() end, { owner = view })
    view.x, view.y = 12, 12
    return ui.Item { width = W, height = H, view }, { title_widget = (widgets.toggle_group { id = "gallery-mlv-layout",
      homogeneous = true,
      toggles = { widgets.toggle { name = "wide", label = "Wide" }, widgets.toggle { name = "narrow", label = "Narrow" } },
      active_name = function() return which:get() end, on_active_changed = function(_, name) which:set(name) end }) }
  end)
  return { flow(w, { run("gallery-open-mlv", "Run the Demo", open) }) }
end)

-- AdwTimedAnimation and AdwSpringAnimation moving a ball across, as the
-- demo's page does.
local animations = function(width, height)
  local animation = require("lib.kit.animation")
  local col = type(width) == "function"
    and function() return math.max(1, math.min(400, width() - 24)) end
    or math.max(1, math.min(400, width - 24))
  local cfg = morf.state { kind = "timed", easing = 7, duration = 500, repeats = 1, reverse = false,
    alternate = false, damping = 1, mass = 1, stiffness = 100, clamp = false }
  local p = morf.signal("gallery.anim.p", 0)
  local track = ui.Rect { x = 4, y = 9,
    width = type(col) == "function" and function() return math.max(1, col() - 8) end or math.max(1, col - 8),
    height = 6,
    radius = math.min(3, tokens.shape("button_radius") or 0),
    color = tokens.color("window_fg", 0.14), border_width = 1, border_color = tokens.color("border") }
  local ball = ui.Rect { width = 24, height = 24, radius = 12, color = tokens.color("success_bg"), y = 0,
    x = function() return math.floor(p:get() * (val(col) - 24)) end }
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
      accessible_name = "Reset", enabled = function() return p:get() > 0 end,
      on_clicked = function() if running then running.reset() end p:set(0) end },
    widgets.button { id = "gallery-anim-play", variant = "circular suggested", width = 48, height = 48,
      icon = function() return playing() and "pause" or "play_arrow" end, accessible_name = "Play",
      on_clicked = function()
        if running and running.state() == "playing" then running.pause()
        elseif running and running.state() == "paused" then running.resume()
        else make().play() end
      end },
    widgets.button { id = "gallery-anim-skip", icon = "skip_next", variant = "flat circular", accessible_name = "Skip",
      on_clicked = function() (running or make()).skip() end } }
  local CURVES = { quad = "Quadratic", cubic = "Cubic", quart = "Quartic", quint = "Quintic", sine = "Sine",
    expo = "Exponential", circ = "Circular", elastic = "Elastic", back = "Back", bounce = "Bounce" }
  local names = {}
  for i, e in ipairs(easings) do
    local way, curve = e:match("^(ease_[%a_]-)_(%a+)$")
    if way and CURVES[curve] then
      names[i] = ("%s (%s)"):format(way:gsub("_", "-"):gsub("^e", "E"), CURVES[curve])
    else
      names[i] = (e:gsub("_", "-"):gsub("^%l", string.upper))
    end
  end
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
    { kind = "spin_row", title = "Stiffness", value = 100, from = 1, to = 1000, step = 1, page_step = 10, on_changed = num("stiffness") },
    { kind = "switch_row", title = "Clamp", active = false, on_toggled = function(on) cfg.clamp = on end } } }
  timed.visible = function() return cfg.kind == "timed" end
  spring.visible = function() return cfg.kind == "spring" end
  local kinds = widgets.toggle_group { id = "gallery-anim-kind", toggles = {
    widgets.toggle { name = "timed", label = "Timed" }, widgets.toggle { name = "spring", label = "Spring" } },
    active_name = function() return cfg.kind end, item_width = 120,
    on_active_changed = function(_, name) cfg.kind = name if running then running.reset() end p:set(0) end }
  return ui.Item { id = "gallery-animations", width = width, height = height,
    widgets.status_page { width = width, height = height, title = "Animations", description = "Simple transitions",
      paintable = ui.Item { width = col, height = 24, track, ball },
      ui.Column { gap = 24, align = "center", width = col, controls, kinds,
        ui.Item { width = col, height = function()
          return ((cfg.kind == "timed" and timed or spring).layout_height or 0)
        end, timed, spring } } } }
end

-- The sidebar's sections, as the demo has them, plus extended kit categories.
M.SECTIONS = { "", "Navigation", "Controls", "Display", "Dialogs", "Layout", "Miscellaneous",
  "Floating & Overlays", "Inputs & Data", "Canvases & Studio" }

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

local extra_ctx = {
  page = page,
  get_root = function() return window_root end,
  open_palette = function() if palette_opener then palette_opener() end end,
}
for _, mod in ipairs { "extra_pages", "studio_pages" } do
  for _, p in ipairs(require(mod).make(extra_ctx)) do
    M.PAGES[#M.PAGES + 1] = p
  end
end

return M
