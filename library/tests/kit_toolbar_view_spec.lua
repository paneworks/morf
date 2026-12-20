-- AdwToolbarView's bars (bars.rs and lib.kit.archetypes.shell): flat by
-- default, their style by edge, shown and hidden with the content taking
-- their room, and the content reaching under them.
--
--     MORF_SPEC_FILTER=kit_toolbar_view_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  morf.surface.width, morf.surface.height = 400, 400
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local extend = morf.signal("spec.extend", false)
  local node, view = w.toolbar_view { id = "view", width = 400, height = 400, header_height = 46,
    toolbar_bottom_height = 40,
    header_bar = ui.Item { id = "head", width = 400, height = 46 },
    toolbar_bottom = ui.Item { id = "foot", width = 400, height = 40 },
    content = ui.Item { id = "body", width = 400, height = 400 },
    extend_content_to_top_edge = function() return extend:get() end }
  morf.ipc.state = function(field) return view.t[field] end
  morf.ipc.reveal = function(edge, on) view["reveal_" .. edge .. "_bars"](on) return true end
  morf.ipc.style = function(style) view.set_top_bar_style(style) return true end
  morf.ipc.extend = function(on) extend:set(on) return true end
  morf.ipc.heights = function() return view.top_bar_height() .. " " .. view.bottom_bar_height() end
  return ui.Item { width = 400, height = 400, node }
]]

local function load() test.load { source = HOST, size = { 400, 400 } } test.settle(100) end

test.it("is flat by default and takes a style per edge", function()
  load()
  test.eq(test.ipc("state", "top_bar_style"), "flat")
  test.eq(test.ipc("state", "bottom_bar_style"), "flat")
  test.ipc("style", "raised_border") test.settle(20)
  test.eq(test.ipc("state", "top_bar_style"), "raised_border")
end)

test.it("hides its bars and gives their room to the content", function()
  load()
  test.eq(test.ipc("heights"), "46 40")
  test.eq(test.get("body").y, 46)
  test.ipc("reveal", "top", false) test.ipc("reveal", "bottom", false) test.settle(400)
  test.truthy(test.get("head").y + 46 <= 1, "the header slid away: " .. test.get("head").y)
  test.truthy(test.get("foot").y >= 399, "the bottom bar slid away: " .. test.get("foot").y)
  test.eq(test.get("body").y, 0)
  test.eq(test.get("body").height, 400)
  test.eq(test.ipc("heights"), "0 0")
  test.ipc("reveal", "top", true) test.settle(400)
  test.eq(test.get("head").y, 0)
end)

test.it("runs the content under the top bars", function()
  load()
  test.ipc("extend", true) test.settle(50)
  test.eq(test.get("body").y, 0, "under the header")
  test.eq(test.get("head").y, 0, "the header still shown")
end)
