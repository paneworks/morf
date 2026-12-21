-- Rows by libadwaita's properties (lib.kit.composites.rows), against the
-- default skin: the action row's prefixes, suffixes, line limits and
-- activatable widget; the preferences row; the switch row; the combo row's
-- subtitle, label function and search; the spin row's typed value and
-- climbing step (range.rs); the entry row's apply button (text_field.rs);
-- the expander row's enable switch (disclosure.rs), prefixes and rows; the
-- preferences group's rows stacked or separate; the button row's icons.
--
--     MORF_SPEC_FILTER=kit_rows_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  morf.surface.width, morf.surface.height = 900, 900
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local log = {}
  local function note(s) log[#log + 1] = s end
  local col = ui.Column { x = 20, y = 20, width = 400, gap = 8 }
  local right = ui.Column { x = 460, y = 20, width = 400, gap = 8 }
  local function add(node, where) ui.reparent(node, where or col) return node end
  local handles = {}
  local function keep(name, node, handle) handles[name] = handle add(node) return node end
  keep("action", c.action_row { id = "action", width = 400, title = "Title", subtitle = "Sub",
    prefix = ui.Rect { id = "pre", width = 24, height = 24 }, suffix = ui.Rect { id = "suf", width = 30, height = 24 },
    activatable_widget = function() note("widget") end, on_activated = function() note("activated") end })
  keep("long", c.action_row { id = "long", width = 400, title = "Short",
    subtitle = "A subtitle long enough to wrap over more than one line in a row this narrow, and then some more",
    subtitle_lines = 0 })
  keep("plain", c.preferences_row { id = "plain", width = 400, title = "<b>Plain</b>", use_markup = true })
  keep("switch", c.switch_row { id = "sw", width = 400, title = "Switch", on_toggled = function(on) note("sw:" .. tostring(on)) end })
  keep("combo", c.combo_row { id = "combo", width = 400, title = "Combo", use_subtitle = true, selected = 2,
    items = { { name = "One" }, { name = "Two" }, { name = "Three" } }, label = function(item) return item.name end,
    on_changed = function(i, item) note("combo:" .. i .. ":" .. item.name) end })
  keep("spin", c.spin_row { id = "spin", width = 400, title = "Spin", from = 0, to = 100, step = 1, page_step = 10,
    climb_rate = 1, update_policy = "if_valid", numeric = true, on_changed = function(v) note(("spin:%g"):format(v)) end })
  keep("hours", c.spin_row { id = "hours", width = 400, title = "Hour", from = 0, to = 23, wrap = true,
    output = function(v) return ("%02d:00"):format(math.floor(v + 0.5)) end,
    input = function(s) return tonumber(s:match("^%s*(%d+)")) end,
    on_wrapped = function() note("wrapped") end, on_changed = function(v) note(("hours:%g"):format(v)) end })
  keep("sel", c.action_row { id = "sel", width = 400, title = "Copy me", title_selectable = true, subtitle = "Sub" })
  keep("prefix", c.combo_row { id = "fruit", width = 400, title = "Fruit", enable_search = true, search_match_mode = "prefix",
    items = { "Apple", "Pineapple", "Apricot" } })
  add(w.shortcut_label { id = "none", accelerator = "", disabled_text = "Disabled" }, right)
  handles.entry_node, handles.entry = c.entry_row { id = "entry", width = 400, title = "Name", text = "a",
    show_apply_button = true, on_apply = function(text) note("apply:" .. text) end }
  add(handles.entry_node, right)
  handles.exp_node, handles.exp = c.expander_row { id = "exp", width = 400, title = "Expander", show_enable_switch = true,
    prefix = ui.Rect { id = "exp-pre", width = 20, height = 20 }, expanded = true,
    rows = { { kind = "action_row", id = "child", title = "Child" } } }
  add(handles.exp_node, right)
  handles.group_node = c.preferences_group { id = "group", width = 400, title = "Group", description = "About it",
    separate_rows = true, rows = { { kind = "action_row", id = "g1", title = "One" }, { kind = "action_row", id = "g2", title = "Two" } } }
  add(handles.group_node, right)
  add(c.button_row { id = "brow", width = 400, title = "Add", start_icon = "add", end_icon = "chevron_right",
    on_activated = function() note("button_row") end }, right)
  handles.boxed_node, handles.boxed = c.preferences_group { id = "boxed", width = 400, title = "Boxed",
    rows = { { kind = "action_row", id = "b1", title = "One" }, { kind = "switch_row", id = "b2", title = "Two" } } }
  add(handles.boxed_node, right)
  morf.ipc.add_boxed = function() handles.boxed.add { kind = "action_row", id = "b3", title = "Three" } return true end
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  morf.ipc.call = function(name, method, ...) return handles[name][method](...) end
  morf.ipc.state = function(name, field) return handles[name].t[field] end
  return ui.Item { width = 900, height = 900, col, right }
]]

local function load() test.load { source = HOST, size = { 900, 900 } } test.settle(100) end
local function centre(id) local b = test.get(id) return b.x + b.width / 2, b.y + b.height / 2 end

test.it("an action row: prefixes before its titles, suffixes after, activation", function()
  load()
  local row, pre, suf = test.get("action"), test.get("pre"), test.get("suf")
  test.truthy(pre.x < row.x + 20, "the prefix at the start")
  test.truthy(suf.x + suf.width > row.x + row.width - 20, "the suffix at the end")
  test.contains(test.text_of(row), "Title")
  test.click(row.x + 200, row.y + 10) test.settle(50)
  test.eq(test.ipc("log"), "widget activated")
  test.ipc("call", "action", "set_subtitle", "Changed") test.settle(20)
  test.contains(test.text_of(row), "Changed")
  test.truthy(test.get("long").height > 64, "a subtitle with no line limit grows the row: " .. test.get("long").height)
end)

test.it("a preferences row and a switch row", function()
  load()
  test.truthy(test.find("plain"))
  test.eq(test.ipc("call", "plain", "title"), "<b>Plain</b>", "a markup title")
  local row = test.get("sw")
  test.click(row.x + 100, row.y + row.height / 2) test.settle(50)
  test.eq(test.ipc("log"), "sw:true")
  test.ipc("call", "switch", "set_active", false) test.settle(20)
  test.falsy(test.ipc("call", "switch", "get_active"))
end)

test.it("a combo row shows its choice as the subtitle, by its label function", function()
  load()
  test.contains(test.text_of(test.get("combo")), "Two")
  test.ipc("call", "combo", "set_selected", 3) test.settle(20)
  test.contains(test.text_of(test.get("combo")), "Three")
  test.eq(test.ipc("call", "combo", "get_selected"), 3)
end)

test.it("a spin row takes a typed value and refuses one out of range", function()
  load()
  local field = test.get("spin-value")
  test.click(field.x + 20, field.y + field.height / 2) test.settle(20)
  test.key("a", { "ctrl" }) test.type("42\n") test.settle(50)
  test.eq(test.ipc("log"), "spin:42")
  test.key("a", { "ctrl" }) test.type("400\n") test.settle(50)
  test.eq(test.ipc("log"), "", "if_valid refuses it")
end)

test.it("a spin row writes its value by output, reads typed text by input and says when it wraps", function()
  load()
  test.contains(test.text_of(test.get("hours")), "00:00")
  local field = test.get("hours-value")
  test.click(field.x + 50, field.y + field.height / 2) test.settle(20)
  test.key("a", { "ctrl" }) test.type("23:15\n") test.settle(50)
  test.eq(test.ipc("log"), "hours:23", "input reads the hour")
  test.contains(test.text_of(test.get("hours")), "23:00")
  test.click(field.x + field.width - 15, field.y + field.height / 2) test.settle(50)
  test.eq(test.ipc("log"), "hours:0 wrapped", "a step past the end goes round")
  test.key("a", { "ctrl" }) test.type("noon\n") test.settle(50)
  test.eq(test.ipc("log"), "", "input refuses what it cannot read")
end)

test.it("an entry row's apply button follows its text", function()
  load()
  test.falsy(test.find("entry-apply") and test.get("entry-apply").visible, "nothing to apply")
  local field = test.get("entry")
  test.click(field.x + 100, field.y + field.height / 2) test.settle(20)
  test.type("bc") test.settle(30)
  test.truthy(test.ipc("call", "entry", "can_apply"))
  local x, y = centre("entry-apply")
  test.click(x, y) test.settle(30)
  test.eq(test.ipc("log"), "apply:abc")
  test.falsy(test.ipc("call", "entry", "can_apply"))
end)

test.it("an expander row's switch shuts it and keeps it shut", function()
  load()
  test.truthy(test.ipc("state", "exp", "expanded"))
  test.truthy(test.find("child"))
  local pre = test.get("exp-pre")
  test.truthy(pre.x < test.get("exp").x + 30, "its prefix at the start")
  local x, y = centre("exp-switch")
  test.click(x, y) test.settle(300)
  test.falsy(test.ipc("state", "exp", "expanded"))
  test.falsy(test.ipc("state", "exp", "enable_expansion"))
  local row = test.get("exp")
  test.click(row.x + 150, row.y + 20) test.settle(300)
  test.falsy(test.ipc("state", "exp", "expanded"), "stays shut")
  test.click(x, y) test.settle(300)
  test.truthy(test.ipc("state", "exp", "expanded"), "on again, it opens")
end)

test.it("a group with separate rows, and a button row's icons", function()
  load()
  local one, two = test.get("g1"), test.get("g2")
  test.truthy(two.y - (one.y + one.height) >= 10, "a gap between separate rows")
  test.contains(test.text_of(test.get("group")), "About it")
  local x, y = centre("brow")
  test.click(x, y) test.settle(30)
  test.eq(test.ipc("log"), "button_row")
end)

test.it("a group's rows stack on its card, an added one under the last", function()
  load()
  local one, two = test.get("b1"), test.get("b2")
  test.truthy(two.y >= one.y + one.height, "the second row under the first")
  test.ipc("add_boxed") test.settle(50)
  local three = test.get("b3")
  test.truthy(three.y >= two.y + two.height, "an added row under the last")
end)

test.it("a selectable title, a combo row's prefix search and a shortcut label's disabled text", function()
  load()
  local title = test.find { element = "TextInput", text = "Copy me" }
  test.truthy(title, "the title is selectable text")
  local field = test.get("fruit-drop")
  test.click(field.x + 20, field.y + field.height / 2) test.settle(300)
  test.type("ap") test.settle(100)
  local list = test.text_of(test.get("fruit-drop-list"))
  test.contains(list, "Apple") test.contains(list, "Apricot")
  test.falsy(list:find("Pineapple", 1, true), "Pineapple only holds it")
  test.key("Escape") test.settle(300)
  test.contains(test.text_of(test.get("none")), "Disabled")
end)
