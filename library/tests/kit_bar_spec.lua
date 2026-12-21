-- A bar's parts on the shell archetypes: a panel whose sections the
-- configuration places itself (`placed = true`) in every shipped skin, and
-- a taskbar whose buttons are wider than square, named by the
-- configuration, each with its tooltip, a long press asking for its menu.
--
--     morf test --no-dbus library/tests/kit_bar_spec.lua

local test = morf.test

local SKINS = { "base", "adwaita", "material", "tsugumori", "pixel" }

local HOST = [[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local w = require("lib.kit.widgets")
  morf.surface.width, morf.surface.height = 800, 600
  local root = ui.Item { width = 800, height = 600 }
  local log, built = {}, {}
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  local wide = morf.signal("spec.wide", 120)
  morf.ipc.wide = function(n) wide:set(tonumber(n)) return "ok" end
  morf.ipc.skin = function(id)
    local kit, why = packages.try(id, { variant = "dark" })
    if not kit then return "refused: " .. tostring(why) end
    for _, node in ipairs(built) do ui.destroy(node, true) end
    built = {
      (w.panel { id = "bar", edge = "top", size = 40, exclusive = false, placed = true,
        start = { ui.Item { id = "first", x = 30, y = 4, width = 50, height = 20 } },
        center = { ui.Item { id = "middle", x = 300, y = 6, width = 80, height = 20 } },
        ["end"] = { ui.Item { id = "last", x = 600, y = 8, width = 40, height = 20 } } }),
      (w.taskbar { id = "tasks", x = 0, y = 200, edge = "top", magnify = 1, item_size = 32, spacing = 4,
        padding = 0, item_width = function() return wide:get() end,
        items = { { name = "One", address = "a" }, { name = "Two", address = "b" } },
        item_id = function(_, entry) return "task-" .. entry.address end,
        item_tooltip = function(_, entry) if entry.address == "b" then return "Second window" end end,
        tooltip_delay = 200,
        on_activated = function(i) log[#log + 1] = "activated:" .. i end,
        on_context = function(i) log[#log + 1] = "context:" .. i end }),
    }
    for _, node in ipairs(built) do ui.reparent(node, root) end
    return "ok"
  end
]]

local function load(skin)
  test.load { source = HOST, size = { 800, 600 } }
  test.settle(50)
  test.eq(test.ipc("skin", skin), "ok", skin)
  test.settle(100)
end

test.it("keeps each placed section's nodes where the configuration puts them, in every shipped skin", function()
  for _, skin in ipairs(SKINS) do
    load(skin)
    local content = test.get("bar-content")
    for id, at in pairs { first = { 30, 4 }, middle = { 300, 6 }, last = { 600, 8 } } do
      local node = test.get(id)
      test.eq({ node.x - content.x, node.y - content.y }, at, skin .. ": " .. id)
      test.eq(node.height, 20, skin .. ": " .. id)
    end
  end
end)

test.it("makes a taskbar's buttons as wide as asked, named as asked", function()
  load("base")
  local one, two = test.get("task-a"), test.get("task-b")
  test.eq({ one.width, one.height, two.width, two.height }, { 120, 32, 120, 32 })
  test.eq(two.x - one.x, 124)
  test.eq(test.get("tasks").width, 244)
  test.ipc("wide", 150) test.settle(100)
  one, two = test.get("task-a"), test.get("task-b")
  test.eq({ one.width, two.x - one.x }, { 150, 154 })
  test.eq(test.get("tasks").width, 304)
end)

test.it("activates a button on a press, and asks for its menu on a secondary or a long press", function()
  load("base")
  test.click("task-b") test.settle(50)
  test.eq(test.ipc("log"), "activated:2")
  test.click("task-b", { button = "right" }) test.settle(50)
  test.eq(test.ipc("log"), "context:2")
  local one = test.get("task-a")
  local x, y = one.x + one.width / 2, one.y + one.height / 2
  test.touch("down", 0, x, y) test.advance(800) test.touch("up", 0, x, y) test.settle(50)
  test.truthy(test.ipc("log"):find("context:1", 1, true), "a long press asks for the menu")
end)

test.it("shows a button's tooltip away from the taskbar's edge, and none where it gives none", function()
  load("base")
  local one, two = test.get("task-a"), test.get("task-b")
  test.move(two.x + two.width / 2, two.y + two.height / 2) test.advance(250) test.settle(100)
  local tip = test.find { text = "Second window", visible = true }
  test.truthy(tip, "the tooltip did not open")
  local at = tip
  for _, s in ipairs(test.surfaces()) do if s.kind == "popup" and s.label == tip.surface then at = s end end
  test.truthy(at.y + at.height / 2 > two.y + two.height / 2, "the tooltip is not below a top taskbar")
  test.move(one.x + one.width / 2, one.y + one.height / 2) test.advance(250) test.settle(400)
  test.falsy(test.find { text = "Second window", visible = true }, "the tooltip stayed")
end)
