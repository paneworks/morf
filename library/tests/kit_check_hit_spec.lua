-- A check button takes a press anywhere in its box (lib.kit.archetypes.press):
-- on its label as on the box it ticks, in a skin that draws only the box
-- (tsugumori) as in one whose plate fills it.
--
--     MORF_SPEC_FILTER=kit_check_hit_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  require("lib.kit.skin_package").make(SKIN, { variant = "dark" })
  local w = require("lib.kit.widgets")
  local toggles = 0
  ui.Item { width = 400, height = 120,
    w.check_button { id = "check", x = 40, y = 40, width = 180, height = 40, label = "Apply",
      on_toggled = function() toggles = toggles + 1 end } }
  morf.ipc.toggles = function() local n = toggles toggles = 0 return n end
]]

for _, skin in ipairs { "tsugumori", "base" } do
  test.it("toggles a " .. skin .. " check button by a press on its label", function()
    test.load { source = HOST:gsub("SKIN", ("%q"):format(skin)), size = { 400, 120 } }
    test.settle(200)
    test.click(180, 60) test.settle(50)
    test.eq(test.ipc("toggles"), 1, "a press on the label")
    test.click(50, 60) test.settle(50)
    test.eq(test.ipc("toggles"), 1, "a press on the box")
  end)
end
