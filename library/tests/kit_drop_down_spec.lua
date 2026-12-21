-- A drop-down (lib.kit.composites.drop_down) whose list opens on a
-- surface of its own, from the shell's surface or a window, and in the
-- window when told to: a row pressed picks it, after a filter too, and
-- the keyboard goes back at once to what had it
-- before the list opened when the list closes by a pick, by Escape or
-- from the code, and stays with what was pressed when a press outside
-- closes it.
--
--     cargo test -p morf --test lua_specs  (MORF_SPEC_FILTER=kit_drop_down)

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local composites = require("lib.kit.composites")
  local widgets = require("lib.kit.widgets")
  require("lib.kit.archetypes.popup").surfaces = morf.env("POPUP_INLINE") ~= "1"
  local picked = {}
  local search, drop = composites.drop_down { id = "city", x = 20, y = 20, width = 220, search = true,
    items = { "Amsterdam", "Berlin", "Lisbon" }, on_selected_changed = function(i) picked[#picked + 1] = i end }
  local plain, menu = composites.drop_down { id = "size", x = 20, y = 300, width = 220,
    items = { "Small", "Medium", "Large" } }
  local other = widgets.entry { id = "other", x = 500, y = 20, width = 160, height = 34 }
  morf.ipc.open = function() return drop.is_open() end
  morf.ipc.menu_open = function() return menu.is_open() end
  morf.ipc.picked = function() return table.concat(picked, ",") end
  morf.ipc.close = function() drop.close() end
  local root = ui.Item { width = 800, height = 600, search, plain, other }
  if morf.env("WINDOW") ~= "1" then
    morf.surface.width, morf.surface.height = 800, 600
    return root
  end
  ui.Item { width = 10, height = 10 }
  require("lib.kit.app").window { title = "drops", width = 800, height = 600, build = function() return root end }
]]

local function load(env)
  test.load { source = HOST, size = { 800, 600 }, env = env }
  test.settle(100)
end

-- The node holding the keyboard, on no popup.
local function focused()
  for _, node in ipairs(test.nodes()) do
    if node.focused and node.surface_kind ~= "popup" then return node.id end
  end
end

-- A row of the open list by its text.
local function row(text)
  return test.get(function(node) return node.text == text and node.visible end)
end

-- Opens the searchable list from its field by Down.
local function open_search(env)
  load(env)
  test.click("city") test.settle(50)
  test.eq(focused(), "city")
  test.key("Down") test.settle(50)
  test.truthy(test.ipc("open"))
end

local WHERE = {
  { "on its own surface", {} },
  { "on its own surface from a window", { WINDOW = "1" } },
  { "in the window", { POPUP_INLINE = "1" } },
}

for _, where in ipairs(WHERE) do
  test.describe(where[1], function()
    test.it("a row pressed gives the keyboard back to the search field at once", function()
      open_search(where[2])
      test.click(row("Berlin")) test.settle(16)
      test.falsy(test.ipc("open"))
      test.eq(test.ipc("picked"), "2")
      test.eq(focused(), "city")
      test.key("Down") test.settle(50)
      test.truthy(test.ipc("open"), "Down did not open the list again")
    end)

    test.it("a row pressed after typing a filter picks that row", function()
      load(where[2])
      test.click("city") test.settle(50)
      test.type("li") test.settle(50)
      test.truthy(test.ipc("open"), "typing did not open the list")
      test.click(row("Lisbon")) test.settle(16)
      test.falsy(test.ipc("open"))
      test.eq(test.ipc("picked"), "3")
      test.eq(focused(), "city")
    end)

    test.it("Escape gives the keyboard back to the search field at once", function()
      open_search(where[2])
      test.key("Escape") test.settle(16)
      test.falsy(test.ipc("open"))
      test.eq(focused(), "city")
      test.key("Down") test.settle(50)
      test.truthy(test.ipc("open"), "Down did not open the list again")
    end)

    test.it("closed from the code, it gives the keyboard back to the search field", function()
      open_search(where[2])
      test.ipc("close") test.settle(16)
      test.falsy(test.ipc("open"))
      test.eq(focused(), "city")
    end)

    test.it("a press outside leaves the keyboard with what was pressed", function()
      open_search(where[2])
      test.click("other") test.settle(16)
      test.falsy(test.ipc("open"))
      test.eq(focused(), "other")
      test.advance(600) test.settle(50)
      test.eq(focused(), "other")
    end)

    test.it("a list opened by the keys and picked with the pointer gives its button the ring back", function()
      load(where[2])
      test.click("city") test.settle(50)
      for _ = 1, 4 do if focused() ~= "size" then test.key("Tab") test.settle(20) end end
      test.eq(focused(), "size")
      test.key("Return") test.settle(50)
      test.truthy(test.ipc("menu_open"))
      test.click("size-item-2") test.settle(16)
      test.falsy(test.ipc("menu_open"))
      test.eq(focused(), "size")
      test.advance(600) test.settle(50)
      test.eq(focused(), "size")
      test.truthy(test.get("size").visual_focus, "the focus ring did not come back")
    end)
  end)
end
