-- Adaptive layout (lib.kit.archetypes.adaptive over morf-kit's
-- breakpoint.rs and flow.rs): a breakpoint bin and a window resized across
-- their breakpoints, setters applied and reverted, a multi-layout view
-- moving its children between layouts, a clamp easing to its maximum and a
-- wrap box wrapping.
--
--     MORF_SPEC_FILTER=kit_adaptive_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local adaptive = require("lib.kit.archetypes.adaptive")
  local app = require("lib.kit.app")
  local W, H = morf.signal("spec.W", 600), morf.signal("spec.H", 400)
  local function width() return W:get() end
  local log = {}
  local side = ui.Rect { id = "side", width = 100, height = 40, color = "#ff0000" }
  local label = ui.Text { id = "label", y = 50, text = "wide" }
  local bin_node, bin = w.breakpoint_bin { id = "bin", width = width, height = function() return H:get() end,
    child = ui.Item { width = 100, height = 80, side, label },
    breakpoints = {
      { condition = "max-width: 500px", set = { { side, "visible", false }, { label, "text", "medium" } },
        on_apply = function() log[#log + 1] = "apply" end, on_unapply = function() log[#log + 1] = "unapply" end },
      { condition = "max-width: 300px or max-aspect-ratio: 1/2", set = { { label, "text", "narrow" } } },
    } }
  local view_node, view = w.multi_layout_view { id = "view", y = 100, width = width, height = 100,
    layouts = {
      adaptive.layout("wide", function(slot) return ui.Row { slot("a"), slot("b") } end),
      adaptive.layout("narrow", function(slot) return ui.Column { slot("b"), slot("a") } end),
    },
    children = { a = ui.Rect { id = "a", width = 80, height = 30 }, b = ui.Rect { id = "b", width = 60, height = 30 } },
    breakpoints = { { condition = "max-width: 500px", layout_name = "narrow" } } }
  local clamp = w.clamp { id = "clamp", y = 220, width = width, maximum_size = 400, tightening_threshold = 300,
    child = ui.Rect { id = "clamped", height = 20, color = "#00ff00" } }
  local wrap = w.wrap_box { id = "wrap", y = 260, width = width, child_spacing = 10, line_spacing = 5, justify = "fill",
    ui.Rect { id = "w1", width = 150, height = 20 }, ui.Rect { id = "w2", width = 150, height = 20 },
    ui.Rect { id = "w3", width = 150, height = 20 } }
  ui.Item { width = 1000, height = 600, bin_node, view_node, clamp, wrap }
  local roomy = ui.Text { id = "win-label", text = "roomy" }
  app.window { title = "adaptive", width = 800, height = 600, decorated = false,
    build = function() return ui.Item { width = 200, height = 40, roomy } end,
    breakpoints = { { condition = "max-width: 600px and min-height: 300px", set = { { roomy, "text", "cramped" } } } } }
  morf.ipc.size = function(w, h) W:set(w) if h then H:set(h) end end
  morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
  morf.ipc.current = function() local c = bin.current() return c and c.condition or "" end
  morf.ipc.layout = function() return view.layout_name end
  morf.ipc.condition = function(s) local ok, out = pcall(adaptive.condition, s) return ok, tostring(out) end
  morf.ipc.px = function(v, unit, scale) return adaptive.to_px(v, unit, scale), adaptive.from_px(v, unit, scale) end
]]

local function load() test.load { source = HOST, size = { 1000, 600 } } test.settle(50) end
local function size(w, h) test.ipc("size", w, h) test.settle(50) end

test.it("a breakpoint bin applies the last match and reverts its setters", function()
  load()
  test.eq(test.ipc("current"), "")
  test.truthy(test.get("side").visible)
  size(450)
  test.eq(test.ipc("current"), "max-width: 500px")
  test.eq(test.ipc("log"), "apply")
  test.eq(test.get("label").text, "medium")
  test.falsy(test.get("side").visible)
  size(250)
  test.eq(test.ipc("log"), "unapply")
  test.eq(test.get("label").text, "narrow")
  test.truthy(test.get("side").visible, "the first breakpoint's setter went back")
  size(700)
  test.eq(test.ipc("current"), "")
  test.eq(test.get("label").text, "wide")
end)

test.it("an aspect-ratio condition follows the height", function()
  load()
  size(600, 1300)
  test.eq(test.get("label").text, "narrow")
  size(600, 400)
  test.eq(test.get("label").text, "wide")
end)

test.it("a window's breakpoints follow the size the compositor gives it", function()
  load()
  test.eq(test.get("win-label").text, "roomy")
  test.resize_window("adaptive", 500, 600) test.settle(50)
  test.eq(test.get("win-label").text, "cramped")
  test.resize_window("adaptive", 500, 200) test.settle(50)
  test.eq(test.get("win-label").text, "roomy")
end)

test.it("a multi-layout view moves its children into the layout that applies", function()
  load()
  test.eq(test.ipc("layout"), "wide")
  test.eq(test.get("a").x, 0)
  test.eq(test.get("b").x, 80)
  size(450)
  test.eq(test.ipc("layout"), "narrow")
  test.eq(test.get("b").y, 100)
  test.eq(test.get("a").y, 130)
  test.eq(test.get("a").x, 0)
  size(800)
  test.eq(test.ipc("layout"), "wide")
  test.eq(test.get("b").x, 80)
end)

test.it("a clamp fills under its threshold and eases to its maximum past it", function()
  load()
  local c = test.get("clamped")
  test.eq(c.width, 400)
  test.eq(c.x, 100)
  size(250)
  test.eq(test.get("clamped").width, 250)
  size(350)
  local eased = test.get("clamped").width
  test.truthy(eased > 335 and eased < 350, tostring(eased))
end)

test.it("a wrap box wraps its children and fills all but the last line", function()
  load()
  test.eq(test.get("w3").y, 260)
  test.eq(test.get("w1").width, 150)
  size(400)
  test.eq(test.get("w1").width, 195)
  test.eq(test.get("w2").x, 205)
  test.eq(test.get("w3").y, 285)
  test.eq(test.get("w3").width, 150)
end)

test.it("conditions are checked in Adw's syntax and lengths convert", function()
  load()
  local ok, written = test.ipc("condition", "max-width:400sp and (min-height: 3pt or max-aspect-ratio: 4/3)")
  test.truthy(ok)
  test.eq(written, "max-width: 400sp and (min-height: 3pt or max-aspect-ratio: 4/3)")
  test.falsy((test.ipc("condition", "wide: 400px")))
  local px, back = test.ipc("px", 30, "pt", 1)
  test.eq(px, 40)
  test.eq(back, 22.5)
  test.eq((test.ipc("px", 100, "sp", 1.5)), 150)
end)
