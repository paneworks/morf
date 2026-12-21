-- A kit window's chrome over the compositor's word (lib.kit.app and the
-- header bar in lib.kit.archetypes.shell, drawn by the skin's Window
-- slots): the maximize button and a double press follow the state the
-- compositor gives, the resize edges go while a side is not free, the
-- title buttons it cannot honour are hidden, the corners square off on a
-- tiled edge, a right press opens the window menu and the frame's shadow
-- sits round the window.
--
--     morf test --no-dbus library/tests/kit_window_chrome_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local app = require("lib.kit.app")
  ui.Item { width = 10, height = 10 }
  local win
  win = app.window { title = "chrome", width = 600, height = 400,
    build = function(view)
      return ui.Item { width = function() return view.width end, height = function() return view.height end,
        (w.header_bar { id = "hb", window = view, title = "Chrome", width = function() return view.width end }) }
    end }
  morf.ipc.maximized = function() return win:maximized() end
  morf.ipc.size = function() return win.width, win.height end
  morf.ipc.corners = function() return table.unpack(app.corners(win)) end
]]

local function load()
  test.load { source = HOST, size = { 1280, 800 } }
  test.settle(100)
end

local function window()
  for _, s in ipairs(test.surfaces()) do
    if s.name == "chrome" then return s end
  end
end

test.it("a floating window wears its shadow round it, outside the window", function()
  load()
  test.eq({ window().width, window().height }, { 640, 440 })
  local box = test.get("window-box")
  test.eq({ box.x, box.y, box.width, box.height }, { 20, 20, 600, 400 })
  test.eq(test.get("hb").width, 600)
  test.window_state("chrome", { maximized = true })
  test.settle(100)
  test.eq({ window().width, window().height }, { 1280, 800 })
  test.eq({ test.get("window-box").x, test.get("window-box").width }, { 0, 1280 })
end)

test.it("a title button takes a press anywhere in its box, past its plate", function()
  load()
  test.falsy(test.ipc("maximized"))
  local b = test.get("hb-maximize")
  test.click(b.x + 1, b.y + 1, { surface = b.surface })
  test.settle(100)
  test.truthy(test.ipc("maximized"), "a press in the button's corner maximized it")
end)

test.it("the maximize button and a double press follow what the compositor gives", function()
  load()
  test.falsy(test.ipc("maximized"))
  test.click("hb-maximize")
  test.settle(100)
  test.truthy(test.ipc("maximized"), "the button maximized it")
  test.window_state("chrome", { maximized = false })
  test.settle(100)
  test.falsy(test.ipc("maximized"), "the compositor restored it")
  local bar = test.get("hb")
  test.click(bar.x + 200, bar.y + bar.height / 2, { surface = bar.surface })
  test.click(bar.x + 200, bar.y + bar.height / 2, { surface = bar.surface })
  test.settle(100)
  test.truthy(test.ipc("maximized"), "a double press maximized it")
end)

test.it("the resize edges go while their side is maximized or tiled", function()
  load()
  for _, name in ipairs { "top", "left", "right", "bottom", "top_left", "bottom_right" } do
    test.truthy(test.get("window-resize-" .. name).visible, name)
  end
  test.window_state("chrome", { tiled_left = true })
  test.settle(100)
  test.falsy(test.get("window-resize-left").visible)
  test.falsy(test.get("window-resize-top_left").visible)
  test.falsy(test.get("window-resize-bottom_left").visible)
  test.truthy(test.get("window-resize-right").visible)
  test.truthy(test.get("window-resize-top").visible)
  test.window_state("chrome", { tiled_left = false, maximized = true })
  test.settle(100)
  for _, name in ipairs { "top", "left", "right", "bottom", "top_right" } do
    test.falsy(test.get("window-resize-" .. name).visible, name)
  end
end)

test.it("the corners square off on a tiled edge", function()
  load()
  local round = test.ipc("corners")
  test.truthy(round > 0)
  test.eq({ test.ipc("corners") }, { round, round, round, round })
  test.window_state("chrome", { tiled_left = true, tiled_top = true, tiled_bottom = true })
  test.settle(100)
  test.eq({ test.ipc("corners") }, { 0, 0, 0, 0 })
  test.window_state("chrome", { tiled_top = false, tiled_bottom = false })
  test.settle(100)
  test.eq({ test.ipc("corners") }, { 0, round, round, 0 })
end)

test.it("title buttons the compositor cannot honour are hidden", function()
  load()
  test.truthy(test.get("hb-maximize").visible)
  test.truthy(test.get("hb-minimize").visible)
  test.wm_capabilities { maximize = false }
  test.settle(100)
  test.falsy(test.get("hb-maximize").visible)
  test.truthy(test.get("hb-minimize").visible)
  test.truthy(test.get("hb-close").visible)
end)

test.it("a right press on the header bar opens the compositor's window menu", function()
  load()
  local bar = test.get("hb")
  test.click(bar.x + 200, bar.y + 10, { surface = bar.surface, button = "right" })
  test.settle(100)
  local menu = test.window_menu()
  test.truthy(menu, "a window menu was asked for")
  test.eq({ menu.x, menu.y }, { 200, 10 }, "at the press, on the window")
end)
