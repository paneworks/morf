-- The rows' further API: an action row's body, use_underline, an entry
-- row's input hints and emoji completion, a spin row's adjustment, a combo
-- row's factories, a group's bound model, a page's groups and banner, a
-- preferences dialog's pages, a toast overlay's child, a bottom sheet's
-- bar, a shortcuts section's items.
--
--     MORF_SPEC_FILTER=kit_rows_api_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local page = ui.Item { width = 900, height = 800 }
  local action = c.action_row { id = "act", title = "_Body row", use_underline = true, width = 400, y = 520,
    body = w.label { id = "act-body", text = "under the subtitle" } }
  local entry_node, entry = c.entry_row { id = "ent", title = "Name", width = 400, y = 60,
    input_hints = { "uppercase_chars" }, enable_emoji_completion = true, root = page }
  local spin_node, spin = c.spin_row { id = "spin", title = "Count", width = 400, y = 120,
    adjustment = { value = 5, lower = 0, upper = 10, step_increment = 1, page_increment = 5 } }
  local combo_node, combo = c.combo_row { id = "combo", title = "Fruit", width = 400, y = 180, root = page, selected = 1,
    items = { { label = "Apple", section = "Red" }, { label = "Cherry", section = "Red" }, { label = "Lime", section = "Green" } },
    factory = function(item) return w.label { id = "combo-face", text = "face:" .. item.label } end,
    header_factory = function(section) return w.label { text = "Section " .. section, x = 8 } end }
  local fruits = morf.signal("fruits", { "a", "b" })
  local group_node, group = c.preferences_group { id = "grp", title = "Bound", width = 400, y = 240 }
  group.bind_model(function() return fruits:get() end, function(name) return { kind = "action_row", title = "row " .. name } end)
  local toast_node, toasts = c.toast_overlay { id = "ov", width = 200, height = 100, x = 500, child = ui.Rect { id = "ov-child", width = 200, height = 100 } }
  local sheet_node, sheet = require("lib.kit.archetypes.dialog").bottom_sheet { id = "bs", width = 300, height = 300,
    x = 500, y = 300, content = ui.Rect { id = "bs-content", anchors = { fill = true } }, bottom_bar = w.label { text = "bar" },
    sheet = ui.Item { width = 300, height = 100 } }
  local sec_node, sec = c.shortcuts_section { id = "sec", title = "Keys", y = 640, items = { { title = "Save", accelerator = "Ctrl+S" } } }
  local prefs_node, prefs = c.preferences_dialog { id = "pd", root = page,
    pages = { { name = "general", title = "General", groups = { { title = "A", rows = { { kind = "action_row", title = "One" } } } } } } }
  ui.Item { width = 900, height = 800, page, action, entry_node, spin_node, combo_node, group_node, toast_node, sheet_node, sec_node }
  morf.ipc.type = function(s) entry.set_text("") end
  morf.ipc.entry = function() return entry.text() end
  morf.ipc.spin = function() local a = spin.get_adjustment() return a.value, a.lower, a.upper end
  morf.ipc.spin_range = function() spin.set_range(0, 3) return spin.get_value() end
  morf.ipc.combo = function(i) combo.set_selected(i) end
  morf.ipc.fruits = function() fruits:set({ "x", "y", "z" }) end
  morf.ipc.bar = function(on) sheet.set_reveal_bottom_bar(on) end
  morf.ipc.sec = function() sec.add { title = "Quit", accelerator = "Ctrl+Q" } return sec.get_n_items() end
  morf.ipc.prefs = function()
    prefs.add { name = "more", title = "More", groups = { { title = "B", rows = { { kind = "action_row", title = "Two" } } } } }
    prefs.open()
  end
  morf.ipc.prefs_page = function() prefs.set_visible_page_name("more") end
  morf.ipc.prefs_name = function() return prefs.get_visible_page_name() end
]]

local function load() test.load { source = HOST, size = { 900, 800 } } test.settle(100) end

test.it("an action row shows its body and its title without the mnemonic mark", function()
  load()
  test.truthy(test.find { text = "Body row" })
  local body = test.get("act-body")
  test.truthy(body.visible ~= false)
end)

test.it("an entry row's hints shape what is typed and :name offers emoji", function()
  load()
  local field = test.get("ent-entry")
  test.click(field.x + 60, field.y + field.height / 2) test.settle(30)
  test.type("ab") test.settle(50)
  test.eq(test.ipc("entry"), "AB")
  test.ipc("type") test.settle(30)
  test.type(":grin") test.settle(400)
  test.truthy(test.find { id = "ent-emoji-1" }, "an emoji is offered")
end)

test.it("a spin row follows its adjustment and range", function()
  load()
  local v, lo, hi = test.ipc("spin")
  test.eq(v, 5) test.eq(lo, 0) test.eq(hi, 10)
  test.eq(test.ipc("spin_range"), 3)
end)

test.it("a combo row draws the chosen item by its factory and heads its sections", function()
  load()
  test.truthy(test.find { text = "face:Apple" })
  test.ipc("combo", 3) test.settle(50)
  test.truthy(test.find { text = "face:Lime" })
  test.click("combo") test.settle(400)
  test.truthy(test.find { text = "Section Red" })
  test.truthy(test.find { text = "Section Green" })
end)

test.it("a group's bound rows follow the list", function()
  load()
  test.truthy(test.find { text = "row a" })
  test.ipc("fruits") test.settle(50)
  test.falsy(test.find { text = "row a" })
  test.truthy(test.find { text = "row z" })
end)

test.it("a toast overlay holds its child, a sheet hides its bar, a section takes items", function()
  load()
  test.truthy(test.get("ov-child"))
  local h = test.get("bs-content").height
  test.ipc("bar", false) test.settle(50)
  test.truthy(test.get("bs-content").height > h, "the content takes the bar's room")
  test.eq(test.ipc("sec"), 2)
  test.truthy(test.find { text = "Quit" })
end)

test.it("a preferences dialog takes a page and shows it by name", function()
  load()
  test.ipc("prefs") test.settle(500)
  test.truthy(test.find { text = "More" })
  test.ipc("prefs_page") test.settle(400)
  test.eq(test.ipc("prefs_name"), "more")
  test.truthy(test.find { text = "Two" })
end)
