-- The members a strict audit of libadwaita found missing, each called:
-- a toggle's own setters, child and description, a combo row's model and
-- expression set again, a wrap box's settings and units, a tab page's
-- getters, a status page's and a bin's child, a carousel indicator and a
-- view switcher following a handle given later, a button's activate signal.
--
--     MORF_SPEC_FILTER=kit_api_strict_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local adaptive = require("lib.kit.archetypes.adaptive")
  local navigation = require("lib.kit.archetypes.navigation")
  local tabs = require("lib.kit.archetypes.tabs")
  local log = {}
  local function note(s) log[#log + 1] = s end

  local badge = ui.Rect { id = "toggle-child", width = 12, height = 12, radius = 6 }
  local plain = w.toggle { name = "plain", label = "_Plain", use_underline = true, description = "Plain text" }
  local group_node, _, group = w.toggle_group { id = "group", x = 10, y = 10, width = 240, height = 34,
    toggles = { plain, w.toggle { name = "dot", child = badge } } }

  local combo_node, combo = c.combo_row { id = "combo", y = 60, width = 360, title = "Fruit",
    model = { { name = "apple" }, { name = "pear" } }, expression = "name", selected = 1 }

  local a, b, d = ui.Rect { width = 50, height = 20 }, ui.Rect { width = 50, height = 20 }, ui.Rect { width = 50, height = 20 }
  local wrap_node, wrap = adaptive.wrap_box { y = 120, width = 120, child_spacing = 4, line_spacing = 4, a, b, d }

  local view_node, view = tabs.tab_view { y = 200, width = 300, height = 60,
    tabs = { { title = "A", content = ui.Item { id = "tab-a-content" } }, { title = "B" } } }

  local status = w.status_page { id = "status", x = 320, y = 10, width = 200, title = "Empty",
    child = ui.Rect { id = "status-child", width = 40, height = 20 } }
  local bin = w.bin { id = "bin", x = 320, y = 200, child = ui.Rect { id = "bin-child", width = 10, height = 10 } }

  local car_node, car = w.carousel { id = "car", x = 0, y = 280, width = 300, height = 100, indicator = false,
    pages = { ui.Item {}, ui.Item {}, ui.Item {} } }
  local dots_node, _, dots = w.carousel_indicator_dots { id = "dots", x = 0, y = 390 }

  local _, stack = w.view_stack { id = "stack", x = 320, y = 300, width = 200, height = 60, current = "one",
    pages = { one = navigation.page { title = "One", child = ui.Item {} },
      two = navigation.page { title = "Two", child = ui.Item {} } }, order = { "one", "two" } }
  local switch_node, _, switcher = w.view_switcher { id = "switcher", x = 320, y = 380 }

  local split_node, split = c.split_button { id = "split", x = 320, y = 430, width = 160, label = "Go",
    on_activate = function() note("activate") end, on_clicked = function() note("clicked") end,
    items = { { label = "More" } } }

  ui.Item { width = 600, height = 480, group_node, combo_node, wrap_node, view_node, status, bin, car_node,
    dots_node, switch_node, split_node }

  morf.ipc.toggle = function()
    local before = plain.get_label() .. "|" .. plain.label
    plain.set_description("Changed")
    plain.set_label("_Words")
    return before, plain.label, plain.get_description(), plain.get_use_underline(), plain.get_index()
  end
  morf.ipc.combo = function()
    local first = combo.get_selected_item().name
    combo.set_model({ { title = "kiwi" }, { title = "plum" } })
    combo.set_expression("title")
    combo.set_selected(2)
    return first, combo.get_selected_item().title, #combo.get_model(), combo.get_expression()
  end
  morf.ipc.wrap = function()
    local before = wrap.get_line_spacing()
    wrap.set_line_spacing_unit("pt")
    wrap.set_child_spacing(30)
    return before, wrap.get_line_spacing_unit(), wrap.get_child_spacing(), wrap_node.layout_height
  end
  morf.ipc.wrap_height = function() return wrap_node.layout_height end
  morf.ipc.tab = function()
    local p = view.get_nth_page(1)
    p.set_title("Renamed")
    p.set_thumbnail_xalign(0.25)
    p.set_indicator_tooltip("Mute")
    return p.get_title(), p.get_thumbnail_xalign(), p.get_indicator_tooltip(), p.get_selected(),
      p.get_parent() == nil, p.get_child() ~= nil
  end
  morf.ipc.carousel = function()
    local before = dots.get_carousel() == nil
    dots.set_carousel(car)
    return before, dots.get_carousel() == car
  end
  morf.ipc.carousel_current = function() return car.current() end
  morf.ipc.stack = function()
    local before = switcher.get_stack() == nil
    switcher.set_stack(stack)
    return before, switcher.get_stack() == stack
  end
  morf.ipc.shown = function() return stack.t.current end
  morf.ipc.activate = function() split.activate() return table.concat(log, ",") end
  morf.ipc.items = function()
    return navigation.stack_pages(stack).get_item_type(), c.shortcuts_section { title = "S" } and true
  end
]]

local function load() test.load { source = HOST, size = { 600, 480 } } test.settle(50) end

test.it("a toggle's label, description and underline are set again", function()
  load()
  local before, label, desc, under, index = test.ipc("toggle")
  test.eq(before, "_Plain|Plain") test.eq(label, "Words") test.eq(desc, "Changed")
  test.eq(under, true) test.eq(index, 1)
  test.settle(30)
  test.find("toggle-child")
end)

test.it("a combo row's model and expression change after it is made", function()
  load()
  local first, chosen, n, expr = test.ipc("combo")
  test.eq(first, "apple") test.eq(chosen, "plum") test.eq(n, 2) test.eq(expr, "title")
end)

test.it("a wrap box's settings set again lay it out again", function()
  load()
  local before, unit, spacing = test.ipc("wrap")
  test.eq(before, 4) test.eq(unit, "pt") test.eq(spacing, 30)
  test.settle(30)
  test.near(test.ipc("wrap_height"), 20 * 3 + 2 * 4 * 96 / 72, 0.01)
end)

test.it("a tab page's properties are read and set", function()
  load()
  local title, xalign, tip, selected, orphan, child = test.ipc("tab")
  test.eq(title, "Renamed") test.eq(xalign, 0.25) test.eq(tip, "Mute")
  test.eq(selected, true) test.eq(orphan, true) test.eq(child, true)
end)

test.it("a status page and a bin hold their child", function()
  load()
  test.find("status-child")
  test.find("bin-child")
end)

test.it("a carousel indicator follows a carousel given later", function()
  load()
  local before, after = test.ipc("carousel")
  test.eq(before, true) test.eq(after, true)
  test.settle(30)
  test.find("dots")
end)

test.it("a view switcher follows a stack given later", function()
  load()
  local before, after = test.ipc("stack")
  test.eq(before, true) test.eq(after, true)
  test.settle(30)
  test.eq(test.ipc("shown"), "one")
end)

test.it("activate is heard, and a stack's pages name their type", function()
  load()
  test.eq(test.ipc("activate"), "activate,clicked")
  local kind, made = test.ipc("items")
  test.eq(kind, "AdwViewStackPage") test.eq(made, true)
end)
