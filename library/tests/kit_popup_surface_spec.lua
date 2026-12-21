-- Popovers, menus, drop-down lists and tooltips on surfaces of their own
-- (lib.kit.archetypes.popup_surface): an xdg popup beside the control,
-- flipped when the screen runs out, with the keyboard while it is open,
-- closed by Escape, by a press outside and by its items, playing the
-- skin's exit before its surface goes (at once with motion reduced, in
-- half the time at speed 2, both set live in the appearance),
-- blended as the window it hangs from, a menu hanging from a popover;
-- and kept in the window when told to or where nothing could catch a
-- press outside it.
--
--     cargo test -p morf --test lua_specs  (MORF_SPEC_FILTER=kit_popup_surface)

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local skin = require("lib.kit.skin")
  if morf.env("KIT") == "default" then
    package.loaded.kit = require("lib.kit.skins.default").make { variant = "light",
      reduced_motion = morf.env("POPUP_REDUCED") == "1" }
  else
    skin.define("plain", { skins = {
      Popup = function() return { background = ui.Rect { anchors = { fill = true }, color = "#202020" } } end,
      Press = function(t, spec) return { background = ui.Rect { anchors = { fill = true }, color = "#404040" },
        label = ui.Text { x = 8, text = tostring(spec.label or ""), color = "#ffffff" } } end,
    } })
    skin.use("plain")
  end
  local w = require("lib.kit.widgets")
  local popup = require("lib.kit.archetypes.popup")
  popup.surfaces = morf.env("POPUP_INLINE") ~= "1"
  morf.surface.width, morf.surface.height = 800, 600
  if morf.env("BLEND") then morf.surface.blend = morf.env("BLEND") end
  local log = {}
  local function note(s) log[#log + 1] = s end
  local sub = w.popover_menu { id = "sub", width = 140, placement = "right-start",
    items = { { label = "Deep", on_clicked = function() note("deep") end } },
    on_closed = function(reason) note("sub:" .. reason) end }
  local menu = w.popover_menu { id = "menu", width = 160, placement = "bottom-start", gap = 4,
    items = { { label = "Copy", on_clicked = function() note("copy") end },
              { label = "Paste", on_clicked = function() note("paste") end } },
    on_closed = function(reason) note("menu:" .. reason) end }
  local more
  more = w.button { id = "more", width = 100, height = 30, label = "More", on_clicked = function() sub.toggle(more) end }
  local pop = w.popover { id = "pop", content = more, on_closed = function(reason) note("pop:" .. reason) end }
  local opener, low, nest
  opener = w.button { id = "opener", x = 20, y = 20, width = 100, height = 30, label = "Menu",
    on_clicked = function() menu.toggle(opener) end }
  low = w.button { id = "low", x = 300, y = 560, width = 100, height = 30, label = "Low",
    on_clicked = function() menu.toggle(low) end }
  nest = w.button { id = "nest", x = 150, y = 20, width = 100, height = 30, label = "Nest",
    on_clicked = function() pop.toggle(nest) end }
  local away = ui.MouseArea { id = "away", x = 500, y = 200, width = 200, height = 200,
    on_clicked = function() note("away") end }
  local tip_target = ui.MouseArea { id = "tipped", x = 600, y = 20, width = 80, height = 30 }
  popup.tooltip(tip_target, "Mute", 100)
  morf.ipc.log = function() local s = table.concat(log, ","); log = {}; return s end
  morf.ipc.open = function() return menu.is_open() end
  morf.ipc.flipped = function() return menu.t.flipped end
  morf.ipc.pop = function() return pop.is_open() end
  morf.ipc.blend = function(space) morf.surface.blend = space end
  morf.ipc.appearance = function(name, value) require("lib.kit.appearance").override(name, value) end
  return ui.Item { width = 800, height = 600, opener, low, nest, away, tip_target }
]]

local function load(env)
  test.load { source = HOST, size = { 800, 600 }, env = env }
  test.settle(100)
end

local function popups()
  local out = {}
  for _, s in ipairs(test.surfaces()) do if s.kind == "popup" and s.visible then out[#out + 1] = s end end
  return out
end

local function focused()
  for _, node in ipairs(test.nodes()) do if node.focused then return node.id end end
end

test.it("a menu opens on a surface of its own below its button", function()
  load()
  test.click("opener") test.settle(50)
  test.truthy(test.ipc("open"))
  local list = popups()
  test.eq(#list, 1)
  local item = test.get("menu-item-1")
  test.eq(item.surface, list[1].label)
  test.eq(list[1].x, 20 - 16)
  test.eq(list[1].y, 20 + 30 + 4 - 16)
  test.falsy(test.ipc("flipped"))
  test.click("menu-item-2") test.advance(600) test.settle(50)
  test.eq(test.ipc("log"), "paste,menu:closed")
  test.eq(#popups(), 0)
end)

test.it("it takes the keyboard; Escape closes it and gives focus back", function()
  load()
  test.key("Tab") test.settle(20)
  test.eq(focused(), "opener")
  test.key("Return") test.settle(50)
  test.eq(focused(), "menu-item-1")
  test.key("Tab") test.settle(20)
  test.eq(focused(), "menu-item-2")
  test.key("Escape") test.advance(600) test.settle(50)
  test.falsy(test.ipc("open"))
  test.eq(test.ipc("log"), "menu:escape")
  test.eq(#popups(), 0)
  test.eq(focused(), "opener")
  test.truthy(test.get("opener").visual_focus, "the focus ring did not come back")
end)

test.it("a press outside it closes it and still reaches what was pressed", function()
  load()
  test.click("opener") test.settle(50)
  test.click(600, 300) test.advance(600) test.settle(50)
  test.falsy(test.ipc("open"))
  test.eq(test.ipc("log"), "menu:outside,away")
  test.eq(#popups(), 0)
end)

test.it("its button closes it again", function()
  load()
  test.click("opener") test.settle(50)
  test.click("opener") test.advance(600) test.settle(50)
  test.falsy(test.ipc("open"))
  test.eq(#popups(), 0)
end)

test.it("near the foot of the screen it flips above its button", function()
  load()
  test.click("low") test.settle(50)
  local list = popups()
  test.eq(#list, 1)
  test.truthy(list[1].y + list[1].height - 16 <= 560, "the menu is not above its button")
  test.truthy(test.ipc("flipped"))
end)

test.it("a menu opened from a popover hangs from it and Escape closes only the menu", function()
  load()
  test.click("nest") test.settle(50)
  test.click("more") test.settle(50)
  test.eq(#popups(), 2)
  local more, deep = test.get("more"), test.get("sub-item-1")
  test.truthy(deep.surface ~= more.surface and more.surface ~= test.get("nest").surface)
  test.key("Escape") test.advance(600) test.settle(50)
  test.eq(test.ipc("log"), "sub:escape")
  test.truthy(test.ipc("pop"))
  test.eq(#popups(), 1)
end)

test.it("a tooltip opens on a surface without taking the keyboard", function()
  load()
  test.key("Tab") test.settle(20)
  test.move(640, 35) test.advance(250) test.settle(100)
  local list = popups()
  test.eq(#list, 1)
  test.eq(focused(), "opener")
  test.move(400, 300) test.advance(600) test.settle(50)
  test.eq(#popups(), 0)
end)

test.it("it plays the skin's exit on its surface before the surface goes", function()
  load { KIT = "default" }
  test.click("opener") test.settle(300)
  test.key("Escape") test.settle(16)
  test.falsy(test.ipc("open"))
  test.eq(#popups(), 1, "the surface went before its exit played")
  test.falsy(test.get("menu").enabled, "the leaving menu still takes input")
  test.advance(600) test.settle(50)
  test.eq(#popups(), 0)
  test.eq(test.ipc("log"), "menu:escape")
end)

test.it("while its exit plays the keys go to the window", function()
  load { KIT = "default" }
  test.key("Tab") test.settle(20)
  test.eq(focused(), "opener")
  test.key("Return") test.settle(300)
  test.eq(focused(), "menu-item-1")
  test.key("Escape") test.settle(16)
  test.eq(#popups(), 1, "the exit is not playing")
  test.key("Tab") test.settle(16)
  test.eq(focused(), "low", "the leaving menu kept the keyboard")
end)

test.it("with motion reduced its surface goes at once", function()
  load { KIT = "default", POPUP_REDUCED = "1" }
  test.click("opener") test.settle(300)
  test.key("Escape") test.settle(16)
  test.falsy(test.ipc("open"))
  test.eq(#popups(), 0)
end)

-- The default kit, the appearance read from an empty home.
local function load_styled()
  local home = "/tmp/morf-popup-surface-spec-" .. tostring(morf.process_id)
  morf.fs.remove(home, { recursive = true })
  morf.fs.mkdir(home .. "/morf", { parents = true })
  load { KIT = "default", XDG_CONFIG_HOME = home, XDG_CONFIG_DIRS = home .. "/etc" }
end

-- How many popup surfaces show `ms` after the menu is closed.
local function left_after(ms)
  test.click("opener") test.settle(300)
  test.key("Escape") test.settle(16)
  test.advance(ms)
  return #popups()
end

test.it("its exit on its surface follows the appearance's speed, live", function()
  load_styled()
  test.ipc("appearance", "speed", 0.5)
  test.settle(16)
  test.eq(left_after(300), 1, "at half speed the exit is still playing")
  test.advance(300) test.settle(50)
  test.eq(#popups(), 0)
  test.ipc("appearance", "speed", 2)
  test.settle(16)
  test.eq(left_after(150), 0, "at speed 2 the exit has played")
end)

test.it("with motion reduced in the appearance, live, its surface goes at once", function()
  load_styled()
  test.ipc("appearance", "reduce_motion", true)
  test.settle(16)
  test.eq(left_after(0), 0)
end)

test.it("it blends as the window it hangs from, and follows it", function()
  load { BLEND = "srgb" }
  test.click("opener") test.settle(50)
  test.eq(popups()[1].blend, "srgb")
  test.ipc("blend", "linear") test.settle(50)
  test.eq(popups()[1].blend, "linear")
end)

test.it("beside an anchor whose root places its children it stays in the window", function()
  test.load { source = [[
    local ui = require("morf.ui")
    local w = require("lib.kit.widgets")
    local menu = w.popover_menu { id = "menu", width = 160, items = { { label = "Copy" } } }
    local opener
    opener = w.button { id = "opener", width = 100, height = 30, label = "Menu",
      on_clicked = function() menu.toggle(opener) end }
    return ui.Column { width = 800, height = 600, opener }
  ]], size = { 800, 600 } }
  test.settle(100)
  test.click("opener") test.settle(50)
  test.eq(#popups(), 0)
  test.eq(test.get("menu-item-1").surface, test.get("opener").surface)
end)

test.it("told to, it stays in the window", function()
  load { POPUP_INLINE = "1" }
  test.click("opener") test.settle(50)
  test.truthy(test.ipc("open"))
  test.eq(#popups(), 0)
  test.eq(test.get("menu-item-1").surface, test.get("opener").surface)
end)
