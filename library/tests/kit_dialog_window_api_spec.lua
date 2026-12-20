-- AdwDialog's present, presentation mode, breakpoints and content size, and
-- AdwWindow's dialogs, visible dialog, breakpoints and adaptive preview
-- (lib.kit.app).
--
--     MORF_SPEC_FILTER=kit_dialog_window_api_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local popup = require("lib.kit.archetypes.popup")
  local adaptive = require("lib.kit.archetypes.adaptive")
  local page = ui.Item { width = 800, height = 600 }
  local box = ui.Rect { id = "inner", width = 200, height = 120 }
  local dlg = popup.make("dialog", { id = "dlg", title = "Hello", content = box, presentation_mode = "floating" })
  local b = adaptive.breakpoint("max-width: 400px")
  b.add_setter(box, "opacity", 0.25)
  dlg.add_breakpoint(b)
  ui.Item { width = 800, height = 600, page }
  morf.ipc.present = function() dlg.present(page) end
  morf.ipc.info = function()
    return dlg.get_presentation_mode(), dlg.is_open(), dlg.current_breakpoint() ~= nil, box.opacity, dlg.get_content_width() > 0
  end
  morf.ipc.visible = function()
    local d = require("lib.kit.app").visible_dialog(nil)
    return d == dlg, #require("lib.kit.app").dialogs(nil)
  end
  morf.ipc.close = function() dlg.close() end
]]

test.it("presents a dialog over a window, follows its own breakpoints, and is the window's visible dialog", function()
  test.load { source = HOST, size = { 800, 600 } } test.settle(100)
  test.ipc("present") test.settle(400)
  local mode, open, applied, opacity, sized = test.ipc("info")
  test.eq(mode, "floating") test.truthy(open) test.truthy(sized)
  test.truthy(applied, "a 200 px dialog is under 400 px") test.eq(opacity, 0.25)
  local same, n = test.ipc("visible")
  test.truthy(same) test.eq(n, 1)
  test.ipc("close") test.settle(400)
  same, n = test.ipc("visible")
  test.falsy(same) test.eq(n, 0)
end)
