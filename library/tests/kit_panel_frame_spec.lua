-- A panel's frame (the Panel's `frame` slot, drawn with draw.frame):
-- nothing without one; asked, one field in every shipped skin with its
-- opening where asked and the shapes given joined into it. A panel with
-- no ground of its own draws neither frame nor background.
--
--     morf test --no-dbus library/tests/kit_panel_frame_spec.lua

local test = morf.test

local SKINS = { "base", "adwaita", "material", "tsugumori", "pixel" }

local HOST = [[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  morf.surface.width, morf.surface.height = 800, 600
  local root = ui.Item { width = 800, height = 600 }
  local drawn, marked, beneath, panel = 0, false, 0, nil
  ui.reparent(ui.MouseArea { id = "beneath", anchors = { fill = true },
    on_clicked = function() beneath = beneath + 1 end }, root)
  morf.ipc.state = function() return drawn, marked, beneath end
  morf.ipc.skin = function(id)
    local kit, why = packages.try(id, { variant = "dark" })
    if not kit then return "refused: " .. tostring(why) end
    return "ok"
  end
  morf.ipc.panel = function(framed)
    if panel then ui.destroy(panel, true) end
    local frame = framed == "yes" and { id = "frame",
      opening = { x = 20, y = 40, width = 760, height = 540 },
      shapes = { ui.SdfShape { id = "joined", shape = "box", operation = "smooth_union", x = 100, y = 30,
        width = 200, height = 120 } },
      on_drawn = function(_, _, marks) drawn, marked = drawn + 1, marks ~= nil end } or nil
    panel = require("lib.kit.widgets").panel { id = "panel", anchors = { fill = true }, exclusive = false,
      frame = frame, ground = framed ~= "bare" }
    ui.reparent(panel, root)
    return "ok"
  end
]]

local function load(skin, framed)
  test.load { source = HOST, size = { 800, 600 } }
  test.settle(50)
  test.eq(test.ipc("skin", skin), "ok", skin)
  test.eq(test.ipc("panel", framed == "bare" and "bare" or framed and "yes" or "no"), "ok", skin)
  test.settle(100)
end

test.it("draws nothing without a frame, in every shipped skin", function()
  for _, skin in ipairs(SKINS) do
    load(skin, false)
    test.falsy(test.find("frame"), skin)
    test.falsy(test.find("panel-frame"), skin)
    test.truthy(test.get("panel-background").visible, skin)
    test.eq(test.ipc("state"), 0, skin)
  end
end)

test.it("draws the frame every shipped skin's way: one field, the opening asked, the shapes joined", function()
  for _, skin in ipairs(SKINS) do
    load(skin, true)
    local field = test.get("frame")
    test.eq(field.element, "Sdf", skin)
    test.eq({ field.x, field.y, field.width, field.height }, { 0, 0, 800, 600 }, skin)
    local opening = test.get("frame-opening")
    test.eq(opening.element, "SdfShape", skin)
    test.eq({ opening.x, opening.y, opening.width, opening.height }, { 20, 40, 760, 540 }, skin)
    test.eq(opening.parent, field.handle, skin .. ": the opening is not cut in the field")
    test.eq(test.get("frame-ground").parent, field.handle, skin)
    test.eq(test.get("joined").parent, field.handle, skin .. ": the shape given is not in the field")
    test.falsy(test.get("panel-background").visible, skin .. ": the background shows under the frame")
    local drawn, marked = test.ipc("state")
    test.eq(drawn, 1, skin)
    test.eq(marked, skin == "tsugumori", skin)
    test.click(400, 300) test.settle(30)
    test.click(8, 300) test.settle(30)
    local _, _, beneath = test.ipc("state")
    test.eq(beneath, 1, skin .. ": the opening keeps the pointer, or the ground lets it through")
  end
end)

test.it("draws no ground with ground = false, in every shipped skin", function()
  for _, skin in ipairs(SKINS) do
    load(skin, "bare")
    test.falsy(test.find("frame"), skin)
    test.falsy(test.get("panel-background").visible, skin .. ": the background shows")
    local separator = test.find("panel-separator")
    test.falsy(separator and separator.visible, skin .. ": the separator shows")
    test.eq(test.ipc("state"), 0, skin)
  end
end)

test.it("keeps the shapes given in the frame across a skin switch", function()
  load("base", true)
  test.eq(test.ipc("skin", "tsugumori"), "ok")
  test.settle(100)
  test.eq(test.get("joined").parent, test.get("frame").handle)
  test.truthy(test.find("frame-ruler-left-major"), "tsugumori rules the opening's sides")
  test.eq(test.ipc("state"), 2)
end)
