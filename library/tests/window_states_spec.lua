-- A floating window's states as the compositor gives them (morf-lua
-- api/window/state.rs over morf-app's headless toplevels): maximized and
-- fullscreen read what was given, not what was asked; tiling and the
-- compositor's capabilities are heard live; the frame round the window
-- leaves the edges it cannot show on.
--
--     morf test --no-dbus library/tests/window_states_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  ui.Item { width = 10, height = 10 }
  local heard = {}
  local root = ui.Item {}
  local win = morf.window.toplevel { root = root, title = "states", width = 400, height = 300, visible = true,
    frame = { margin = 16, grip = 4 },
    on_state_changed = function(s) heard[#heard + 1] = s end }
  ui.reparent(ui.Text { id = "label", text = function()
    local s = win:state()
    return (s.maximized and "max" or s.fullscreen and "full" or "float") .. (s.tiled_left and "+left" or "")
  end }, root)
  morf.ipc.maximize = function(on) return win:maximized(on) end
  morf.ipc.fullscreen = function(on) return win:fullscreen(on) end
  morf.ipc.caps = function() local c = win:capabilities() return c.maximize, c.window_menu, c.minimize end
  morf.ipc.frame = function() local f = win:frame() return f.left, f.top, f.right, f.bottom, f.grip end
  morf.ipc.menu = function(x, y) return win:show_window_menu(x, y) end
  morf.ipc.heard = function() local last = heard[#heard] return #heard, last and last.maximized, last and last.capabilities.maximize end
  morf.ipc.size = function() return win.width, win.height end
]]

local function load()
  test.load { source = HOST, size = { 1000, 600 } }
  test.settle(50)
end

local function window()
  for _, s in ipairs(test.surfaces()) do
    if s.name == "states" then return s end
  end
end

test.it("a window maximizes when the compositor says so, not when it asks", function()
  load()
  test.eq(test.ipc("maximize"), false)
  test.eq(test.get("label").text, "float")
  test.eq(window().width, 432, "the frame shows round a floating window")
  test.eq(test.ipc("maximize", true), false, "asking is not being")
  test.settle(50)
  test.eq(test.ipc("maximize"), true)
  test.eq(test.get("label").text, "max")
  test.eq(window().width, 1000, "a maximized window fills the output, frame and all")
  test.eq(test.ipc("frame"), 0)
  test.ipc("maximize", false)
  test.settle(50)
  test.eq(test.get("label").text, "float")
  test.eq(window().width, 432)
end)

test.it("the compositor maximizing a window is heard as a state change", function()
  load()
  local count = test.ipc("heard")
  test.window_state("states", { maximized = true })
  test.settle(50)
  local now, maximized = test.ipc("heard")
  test.eq(now, count + 1)
  test.truthy(maximized)
  test.eq(test.ipc("maximize"), true)
  test.window_state("states", { maximized = false, fullscreen = true })
  test.settle(50)
  test.eq(test.get("label").text, "full")
  test.eq(test.ipc("fullscreen"), true)
end)

test.it("a tiled edge loses its frame", function()
  load()
  test.eq({ test.ipc("frame") }, { 16, 16, 16, 16, 4 })
  test.window_state("states", { tiled_left = true, tiled_top = true })
  test.settle(50)
  test.eq({ test.ipc("frame") }, { 0, 0, 16, 16, 4 })
  test.eq(test.get("label").text, "float+left")
  test.eq(window().width, 416)
end)

test.it("a request the compositor cannot honour changes nothing", function()
  load()
  test.eq({ test.ipc("caps") }, { true, true, true })
  test.wm_capabilities { maximize = false, minimize = false }
  test.settle(50)
  test.eq({ test.ipc("caps") }, { false, true, false })
  local _, _, offered = test.ipc("heard")
  test.eq(offered, false)
  test.ipc("maximize", true)
  test.settle(50)
  test.eq(test.ipc("maximize"), false)
  test.eq(test.get("label").text, "float")
end)

test.it("the window menu is asked for only where the compositor offers one", function()
  load()
  test.eq(test.window_menu(), nil)
  test.truthy(test.ipc("menu", 30, 40))
  test.settle(50)
  local menu = test.window_menu()
  test.eq({ menu.x, menu.y }, { 14, 24 }, "on the window, inside its frame")
  test.wm_capabilities { window_menu = false }
  test.settle(50)
  test.falsy(test.ipc("menu", 1, 1))
end)
