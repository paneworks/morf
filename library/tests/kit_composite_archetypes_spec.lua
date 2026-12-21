-- The composites built on archetypes: each takes focus by Tab, answers
-- its keys (mirrored right to left where they run along a line), tells a
-- screen reader its role, and raises its change signal.
--
--     morf test --no-dbus library/tests/kit_composite_archetypes_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.adwaita").make { variant = "light" }
  local c = require("lib.kit.composites")
  local log = {}
  local function note(s) log[#log + 1] = s end
  local bound = morf.signal("spec.composites.bound", 2)
  local node, handle = BODY
  morf.ipc.focused = function() local n = morf.focus.get() return n and n.id or "none" end
  morf.ipc.call = function(method, ...) return handle[method](...) end
  morf.ipc.count = function(method) return #handle[method]() end
  morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
  morf.ipc.bind = function(v) bound:set(v) end
  return ui.Item { width = 700, height = 500, layout_direction = "DIR",
    ui.Item { x = 20, y = 20, width = 660, height = 460, node } }
]]

local function load(body, direction)
  local source = HOST:gsub("DIR", direction or "ltr")
  source = source:gsub("BODY", function() return body end)
  test.load { source = source, size = { 700, 500 } }
  test.settle(200)
  test.ipc("log")
end
local function row(query) return test.accessible(query)[1] end
local function key(name, modifiers) test.key(name, modifiers) test.settle(60) end

local RATING = [[c.rating { id = "stars", value = function() return bound:get() end,
  on_value_changed = function(v) note("rate:" .. v) end }]]

test.it("steps a rating by its arrows and sets it while bound", function()
  load(RATING)
  test.eq(row({ id = "stars" }).role, "slider")
  key("Tab")
  test.eq(test.ipc("focused"), "stars")
  key("Right")
  test.eq(test.ipc("call", "get_value"), 3)
  test.ipc("call", "set_value", 5) test.settle(50)
  test.eq(test.ipc("call", "get_value"), 5)
  test.ipc("bind", 1) test.settle(50)
  test.eq(test.ipc("call", "get_value"), 1)
  test.eq(test.ipc("log"), "rate:3,rate:5,rate:1")
end)

test.it("mirrors a rating's arrows right to left", function()
  load(RATING, "rtl")
  key("Tab") key("Right")
  test.eq(test.ipc("call", "get_value"), 1)
end)

local RANGE = [[c.range_slider { id = "rng", width = 240, low = 20, high = 80,
  on_value_changed = function(a, b) note("range:" .. a .. "-" .. b) end }]]

test.it("moves a range slider's handles by keys, Tab passing from low to high", function()
  load(RANGE)
  test.eq(row({ id = "rng" }).role, "slider")
  key("Tab") key("Right") key("Tab")
  test.eq(test.ipc("focused"), "rng")
  key("Left") key("Tab", { "shift" }) key("Left")
  test.eq(test.ipc("call", "get_low"), 20)
  test.eq(test.ipc("call", "get_high"), 79)
  test.eq(test.ipc("log"), "range:21-80,range:21-79,range:20-79")
end)

test.it("raises nothing while a rating and a range slider are made, bound or not", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local c = require("lib.kit.composites")
    local log = {}
    local function note(s) log[#log + 1] = s end
    local bound = morf.signal("spec.made.bound", 2)
    local stars = c.rating { id = "stars", value = function() return bound:get() end,
      on_value_changed = function(v) note("rate:" .. v) end }
    local fixed = c.rating { id = "fixed", y = 40, value = 4, on_value_changed = function(v) note("fixed:" .. v) end }
    local range = c.range_slider { id = "rng", y = 80, from = 0, to = 100, low = 30, high = 70,
      on_value_changed = function(a, b) note("range:" .. a .. "-" .. b) end }
    local follow = c.range_slider { id = "follow", y = 130, low = function() return bound:get() * 10 end, high = 90,
      on_value_changed = function(a, b) note("follow:" .. a .. "-" .. b) end }
    local made = table.concat(log, ",")
    morf.ipc.made = function() return made end
    morf.ipc.bind = function(v) bound:set(v) end
    morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
    return ui.Item { width = 400, height = 200, stars, fixed, range, follow }
  ]==], size = { 400, 200 } }
  test.settle(100)
  test.eq(test.ipc("made"), "")
  test.eq(test.ipc("log"), "")
  test.ipc("bind", 5) test.settle(50)
  test.eq(test.ipc("log"), "rate:5,follow:50-90")
end)

test.it("hands Tab from a range slider's high handle on to what follows it", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local c = require("lib.kit.composites")
    local w = require("lib.kit.widgets")
    local range = c.range_slider { id = "rng", from = 0, to = 100, low = 30, high = 70 }
    local after = w.button { id = "after", y = 60, label = "After" }
    morf.ipc.focused = function() local n = morf.focus.get() return n and n.id or "none" end
    return ui.Item { width = 400, height = 200, range, after }
  ]==], size = { 400, 200 } }
  test.settle(100)
  key("Tab")
  test.eq(test.ipc("focused"), "rng")
  key("Tab")
  test.eq(test.ipc("focused"), "rng", "on to the high handle")
  key("Tab")
  test.eq(test.ipc("focused"), "after")
  key("Tab", { "shift" })
  test.eq(test.ipc("focused"), "rng")
end)

test.it("mirrors a range slider's arrows right to left", function()
  load(RANGE, "rtl")
  key("Tab") key("Right")
  test.eq(test.ipc("call", "get_low"), 19)
end)

local STEPPER = [[c.stepper { id = "step", width = 340, current = 2, steps = { "One", "Two", "Three" },
  on_current_changed = function(i, name) note("step:" .. i .. ":" .. name) end }]]

test.it("walks a stepper's steps by the arrows as a tab list", function()
  load(STEPPER)
  test.eq(row({ id = "step" }).role, "tab_list")
  test.eq(#test.accessible { role = "tab" }, 3)
  key("Tab") key("Right")
  test.eq(test.ipc("call", "get_current"), 3)
  test.eq(test.ipc("log"), "step:3:Three")
  load(STEPPER, "rtl")
  key("Tab") key("Right")
  test.eq(test.ipc("call", "get_current"), 1)
end)

local ACCORDION = [[c.accordion { id = "acc", width = 260, expanded = 1,
  on_expanded_changed = function(i, open) note("acc:" .. i .. ":" .. tostring(open)) end, items = {
    { title = "First", content = ui.Rect { width = 100, height = 20 } },
    { title = "Second", content = ui.Rect { width = 100, height = 20 } } } }]]

test.it("opens an accordion's sections by keys, one at a time", function()
  load(ACCORDION)
  test.eq(row({ id = "acc-header-2" }).role, "button")
  test.eq(row({ id = "acc-header-2" }).expanded, false)
  test.eq(row({ id = "acc-header-1" }).expanded, true)
  key("Tab") key("Tab")
  test.eq(test.ipc("focused"), "acc-header-2")
  key("Right") test.settle(300)
  test.eq(test.ipc("call", "get_expanded", 2), true)
  test.eq(test.ipc("call", "get_expanded", 1), false)
  test.contains(test.ipc("log"), "acc:2:true")
  load(ACCORDION, "rtl")
  key("Tab") key("Tab") key("Left") test.settle(300)
  test.eq(test.ipc("call", "get_expanded", 2), true)
end)

test.it("toggles a chip by Space and removes a closable one by Delete", function()
  load([[c.chip { id = "chip", label = "Filter", on_selected_changed = function(on) note("chip:" .. tostring(on)) end }]])
  test.eq(row({ id = "chip" }).role, "toggle_button")
  key("Tab") key("space")
  test.eq(test.ipc("call", "get_selected"), true)
  test.eq(test.ipc("log"), "chip:true")
  load([[c.chip { id = "tag", label = "Lua", closable = true, selectable = false,
    on_removed = function() note("removed") end }]])
  test.eq(row({ id = "tag" }).role, "button")
  key("Tab") key("Delete")
  test.eq(test.ipc("log"), "removed")
end)

test.it("walks a menu bar's titles and opens one by Down", function()
  load([[c.menu_bar { id = "mbar", width = 240, menus = {
    { label = "File", items = { { label = "New" } } }, { label = "Edit", items = { { label = "Undo" } } } } }]])
  test.eq(#test.accessible { role = "menu_bar" }, 1)
  test.eq(#test.accessible { role = "menu_item" }, 2)
  key("Tab") key("End") key("Down") test.settle(200)
  test.eq(test.ipc("call", "get_open"), 2)
  test.truthy(test.find { text = "Undo", visible = true })
end)

test.it("takes a code's digits as a text field, masked as a password", function()
  load([[c.pin_input { id = "pin", length = 3, on_value_changed = function(v) note("pin:" .. v) end,
    on_completed = function(v) note("done:" .. v) end }]])
  test.eq(row({ id = "pin-input" }).role, "text_field")
  key("Tab") test.type("1a23") test.settle(60)
  test.eq(test.ipc("call", "get_value"), "123")
  test.eq(test.ipc("log"), "pin:1,pin:12,pin:123,done:123")
  load([[c.pin_input { id = "secret", length = 4, masked = true }]])
  test.eq(row({ id = "secret-input" }).role, "password_text")
end)

test.it("browses from a drop zone by Return", function()
  load([[c.drop_zone { id = "dz", width = 260, height = 110, on_browse = function(add) add("a.lua") end }]])
  test.eq(row({ id = "dz" }).role, "button")
  key("Tab") key("Return")
  test.eq(test.ipc("count", "get_files"), 1)
end)

test.it("opens a context menu by the Menu key and by Shift+F10", function()
  load([[c.context_menu { id = "ctx", width = 160, height = 60, items = { { label = "Inspect" } } }]])
  test.eq(row({ id = "ctx" }).role, "group")
  key("Tab") key("F10", { "shift" }) test.settle(200)
  test.eq(test.ipc("call", "is_open"), true)
  test.truthy(test.find { text = "Inspect", visible = true })
end)

test.it("walks a bar chart's bars and activates one", function()
  load([[c.bar_chart { id = "bars", width = 300, height = 160,
    data = { { label = "A", value = 10 }, { label = "B", value = 20 } },
    on_current_changed = function(i) note("bar:" .. i) end,
    on_activated = function(i, item) note("open:" .. item.label) end }]])
  test.eq(#test.accessible { role = "list_box" }, 1)
  test.eq(test.accessible({ role = "list_box_option" })[2].name, "B: 20")
  key("Tab") key("End") key("Return")
  test.contains(test.ipc("log"), "bar:2,open:B")
end)

test.it("reads a donut chart and a sparkline out", function()
  load([[c.donut_chart { id = "donut", width = 300, height = 140,
    data = { { label = "Used", value = 60 }, { label = "Free", value = 40 } } }]])
  test.eq(row({ id = "donut" }).role, "figure")
  test.contains(row({ id = "donut" }).description or "", "Used 60%")
  load([[c.sparkline { id = "spark", values = { 1, 4, 2 } }]])
  test.eq(row({ id = "spark" }).role, "image")
end)

test.it("presses a floating button by Return", function()
  load([[c.floating_button { id = "fab", icon = "add", on_clicked = function() note("fab") end }]])
  test.eq(row({ id = "fab" }).role, "button")
  key("Tab") key("Return")
  test.eq(test.ipc("log"), "fab")
end)

test.it("takes only a module with make(spec) as a composite", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    package.loaded["lib.kit.composites.shaped_as_function"] = function() return ui.Item {} end
    local c = require("lib.kit.composites")
    morf.ipc.check = function()
      local ok, err = pcall(function() return c.shaped_as_function end)
      return c.has("shaped_as_function"), ok, tostring(err), c.has("rating"), c.has("charts")
    end
    return ui.Item { width = 10, height = 10 }
  ]==], size = { 10, 10 } }
  local has, ok, err, rating, charts = test.ipc("check")
  test.falsy(has, "a function is no composite")
  test.falsy(ok)
  test.truthy(err:find("no make", 1, true), err)
  test.truthy(rating)
  test.falsy(charts, "a helper module is no composite")
end)

test.it("reads a calendar's, a file chooser's and a sidebar's choice by get_selected", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local c = require("lib.kit.composites")
    local cal_node, cal = c.calendar { id = "cal", width = 280 }
    local chooser_node, chooser = c.file_chooser { id = "open", y = 300, width = 640, height = 300, path = "/" }
    local side_node, side = c.sidebar { id = "side", x = 300, width = 200, height = 200,
      sections = { { title = "Places", items = { { key = "home", label = "Home" }, { key = "work", label = "Work" } } } } }
    morf.ipc.check = function()
      cal.select("2026-12-24")
      side.select("work")
      local old = cal.selected or chooser.selected or side.selected or side.selected_item
      return cal.get_selected(), chooser.get_selected(), side.get_selected(), side.get_selected_item().label, old == nil
    end
    return ui.Item { width = 700, height = 620, cal_node, chooser_node, side_node }
  ]==], size = { 700, 620 } }
  test.settle(100)
  local date, file, index, label, gone = test.ipc("check")
  test.eq(date, "2026-12-24")
  test.eq(file, "")
  test.eq(index, 2)
  test.eq(label, "Work")
  test.truthy(gone, "the short names are gone")
end)
