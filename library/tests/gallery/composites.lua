-- Gallery samples for the composites: each as an application has it --
-- rows in their boxed list, choosers inline, a dialog behind the button
-- that opens it.
local ui = require("morf.ui")

local M = { span = { file_chooser = { 2, 2 }, color_chooser = { 1, 2 }, emoji_chooser = { 2, 2 },
  font_chooser = { 2, 2 }, preferences_page = { 2, 2 }, calendar = { 1, 2 }, sidebar = { 1, 2 },
  shortcuts_dialog = { 2, 2 }, media_controls = { 2, 1 }, tab_overview = { 2, 1 }, drawing_canvas = { 2, 2 },
  infinite_canvas = { 2, 2 }, kanban = { 2, 1 } } }

local function c() return require("lib.kit.composites") end

-- A row in a boxed list of its own, as a group holds it.
local function boxed(w, node) return w.box { variant = "boxed_list", width = 280, node } end

local function opener(w, label, open)
  local node
  node = w.button { label = label, width = 170, on_clicked = function() open(node) end }
  return node
end

function M.action_row(_, w)
  return ui.Column { gap = 12,
    boxed(w, (c().action_row { width = 280, title = "About", subtitle = "Version 0.6", icon = "info",
      on_activated = function() end })),
    boxed(w, (c().action_row { width = 280, title = "Model", subtitle = "ThinkPad X1", variant = "property" })) }
end
function M.preferences_row(_, w) return boxed(w, (c().preferences_row { width = 280, title = "Plain row" })) end
function M.switch_row(_, w) return boxed(w, (c().switch_row { width = 280, title = "Dark style", active = true })) end
function M.combo_row(_, w)
  return boxed(w, (c().combo_row { width = 280, title = "Scale", items = { "100%", "125%", "150%" }, selected = 2 }))
end
function M.entry_row(_, w) return boxed(w, (c().entry_row { width = 280, title = "Name", text = "Ada" })) end
function M.password_entry_row(_, w)
  return boxed(w, (c().password_entry_row { width = 280, title = "Password", text = "hunter2" }))
end
function M.spin_row(_, w)
  return boxed(w, (c().spin_row { width = 280, title = "Font size", value = 11, from = 6, to = 48 }))
end
function M.expander_row(_, w)
  return boxed(w, (c().expander_row { width = 280, title = "Proxy", subtitle = "Automatic", expanded = true,
    rows = { { kind = "action_row", title = "Host", subtitle = "proxy.local" } } }))
end
function M.button_row(_, w)
  return boxed(w, (c().button_row { width = 280, title = "Add account", start_icon = "add", on_activated = function() end }))
end
function M.preferences_group(_, w)
  return (c().preferences_group { width = 280, title = "Display", description = "How it looks",
    rows = { { kind = "switch_row", title = "Night light" }, { kind = "action_row", title = "Resolution", subtitle = "2560 × 1440" } } })
end
function M.preferences_page(_, w)
  return (c().preferences_page { width = 600, height = 480, groups = {
    { title = "Appearance", rows = { { kind = "switch_row", title = "Dark style", active = true },
      { kind = "combo_row", title = "Accent", items = { "Blue", "Teal", "Pink" }, selected = 1 } } },
    { title = "Behaviour", rows = { { kind = "spin_row", title = "Delay", value = 3, from = 0, to = 10 } } } } })
end
function M.preferences_dialog(_, w)
  local _, prefs = c().preferences_dialog { title = "Preferences", pages = {
    { name = "General", icon = "tune", groups = { { title = "Look", rows = { { kind = "switch_row", title = "Dark style" } } } } },
    { name = "Sound", icon = "volume_up", groups = { { title = "Output", rows = { { kind = "action_row", title = "Speakers" } } } } } } }
  return opener(w, "Preferences…", function() prefs.open() end)
end
function M.about_dialog(_, w)
  local _, about = c().about_dialog { app_name = "Morf", version = "0.6.0", comments = "A UI engine for shells and apps.",
    developers = { "Ada", "Linus" }, license = "MIT" }
  return opener(w, "About…", function() about.open() end)
end
function M.shortcuts_dialog(_, w)
  return (c().shortcuts_dialog { inline = true, width = 600, height = 480, groups = {
    { title = "General", shortcuts = { { keys = "Ctrl+Q", description = "Quit" }, { keys = "Ctrl+,", description = "Preferences" } } },
    { title = "Editing", shortcuts = { { keys = "Ctrl+Z", description = "Undo" }, { keys = "Ctrl+Shift+Z", description = "Redo" } } } } })
end
function M.shortcuts_section(_, w)
  return (c().shortcuts_section { width = 290, title = "Navigation", items = {
    { title = "Back", accelerator = "Alt+Left" }, { title = "Search", accelerator = "Ctrl+F|F3" } } })
end
function M.shortcuts_item(_, w)
  return (c().shortcuts_item { width = 290, title = "Save all", subtitle = "Every open file", accelerator = "Ctrl+K Ctrl+S" })
end
function M.calendar(_, w) return (c().calendar { width = 280, value = "2026-10-27" }) end
function M.color_chooser(_, w) return (c().color_chooser { width = 280, height = 460, value = "#3584e4" }) end
function M.drop_down(_, w)
  return ui.Column { gap = 12, (c().drop_down { width = 200, items = { "Small", "Medium", "Large" }, selected = 2 }),
    (c().drop_down { width = 200, items = { "Amsterdam", "Berlin", "Lisbon" }, search = true, selected = 1 }) }
end
function M.emoji_chooser(_, w) return (c().emoji_chooser { width = 560, height = 440 }) end
function M.file_chooser(_, w) return (c().file_chooser { width = 600, height = 480, root = "/", path = "/" }) end
function M.font_chooser(_, w)
  return (c().font_chooser { width = 560, height = 440, fonts = { "Adwaita Sans", "Cantarell", "Inter", "monospace" } })
end
function M.media_controls(_, w)
  return (c().media_controls { width = 560, playing = true, position = 83, length = 214, volume = 0.6,
    on_volume = function() end })
end
function M.menu_button(_, w)
  return (c().menu_button { label = "File", width = 140, items = { { label = "New" }, { label = "Open…" } } })
end
function M.split_button(_, w)
  return (c().split_button { label = "Save", width = 150, variant = "suggested", items = { { label = "Save As…" } } })
end
function M.search_bar(_, w) return (c().search_bar { width = 280, title = "Files", toggle = true, revealed = true }) end
function M.sidebar(_, w)
  return (c().sidebar { width = 240, height = 460, title = "Mail", sections = {
    { title = "Library", items = { { key = "inbox", label = "Inbox", icon = "inbox", badge = 4 },
      { key = "sent", label = "Sent", icon = "send" } } },
    { title = "Labels", items = { { key = "work", label = "Work", icon = "label" } } } } })
end
function M.banner(_, w)
  return (c().banner { width = 280, title = "You are offline", button_label = "Retry", button_style = "suggested",
    revealed = true })
end
function M.toast_overlay(_, w)
  local holder = ui.Item { width = 280, height = 220 }
  local _, toasts = c().toast_overlay { root = holder, width = 260 }
  ui.reparent(opener(w, "Copy", function() toasts.add_toast(w.toast { title = "Copied", button_label = "Undo" }) end),
    holder)
  return holder
end
function M.tab_bar(_, w)
  local pages, view = w.tab_view { width = 280, height = 160, tabs = { { title = "Notes" }, { title = "Todo" } },
    on_add = function(n) return { title = "Tab " .. n } end }
  pages.y = 40
  return ui.Item { width = 280, height = 200, (c().tab_bar { view = view, width = 280 }), pages }
end
function M.tab_overview(_, w)
  local pages, view = w.tab_view { width = 560, height = 200,
    tabs = { { title = "Notes", icon = "description" }, { title = "Todo", icon = "check_box" }, { title = "Mail", icon = "mail" } } }
  local overview, handle = c().tab_overview { view = view, width = 560, height = 200 }
  handle.open()
  return ui.Item { width = 560, height = 200, pages, overview }
end

function M.accordion(_, w)
  return (c().accordion { width = 280, expanded = 1, items = {
    { title = "General", icon = "settings", content = w.label { text = "Name and region" } },
    { title = "Privacy", icon = "lock", content = w.label { text = "Location and history" } } } })
end
function M.activity_timeline(_, w)
  return (c().activity_timeline { width = 280, items = {
    { title = "Deployed", time = "2 min ago", tone = "success" },
    { title = "Build started", time = "5 min ago" } } })
end
function M.badge(_, w)
  return ui.Row { gap = 16, align = "center",
    (c().badge { count = 12, child = w.button { icon = "mail", width = 36, height = 36 } }),
    (c().badge { text = "New", tone = "accent" }), (c().badge { dot = true, tone = "success" }) }
end
function M.bar_chart(_, w)
  return (c().bar_chart { width = 280, height = 200, data = { { label = "Mon", value = 12 },
    { label = "Tue", value = 18 }, { label = "Wed", value = 9 } } })
end
function M.breadcrumb(_, w) return (c().breadcrumb { items = { "Home", "Music", "Albums" } }) end
function M.chip(_, w)
  return ui.Column { gap = 10, (c().chip { label = "Filter", selected = true }),
    (c().chip { label = "Lua", icon = "code", closable = true, selectable = false }) }
end
function M.code_view(_, w) return (c().code_view { width = 280, language = "Lua", code = "local x = 1\nreturn x + 1" }) end
function M.command_palette(_, w)
  local _, palette = c().command_palette { commands = { { title = "Open File", shortcut = "Ctrl+O" } } }
  return opener(w, "Commands…", function() palette.open() end)
end
function M.context_menu(_, w)
  return (c().context_menu { width = 240, height = 100, items = { { label = "Copy" }, { label = "Paste" } },
    child = w.label { anchors = { center_in = true }, text = "Right-click here" } })
end
function M.donut_chart(_, w)
  return (c().donut_chart { width = 280, height = 140, ring_size = 90, center_label = "Disk",
    data = { { label = "Used", value = 60 }, { label = "Free", value = 40 } } })
end
function M.drawing_canvas(_, w) return (c().drawing_canvas { width = 600, height = 460 }) end
function M.drop_zone(_, w) return (c().drop_zone { width = 280, height = 154 }) end
function M.floating_button(_, w)
  return ui.Row { gap = 12, align = "center", (c().floating_button { icon = "add" }),
    (c().floating_button { icon = "edit", label = "Compose", size = "small" }) }
end
function M.floating_toolbar(_, w)
  return (c().floating_toolbar { pill = true, items = { { icon = "brush" }, "separator", { icon = "share" } } })
end
function M.infinite_canvas(_, w) return (c().infinite_canvas { width = 600, height = 460 }) end
function M.info_bar(_, w)
  return (c().info_bar { width = 280, tone = "success", title = "Saved", description = "All changes kept.",
    closable = true })
end
function M.kanban(_, w)
  return (c().kanban { width = 600, height = 240, columns = {
    { id = "todo", title = "Todo", cards = { { id = "c1", title = "Ship it" } } },
    { id = "done", title = "Done", cards = {} } } })
end
function M.menu_bar(_, w)
  return (c().menu_bar { width = 280, menus = { { label = "File", items = { { label = "New" } } },
    { label = "Edit", items = { { label = "Undo" } } } } })
end
function M.overlay(_, w)
  return (c().overlay { width = 280, height = 160,
    child = w.label { anchors = { center_in = true }, text = "Content" },
    overlays = { { node = w.label { text = "Top" }, align = "top_center", margin = 8 } } })
end
function M.pagination(_, w) return (c().pagination { total = 5, page = 2 }) end
function M.pin_input(_, w) return (c().pin_input { length = 4, value = "12" }) end
function M.progress_ring(_, w) return (c().progress_ring { size = 68, value = 0.75 }) end
function M.range_slider(_, w) return (c().range_slider { width = 280, low = 20, high = 80 }) end
function M.rating(_, w) return (c().rating { value = 3 }) end
function M.side_sheet(_, w)
  local holder = ui.Item { width = 280, height = 220 }
  local _, sheet = c().side_sheet { root = holder, width = 200, title = "Details", content = w.label { text = "Body" } }
  ui.reparent(opener(w, "Details…", function() sheet.open() end), holder)
  return holder
end
function M.skeleton(_, w) return (c().skeleton { kind = "card", width = 280, height = 100 }) end
function M.sparkline(_, w) return (c().sparkline { width = 200, height = 48, values = { 2, 5, 3, 8, 6 } }) end
function M.stepper(_, w) return (c().stepper { width = 300, current = 2, steps = { "Account", "Profile", "Done" } }) end
function M.tag_input(_, w) return (c().tag_input { width = 280, tags = { "lua", "ui" } }) end
function M.time_picker(_, w) return (c().time_picker { hour = 9, minute = 30 }) end
function M.date_picker(_, w) return (c().date_picker { value = "2026-10-03" }) end

return M
