-- AdwSidebar's whole API (composites.sidebar): sections and items changed
-- in place, a section bound to a list, the filter swapped, an item's
-- right-click menu, prefix and suffix, item placing; AdwViewSwitcherSidebar
-- on a view stack with sections, following pages added and taken away;
-- AdwViewStack's add, remove and get_child_by_name, and its pages' sections.
--
--     MORF_SPEC_FILTER=kit_sidebar_api_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local nav = require("lib.kit.archetypes.navigation")
  local log = {}
  local function note(s) log[#log + 1] = s end
  local names = morf.signal("spec.names", { "Ann", "Bo" })
  local people = w.sidebar_section { title = "People", suffix = ui.Rect { id = "people-suffix", width = 16, height = 16 } }
  people.bind_model(function() return names:get() end, function(name) return w.sidebar_item { key = name, title = name } end)
  local places = w.sidebar_section { title = "Places", items = { w.sidebar_item { key = "home", title = "Home", icon_name = "home" },
    w.sidebar_item { key = "work", title = "Work", subtitle = "A long subtitle that wraps over two lines here", subtitle_lines = 2 } } }
  local side_node, side = c.sidebar { id = "side", width = 240, height = 420, toggle = false,
    prefix = ui.Rect { id = "side-prefix", width = 200, height = 20 }, suffix = ui.Rect { id = "side-suffix", width = 200, height = 20 },
    sections = { places, people },
    on_setup_menu = function(item) note("setup:" .. (item and item.title or "none")) end,
    menu_model = { { label = "Rename", on_clicked = function(item) note("rename:" .. item.title) end } } }
  local _, stack = w.view_stack { id = "stack", x = 300, width = 300, height = 200, pages = {
    a = nav.page { title = "Alpha", child = function() return ui.Item { width = 10, height = 10 } end },
    b = nav.page { title = "Beta", starts_section = true, section_title = "More", child = function() return ui.Item { width = 10, height = 10 } end } },
    order = { "a", "b" }, current = "a" }
  local vss_node, vss = w.view_switcher_sidebar { id = "vss", stack = stack, x = 300, y = 220, width = 240, height = 300 }
  ui.Item { width = 700, height = 560, side_node, (stack.node), vss_node }
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  morf.ipc.items = function()
    local out = {}
    for i, item in ipairs(side.items()) do out[i] = item.title .. "@" .. item.get_index() .. "/" .. item.get_section_index() end
    return table.concat(out, ",")
  end
  morf.ipc.names = function(list) names:set(list) end
  morf.ipc.add_section = function()
    local s = w.sidebar_section { title = "Extra", items = { w.sidebar_item { key = "x", title = "Xtra" } } }
    side.prepend(s)
  end
  morf.ipc.remove_places = function() side.remove(places) end
  morf.ipc.append_place = function() places.append(w.sidebar_item { key = "gym", title = "Gym" }) end
  morf.ipc.filter = function(on) side.set_filter(on and function(item) return item.title ~= "Home" end or nil) end
  morf.ipc.selected = function() return side.get_selected(), side.current() end
  morf.ipc.stack = function() return stack.t.current end
  morf.ipc.add_page = function()
    stack.add_titled_with_icon(function() return ui.Item { width = 10, height = 10 } end, "c", "Gamma", "star")
    return stack.get_child_by_name("c") ~= nil
  end
  morf.ipc.remove_page = function(name) return stack.remove(name) end
  morf.ipc.sections = function()
    local model = nav.stack_pages(stack)
    local a1, b1 = model.get_section(1)
    local a2, b2 = model.get_section(2)
    return a1 .. "-" .. b1 .. " " .. a2 .. "-" .. b2
  end
  morf.ipc.vss = function()
    local out = {}
    for _, s in ipairs(vss.get_sections()) do
      local items = {}
      for _, it in ipairs(s.items) do items[#items + 1] = it.title end
      out[#out + 1] = (s.title or "-") .. ":" .. table.concat(items, "/")
    end
    return table.concat(out, " ")
  end
]]

local function load() test.load { source = HOST, size = { 700, 560 } } test.settle(150) end

test.it("changes sections and items in place and places each item", function()
  load()
  test.eq(test.ipc("items"), "Home@1/1,Work@2/2,Ann@3/1,Bo@4/2")
  test.truthy(test.find("side-prefix")) test.truthy(test.find("side-suffix")) test.truthy(test.find("people-suffix"))
  test.ipc("names", { "Ann", "Bo", "Cy" }) test.settle(100)
  test.eq(test.ipc("items"), "Home@1/1,Work@2/2,Ann@3/1,Bo@4/2,Cy@5/3", "the bound list, again")
  test.ipc("append_place") test.settle(100)
  test.eq(test.ipc("items"), "Home@1/1,Work@2/2,Gym@3/3,Ann@4/1,Bo@5/2,Cy@6/3")
  test.ipc("add_section") test.settle(100)
  test.eq(test.ipc("items"):sub(1, 11), "Xtra@1/1,Ho")
  test.truthy(test.find("side-item-x"), "the new section drawn")
  test.ipc("filter", true) test.settle(100)
  test.falsy(test.ipc("items"):find("Home"), "filtered out")
  test.ipc("filter", false) test.ipc("remove_places") test.settle(100)
  test.eq(test.ipc("items"), "Xtra@1/1,Ann@2/1,Bo@3/2,Cy@4/3")
end)

test.it("opens an item's menu on a right press and still chooses on a left one", function()
  load()
  local item = test.get("side-item-work")
  test.click(item.x + 40, item.y + 10, { button = "right" }) test.settle(300)
  test.eq(test.ipc("log"), "setup:Work")
  test.click(test.get { text = "Rename" }) test.settle(300)
  test.eq(test.ipc("log"), "rename:Work setup:none")
  test.click(item.x + 40, item.y + 10) test.settle(100)
  local _, current = test.ipc("selected")
  test.eq(current, "work")
end)

test.it("a view switcher sidebar shows a stack's sections and follows its pages", function()
  load()
  test.eq(test.ipc("sections"), "1-2 2-3")
  test.eq(test.ipc("vss"), "-:Alpha More:Beta")
  test.click("vss-item-b") test.settle(100)
  test.eq(test.ipc("stack"), "b")
  test.truthy(test.ipc("add_page")) test.settle(150)
  test.eq(test.ipc("vss"), "-:Alpha More:Beta/Gamma")
  test.truthy(test.ipc("remove_page", "a")) test.settle(150)
  test.eq(test.ipc("vss"), "More:Beta/Gamma")
end)
