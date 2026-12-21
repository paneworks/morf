-- A popover menu's keys and submenus (lib.kit.archetypes.popup_menu), each
-- menu on a surface of its own: Up and Down walk the rows past a disabled
-- one and round the ends, Home and End, typing a row's first letters;
-- a `submenu` row opens a menu beside it (Right, or a press), Left
-- closes it, a row in it closes every menu, closing a menu closes its
-- submenu, and at the screen's edge the submenu flips.
--
--     cargo test -p morf --test lua_specs  (MORF_SPEC_FILTER=kit_menu_keys)

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local skin = require("lib.kit.skin")
  local w = require("lib.kit.widgets")
  morf.surface.width, morf.surface.height = 800, 600
  skin.define("plain", { skins = {
    Popup = function() return { background = ui.Rect { anchors = { fill = true }, color = "#202020" } } end,
    Press = function(t, spec) return { background = ui.Rect { anchors = { fill = true }, color = "#404040" },
      label = ui.Text { x = 8, text = tostring(spec.label or ""), color = "#ffffff" } } end,
  } })
  skin.use("plain")
  local log = {}
  local function note(s) log[#log + 1] = s end
  local function menu_at(id, x)
    local menu = w.popover_menu { id = id, width = 160, placement = "bottom-start",
      items = {
        { label = "Copy", on_clicked = function() note("copy") end },
        { label = "Cut", enabled = false },
        { label = "Paste", on_clicked = function() note("paste") end },
        { label = "Share", submenu = {
          { label = "Mail", on_clicked = function() note("mail") end },
          { label = "Chat", on_clicked = function() note("chat") end } } },
        { label = "Print", on_clicked = function() note("print") end },
      },
      on_closed = function(reason) note(id .. ":" .. reason) end }
    local button
    button = w.button { id = id .. "-button", x = x, y = 20, width = 100, height = 30, label = id,
      on_clicked = function() menu.toggle(button) end }
    return button, menu
  end
  local left_button = menu_at("menu", 20)
  local edge_button = menu_at("edge", 690)
  morf.ipc.log = function() local s = table.concat(log, ","); log = {}; return s end
  return ui.Item { width = 800, height = 600, left_button, edge_button }
]]

local function load() test.load { source = HOST, size = { 800, 600 } } test.settle(100) end

local function focused()
  for _, node in ipairs(test.nodes()) do if node.focused then return node.id end end
end

local function popups()
  local out = {}
  for _, s in ipairs(test.surfaces()) do if s.kind == "popup" and s.visible then out[#out + 1] = s end end
  return out
end

local function surface_of(node)
  for _, s in ipairs(test.surfaces()) do if s.label == node.surface then return s end end
end

local function open_by_keys()
  test.key("Tab") test.settle(20)
  test.eq(focused(), "menu-button")
  test.key("Return") test.settle(50)
  test.eq(focused(), "menu-item-1")
end

local function press(name) test.key(name) test.settle(20) return focused() end

test.it("Up and Down walk the rows past a disabled one and round the ends", function()
  load()
  open_by_keys()
  test.eq(press("Down"), "menu-item-3")
  test.eq(press("Down"), "menu-item-4")
  test.eq(press("Down"), "menu-item-5")
  test.eq(press("Down"), "menu-item-1")
  test.eq(press("Up"), "menu-item-5")
  test.eq(press("Home"), "menu-item-1")
  test.eq(press("End"), "menu-item-5")
end)

test.it("typing a row's first letters goes to it", function()
  load()
  open_by_keys()
  test.eq(press("p"), "menu-item-3")
  test.eq(press("r"), "menu-item-5")
  test.advance(1100)
  test.eq(press("s"), "menu-item-4")
end)

test.it("Right opens a submenu beside its row and Left closes it", function()
  load()
  open_by_keys()
  test.eq(press("s"), "menu-item-4")
  test.eq(press("Right"), "menu-item-4-submenu-item-1")
  local list = popups()
  test.eq(#list, 2)
  local row = test.get("menu-item-4")
  local menu_surface, sub_surface = surface_of(row), surface_of(test.get("menu-item-4-submenu-item-1"))
  test.truthy(sub_surface.x + 16 >= menu_surface.x + row.x + row.width - 1, "the submenu is not right of its row")
  test.eq(press("Down"), "menu-item-4-submenu-item-2")
  test.key("Left") test.advance(600) test.settle(50)
  test.eq(focused(), "menu-item-4")
  test.eq(#popups(), 1)
  test.eq(test.ipc("log"), "")
end)

test.it("a submenu's row runs and closes every menu", function()
  load()
  test.click("menu-button") test.settle(50)
  test.click("menu-item-4") test.settle(50)
  test.eq(#popups(), 2)
  test.click("menu-item-4-submenu-item-2") test.advance(600) test.settle(50)
  test.eq(#popups(), 0)
  test.eq(test.ipc("log"), "chat,menu:closed")
end)

test.it("closing a menu closes its submenu", function()
  load()
  test.click("menu-button") test.settle(50)
  test.click("menu-item-4") test.settle(50)
  test.eq(#popups(), 2)
  test.click(600, 400) test.advance(600) test.settle(50)
  test.eq(#popups(), 0)
  test.eq(test.ipc("log"), "menu:outside")
end)

test.it("at the screen's edge the submenu flips to the left of its row", function()
  load()
  test.click("edge-button") test.settle(50)
  local menu_surface = surface_of(test.get("edge-item-1"))
  test.truthy(menu_surface.x + 16 + 160 <= 800, "the menu is not slid onto the screen")
  test.click("edge-item-4") test.settle(50)
  local row = test.get("edge-item-4")
  local sub = test.get("edge-item-4-submenu-item-1")
  local sub_surface = surface_of(sub)
  test.truthy(sub_surface.x + sub_surface.width - 16 <= menu_surface.x + row.x + 1,
    "the submenu is not left of its row")
end)
