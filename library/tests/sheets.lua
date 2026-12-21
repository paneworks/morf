-- The slot sheets (library/tests/skin_slot_sheets_spec.lua): one contract
-- section of a skin drawn whole, every archetype's slots built with sample
-- settings, each in a labelled cell of a grid at a fixed size. `SOURCE`
-- draws the section SHEET_SECTION names (widgets, windows or shell) in
-- package SHEET_SKIN and scheme SHEET_SCHEME.
local M = {}

--- Each section's sheet, in px: its width and height, its cells' and how
--- many fit across.
M.SIZE = {
  widgets = { width = 1280, height = 936, cell = { 160, 104 } },
  windows = { width = 960, height = 680, cell = { 320, 170 } },
  shell = { width = 1280, height = 900, cell = { 320, 180 } },
}

local ui = require("morf.ui")

-- A column, a row or a box of nodes, spaced.
local function column(list, gap) list.gap = gap or 8 return ui.Column(list) end
local function row(list, gap) list.gap = gap or 8 list.align = "center" return ui.Row(list) end
local function rows_of(labels, extra)
  local out = {}
  for i, label in ipairs(labels) do
    out[i] = { key = tostring(i), label = label }
    for k, v in pairs(extra and extra(i) or {}) do out[i][k] = v end
  end
  return out
end
local function card(w, text, width, height)
  return function() return w.box { variant = "card", width = width or 130, height = height or 60,
    w.label { text = text, anchors = { center_in = true } } } end
end
local VIEWS = { { label = "Music", icon = "music_note" }, { label = "Films", icon = "movie" } }

-- The widgets section: each widget of every archetype and each display
-- widget, `{ name, make(w), span }`.
local WIDGETS = {
  { "button", function(w)
    return column { w.button { label = "Button", width = 120 }, w.button { label = "Suggested", variant = "suggested",
      width = 120 } }
  end },
  { "pill, circular", function(w)
    return column { w.button { label = "Pill", variant = "pill", width = 120 },
      row { w.button { icon = "add", variant = "circular", accessible_name = "Add" },
        w.button { icon = "delete", variant = "destructive", accessible_name = "Delete" } } }
  end },
  { "toggle_button", function(w)
    return row { w.toggle_button { label = "Bold", checked = true, width = 72 },
      w.toggle_button { icon = "format_italic", variant = "flat", accessible_name = "Italic" } }
  end },
  { "check_button", function(w)
    return column({ w.check_button { label = "Check", checked = true }, w.check_button { label = "Partly", partial = true } }, 4)
  end },
  { "check_button, radio", function(w)
    return column({ w.check_button { label = "Radio", group = "sheet-radio", checked = true },
      w.check_button { label = "Other", group = "sheet-radio" } }, 4)
  end },
  { "switch", function(w)
    return row { w.switch { checked = true, accessible_name = "On" }, w.switch { accessible_name = "Off" } }
  end },
  { "link_button", function(w) return w.link_button { label = "Read the docs", uri = "https://gnome.org", width = 120, height = 30 } end },
  { "menu_item", function(w)
    return column({ w.menu_item { label = "Open", icon = "open_in_new", width = 140, height = 30 },
      w.menu_item { label = "Wrap", kind = "check", checked = true, width = 140, height = 30 } }, 0)
  end },
  { "tab_button", function(w) return w.tab_button { count = 3, accessible_name = "Tabs" } end },
  { "scale", function(w)
    return column { w.scale { width = 140, value = 0.4 }, w.scale { width = 140, from = 0, to = 4, step = 1, value = 2,
      marks = { 0, 2, 4 } } }
  end },
  { "spin_button", function(w) return w.spin_button { value = 12, from = 6, to = 72, width = 140, accessible_name = "Size" } end },
  { "scrollbar", function(w)
    return ui.Item { width = 140, height = 70,
      w.scrollbar { x = 0, y = 60, width = 120, height = 10, size = 0.4, value = 0.3 },
      w.scrollbar { x = 130, y = 0, width = 10, height = 56, orientation = "vertical", size = 0.3, value = 0.6 } }
  end },
  { "toggle_group", function(w) return w.toggle_group { items = { "Day", "Week" }, current = 2, item_width = 66 } end },
  { "view_switcher", function(w) return w.view_switcher { items = VIEWS, current = 1, item_width = 70 } end },
  { "inline_view_switcher", function(w) return w.inline_view_switcher { items = VIEWS, current = 2, item_width = 70 } end },
  { "view_switcher_bar", function(w) return w.view_switcher_bar { items = VIEWS, current = 1, item_width = 70 } end },
  { "stack_switcher", function(w) return w.stack_switcher { items = { "One", "Two" }, current = 1, item_width = 66 } end },
  { "view_switcher_sidebar", function(w) return w.view_switcher_sidebar { items = VIEWS, current = 2, item_width = 140 } end },
  { "carousel_indicator_dots", function(w)
    return w.carousel_indicator_dots { items = { "1", "2", "3", "4" }, current = 2 }
  end },
  { "carousel_indicator_lines", function(w)
    return w.carousel_indicator_lines { items = { "1", "2", "3", "4" }, current = 3 }
  end },
  { "entry", function(w) return (w.entry { width = 140, height = 36, text = "Ada" }) end },
  { "password_entry", function(w) return (w.password_entry { width = 140, height = 36, text = "hunter2" }) end },
  { "search_entry", function(w)
    return (w.search_entry { width = 140, height = 36, placeholder = "Search", icon = "search", inset = { 34, 0, 30, 0 } })
  end },
  { "text_view", function(w) return (w.text_view { width = 140, height = 70, inset = { 8, 6, 8, 6 }, text = "Two lines\nof text" }) end },
  { "editable_label", function(w)
    return (w.editable_label { width = 140, height = 34, text = "Holiday", icon = "edit", inset = { 10, 0, 30, 0 } })
  end },
  { "scrolled_window", function(w)
    local list = ui.Column { gap = 6, width = 120 }
    for i = 1, 6 do ui.reparent(w.label { text = "Line " .. i, width = 120 }, list) end
    return (w.scrolled_window { width = 140, height = 70, clip = true, variant = "undershoot_bottom", list })
  end },
  { "list_view", function(w)
    return (w.list_view { width = 140, height = 72, row_height = 24, current = 2, rows = rows_of { "Inbox", "Sent", "Drafts" } })
  end },
  { "list_box", function(w)
    return (w.list_box { width = 140, height = 72, row_height = 36, current = 1, variant = "boxed_list",
      rows = { { key = "a", label = "Wi-Fi", icon = "wifi" }, { key = "b", label = "Sound", icon = "volume_up" } } })
  end },
  { "grid_view", function(w)
    local icons = { "image", "music_note" }
    return (w.grid_view { width = 140, height = 72, cell_width = 70, cell_height = 70, current = 2,
      rows = rows_of({ "Pics", "Music" }, function(i) return { icon = icons[i] } end) })
  end },
  { "flow_box", function(w)
    return (w.flow_box { width = 300, height = 100, cell_width = 100, cell_height = 40, mode = "multi", selected = { 1, 3 },
      rows = rows_of { "Rust", "Lua", "Zig" } })
  end, { 2, 2 } },
  { "column_view", function(w)
    return (w.column_view { width = 300, height = 72, row_height = 22, current = 2,
      rows = { { key = "a", name = "scene", lines = 6210 }, { key = "b", name = "layout", lines = 4120 } },
      columns = { { key = "name", title = "Crate", width = 180, sortable = true },
        { key = "lines", title = "Lines", width = 120, align = "end" } } })
  end, { 2, 1 } },
  { "tree_expander", function(w)
    return (w.tree_expander { width = 140, height = 72, row_height = 24, current = 2, expanded = { "src" },
      tree = { { key = "src", label = "src", children = { { key = "main", label = "main.rs" } } } } })
  end },
  { "expander", function(w)
    return (w.expander { title = "Advanced", width = 140, expanded = true,
      content = ui.Column { x = 12, w.label { text = "Port 8080" } } })
  end },
  { "revealer", function(w)
    return (w.revealer { width = 140, expanded = true, content = card(w, "Revealed", 140, 50)() })
  end },
  { "paned", function(w)
    local function pane(text, tone)
      return ui.Rect { anchors = { fill = true }, color = require("lib.kit.tokens").color(tone),
        w.label { text = text, anchors = { center_in = true } } }
    end
    return (w.paned { width = 300, height = 70, position = 0.4, start_child = pane("Side", "sidebar_bg"),
      end_child = pane("Content", "view_bg") })
  end, { 2, 1 } },
  { "window_handle", function(w)
    return (w.window_handle { width = 140, height = 44, w.window_title { title = "Handle", subtitle = "drag" } })
  end },
  { "drag_source", function(w)
    return (w.drag_source { width = 140, height = 36, label = "report.pdf", icon = "description",
      payload = { ["text/plain"] = "report.pdf" } })
  end },
  { "drop_target", function(w) return (w.drop_target { width = 140, height = 70, keys = { "text/plain" }, label = "Drop here" }) end },
  { "navigation_view", function(w)
    local node, nav = w.navigation_view { width = 300, height = 72, chrome = true, current = "a",
      titles = { a = "Settings", b = "Sound" },
      pages = { a = function() return w.label { text = "Settings page" } end,
        b = function()
          return w.label { anchors = { horizontal_center = true, bottom = true, bottom_margin = 6 }, text = "Sound page" }
        end } }
    nav.push("b")
    return node
  end, { 2, 1 } },
  { "view_stack", function(w)
    return (w.view_stack { width = 140, height = 72, current = "a", order = { "a", "b" },
      pages = { a = card(w, "Albums", 140, 72), b = card(w, "Artists", 140, 72) } })
  end },
  { "stack", function(w)
    return (w.stack { width = 140, height = 72, current = "one", order = { "one", "two" },
      pages = { one = card(w, "One", 140, 72), two = card(w, "Two", 140, 72) } })
  end },
  { "carousel", function(w)
    return (w.carousel { width = 140, height = 72, pages = { card(w, "First", 140, 40)(), card(w, "Second", 140, 40)() } })
  end },
  { "tab_view", function(w)
    local pages, view = w.tab_view { width = 300, height = 40,
      tabs = { { title = "Notes", icon = "description", content = card(w, "Notes", 300, 40) },
        { title = "Todo", icon = "check_box", content = card(w, "Todo", 300, 40) } } }
    local bar = require("lib.kit.composites").tab_bar { view = view, width = 300 }
    pages.y = 36
    return ui.Item { width = 300, height = 76, bar, pages }
  end, { 2, 1 } },
  { "label", function(w)
    return column({ w.label { text = "Title 4", variant = "title_4" }, w.label { text = "Body text" },
      w.label { text = "Caption", variant = "caption" } }, 0)
  end },
  { "image", function(w) return row { w.image { icon = "folder", pixel_size = 40 }, w.image { width = 64, height = 44, radius = 8 } } end },
  { "avatar", function(w) return row { w.avatar { text = "Ada Lovelace", size = 48 }, w.avatar { text = "Grace Hopper", size = 32 } } end },
  { "spinner", function(w) return w.spinner { size = 32 } end },
  { "status_page", function(w)
    return w.status_page { width = 300, height = 176, icon_name = "search_off", title = "No results",
      description = "Try another search.", variant = "compact" }
  end, { 2, 2 } },
  { "progress_bar", function(w)
    return column({ w.progress_bar { width = 140, fraction = 0.45 },
      w.progress_bar { width = 140, fraction = 0.8, text = "Copying" } }, 12)
  end },
  { "level_bar", function(w)
    return column({ w.level_bar { width = 140, value = 0.7 },
      w.level_bar { width = 140, mode = "discrete", min_value = 0, max_value = 5, value = 2 } }, 12)
  end },
  { "separator", function(w)
    return ui.Item { width = 140, height = 60, w.label { text = "Above" }, w.separator { y = 28, width = 140 },
      w.label { y = 36, text = "Below" } }
  end },
  { "shortcut_label", function(w) return w.shortcut_label { accelerator = "Ctrl+Shift+T" } end },
  { "window_title", function(w) return w.window_title { title = "Documents", subtitle = "~/Projects" } end },
  { "button_content", function(w) return w.button_content { icon_name = "add", label = "New" } end },
  { "box", function(w)
    local function word(text) return w.label { text = text, anchors = { center_in = true } } end
    return row { w.box { variant = "card", width = 90, height = 64, word("card") },
      w.box { variant = "view", width = 90, height = 64, word("view") },
      w.box { variant = "osd", width = 90, height = 64, word("osd") } }
  end, { 2, 1 } },
  { "frame", function(w) return w.frame { label = "Network", width = 140, height = 64, w.label { text = "Connected", anchors = { center_in = true } } } end },
}

-- A window's live state, as the window's slots read it: framed, its
-- corners round by the skin's own radius.
local function window_state(width, height, extra)
  local r = require("lib.kit.tokens").shape("window_radius") or 0
  local t = { left = 16, top = 12, right = 16, bottom = 20, width = width - 32, height = height - 32,
    corners = { r, r, r, r }, activated = true }
  for k, v in pairs(extra or {}) do t[k] = v end
  return t
end

-- A slot of the skin's Window, built as a header bar builds one.
local function chrome(slot, t, settings)
  return require("lib.kit.skin").build("window", "Window", { slot }, t, settings or {}, nil, nil)[slot]
end

-- A title button: the Window's glyph in a press, as a header bar has one.
local function title_button(name, t)
  local icons = { minimize = "minimize", maximize = "crop_square", close = "close" }
  local child = chrome("title_button", t, { name = name })
  return require("lib.kit.archetypes.press").make("button", { width = 32, height = 32, child = child,
    icon = not child and icons[name] or nil, variant = "flat circular titlebutton", accessible_name = name })
end

-- A floating window: its shadow, ground, header bar with title buttons, frame.
local function window(w, width, height, extra)
  local t = window_state(width, height, extra)
  local header = chrome("header_bar", t)
  local bar = ui.Item { x = t.left, y = t.top, width = t.width, height = 40, header,
    ui.Row { anchors = { right = true, right_margin = 4, vertical_center = true }, gap = 2,
      title_button("minimize", t), title_button("maximize", t), title_button("close", t) },
    w.label { text = extra and extra.title or "Window", variant = "heading",
      anchors = { left = true, left_margin = 14, vertical_center = true } } }
  return ui.Item { width = width, height = height, chrome("shadow", t),
    ui.Rect { x = t.left, y = t.top, width = t.width, height = t.height, color = require("lib.kit.tokens").color("window_bg") },
    bar, chrome("frame", t) }
end

-- A popup's ground from the window's slot under sample content.
local function popup(slot, width, height, content)
  local t = { open = true, width = width, height = height }
  local ground = chrome(slot, t, { width = width, height = height })
  local holder = ui.Item { width = width, height = height }
  if ground then ui.reparent(ground, holder) end
  if content then
    content.z = 1
    ui.reparent(content, holder)
  end
  return holder
end

local WINDOWS = {
  { "window", function(w) return window(w, 300, 140) end },
  { "window, backdrop", function(w) return window(w, 300, 140, { activated = false, title = "Backdrop" }) end },
  { "window, maximized", function(w) return window(w, 300, 140, { maximized = true, title = "Maximized" }) end },
  { "title buttons", function()
    local t = window_state(200, 60)
    return row { title_button("minimize", t), title_button("maximize", t), title_button("close", t),
      title_button("maximize", window_state(200, 60, { maximized = true })) }
  end },
  { "header_bar", function(w)
    return (w.header_bar { width = 620, title = "Documents", subtitle = "~/Projects", controls = false,
      start = { w.button { icon = "add", variant = "flat", accessible_name = "New" } },
      ["end"] = { w.button { icon = "menu", variant = "flat", accessible_name = "Menu" } } })
  end, { 2, 1 } },
  { "dialog", function(w)
    return popup("dialog", 280, 124, column({ x = 16, y = 14, w.label { text = "Rename", variant = "heading" },
      w.label { text = "A new name for it." },
      row { w.button { label = "Cancel", width = 120 }, w.button { label = "Rename", variant = "suggested", width = 120 } } }, 8))
  end },
  { "popover", function(w)
    return popup("popover", 200, 80, w.label { x = 14, y = 14, width = 172, wrap = true,
      text = "A popover holds what a button offers." })
  end },
  { "menu", function(w)
    return popup("menu", 200, 104, column({ x = 6, y = 6, w.menu_item { label = "New window", icon = "open_in_new",
      width = 188, height = 30 }, w.menu_item { label = "Word wrap", kind = "check", checked = true, width = 188, height = 30 },
      w.menu_item { label = "Quit", icon = "logout", width = 188, height = 30 } }, 0))
  end },
  { "tooltip", function(w)
    return popup("tooltip", 160, 30, w.label { text = "What it does", anchors = { center_in = true },
      color = require("lib.kit.tokens").role("ink_inverse") })
  end },
  { "dropdown_list", function(w)
    return popup("dropdown_list", 180, 104, column({ x = 6, y = 6, w.menu_item { label = "Small", width = 168, height = 30 },
      w.menu_item { label = "Medium", kind = "check", checked = true, width = 168, height = 30 },
      w.menu_item { label = "Large", width = 168, height = 30 } }, 0))
  end },
}

local SHELL = {
  { "panel", function(w)
    return (w.panel { edge = "top", size = 32, width = 300, start = { w.label { text = "Activities" } },
      ["end"] = { w.label { text = "12:00" } } })
  end },
  { "app_dock", function(w)
    return (w.app_dock { edge = "bottom", magnify = 1, width = 300,
      items = { { name = "Files", icon = "folder", running = true, focused = true }, { name = "Web", icon = "public", running = true },
        { name = "Mail", icon = "mail" } } })
  end },
  { "taskbar", function(w)
    return (w.taskbar { edge = "bottom", width = 300,
      items = { { name = "Files", icon = "folder", running = true, focused = true }, { name = "Web", icon = "public" } } })
  end },
  { "launcher", function(w)
    return (w.launcher { width = 300, height = 150, rows = 2, query = "te",
      results = { { title = "Terminal", icon = "terminal" }, { title = "Text Editor", icon = "edit_note" } } })
  end },
  { "workspace_indicator", function(w) return (w.workspace_indicator { count = 4, current = 2, occupied = { 1, 3 } }) end },
  { "tray_icon", function(w) return (w.tray_icon { icon = "wifi", title = "Network", has_menu = true }) end },
  { "notification_card", function(w)
    return (w.notification_card { width = 300, summary = "Mail", body = "Three new messages", app = "Mail", icon = "mail",
      timeout = 0, actions = { { key = "open", label = "Open" } } })
  end },
  { "notification_center", function(w) return (w.notification_center { width = 300, height = 140 }) end },
  { "level_osd", function(w)
    local node, _, osd = w.level_osd { kind = "volume", timeout = 3600000 }
    osd.show("volume", 0.6, false)
    return node
  end },
  { "quick_tile", function(w) return (w.quick_tile { icon = "wifi", title = "Wi-Fi", subtitle = "Home", active = true, has_detail = true }) end },
  { "lock_form", function(w) return (w.lock_form { width = 300, height = 140, fingerprint = true }) end },
  { "auth_dialog", function(w) return (w.auth_dialog { width = 300, height = 140, message = "Authentication is required" }) end },
  { "greeter", function(w)
    return (w.greeter { width = 300, height = 140, users = { { name = "Ada" }, { name = "Grace" } }, sessions = { "GNOME" } })
  end },
  { "osk", function(w) return (w.osk { width = 620, height = 320 }) end, { 2, 2 } },
  { "window_switcher", function(w)
    local node, _, switcher = w.window_switcher { item_width = 72, item_height = 72,
      windows = { { title = "Files", icon = "folder" }, { title = "Web", icon = "public" }, { title = "Mail", icon = "mail" } } }
    switcher.open(1)
    return node
  end },
  { "wallpaper", function(w) return (w.wallpaper { width = 300, height = 140, fit = "fill", dim = 0.25 }) end },
}

M.SECTIONS = { widgets = WIDGETS, windows = WINDOWS, shell = SHELL }

--- The sheet as a configuration's source.
M.SOURCE = [==[
  local ui = require("morf.ui")
  local sheets = require("sheets")
  local function env(name) local v = morf.env(name) if v == false or v == "" then return nil end return v end
  local section = env("SHEET_SECTION") or "widgets"
  local size = sheets.SIZE[section]
  morf.surface.width, morf.surface.height = size.width, size.height
  package.loaded.kit = require("lib.kit.skin_package").make(env("SHEET_SKIN") or "base", {})
  local tokens = require("lib.kit.tokens")
  local w = require("lib.kit.widgets")
  local CW, CH = size.cell[1], size.cell[2]
  local COLUMNS = math.floor(size.width / CW)
  local root = ui.Rect { width = size.width, height = size.height, color = tokens.color("window_bg") }
  -- Each cell in the first place it fits, left to right, top down.
  local taken, last, problems = {}, 0, {}
  local function fits(col, line, span)
    for dx = 0, span[1] - 1 do
      for dy = 0, span[2] - 1 do
        if col + dx >= COLUMNS or taken[(line + dy) * COLUMNS + col + dx] then return false end
      end
    end
    return true
  end
  for _, entry in ipairs(sheets.SECTIONS[section]) do
    local span = entry[3] or { 1, 1 }
    local col, line = 0, 0
    while not fits(col, line, span) do
      col = col + 1
      if col >= COLUMNS then col, line = 0, line + 1 end
    end
    for dx = 0, span[1] - 1 do
      for dy = 0, span[2] - 1 do taken[(line + dy) * COLUMNS + col + dx] = true end
    end
    last = math.max(last, line + span[2])
    local cell = ui.Item { id = "sheet-cell-" .. entry[1], x = col * CW, y = line * CH, width = span[1] * CW,
      height = span[2] * CH, clip = true,
      w.label { x = 10, y = 4, width = span[1] * CW - 20, elide = "middle", text = entry[1], variant = "caption",
        color = tokens.role("ink_dim") } }
    local ok, node = pcall(entry[2], w)
    if not ok then problems[#problems + 1] = entry[1] .. ": " .. tostring(node) node = nil end
    if node then ui.reparent(ui.Item { x = 10, y = 24, width = span[1] * CW - 20, height = span[2] * CH - 30, node }, cell) end
    ui.reparent(cell, root)
  end
  morf.ipc.problems = function() return table.concat(problems, "\n") end
  morf.ipc.overflow = function() return last * CH > size.height and "the sheet runs past its height" or "" end
  -- The faces the sheet is drawn in: for each family stack the skin names,
  -- its first installed family, else its last (generic) name.
  morf.ipc.faces = function()
    local installed, stacks, seen, out = {}, {}, {}, {}
    for _, name in ipairs(morf.text.families()) do installed[name:lower()] = name end
    local theme = package.loaded.kit.theme
    stacks[1], stacks[2], stacks[3] = theme.font, theme.mono, theme.icon_font
    for _, face in pairs(tokens.all().type or {}) do
      local family = type(face) == "table" and face.family
      if type(family) == "function" then family = family() end
      if type(family) == "string" then stacks[#stacks + 1] = family end
    end
    for _, stack in ipairs(stacks) do
      local pick
      for name in stack:gmatch("[^,]+") do
        name = name:match("^%s*(.-)%s*$")
        pick = installed[name:lower()] or name
        if installed[name:lower()] then break end
      end
      if pick and not seen[pick] then seen[pick], out[#out + 1] = true, pick end
    end
    table.sort(out)
    return table.concat(out, ", ")
  end
]==]

return M
