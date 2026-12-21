-- A carried drag (lib.kit.archetypes.drag, `follow = true`): its holder
-- takes the spec's place and moves with the drag, stays under the pointer
-- while the layout moves its place, and springs home once let go; `armed`
-- has the control in it only while it holds.
--
--     MORF_SPEC_FILTER=kit_drag_follow_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local skin = require("lib.kit.skin")
  local drag = require("lib.kit.archetypes.drag")
  skin.define("plain", { skins = {
    Drag = function() return { background = ui.Rect { anchors = { fill = true }, color = "#404040" } } end,
  } })
  skin.use("plain")
  local place = morf.signal("follow.place", 40)
  local armed = morf.signal("follow.armed", true)
  local started, dropped = 0, 0
  local holder, t = drag.make("window_handle", { id = "tile", follow = true, mode = "move", axis = "both",
    x = function() return place:get() end, y = 40, width = 80, height = 60,
    armed = function() return armed:get() end,
    on_drag_started = function() started = started + 1 end,
    on_dropped = function() dropped = dropped + 1 end })
  holder.id = "holder"
  ui.Item { width = 400, height = 300, holder }
  morf.ipc.state = function()
    return { x = holder.x, tx = holder.translate_x, ty = holder.translate_y, active = t.active,
      started = started, dropped = dropped }
  end
  morf.ipc.place = function(x) place:set(tonumber(x)) end
  morf.ipc.arm = function(on) armed:set(on == "yes") end
]]

local function load() test.load { source = HOST, size = { 400, 300 } } test.settle(100) end

test.it("a carried control moves with the drag in its holder and springs home", function()
  load()
  test.press(80, 70)
  for i = 1, 6 do test.move(80 + i * 10, 70 + i * 5) test.advance(16) end
  test.advance(400)
  local s = test.ipc("state")
  test.truthy(s.active, "the drag did not start")
  test.eq(s.started, 1)
  test.near(s.tx, 60, 2) test.near(s.ty, 30, 2)
  test.release(140, 100) test.advance(800)
  s = test.ipc("state")
  test.eq(s.dropped, 1)
  test.near(s.tx, 0, 1) test.near(s.ty, 0, 1)
  test.eq(test.logs("error"), {})
end)

test.it("a carried control stays under the pointer while the layout moves its place", function()
  load()
  test.press(80, 70)
  for i = 1, 6 do test.move(80 + i * 10, 70) test.advance(16) end
  test.ipc("place", 120) test.advance(600)
  local s = test.ipc("state")
  test.near(s.x, 120, 1)
  test.near(s.x + s.tx, 40 + 60, 2)
  test.release(140, 70) test.advance(800)
end)

test.it("an unarmed carried control leaves its holder empty", function()
  load()
  test.truthy(test.get("tile").visible)
  test.ipc("arm", "no") test.advance(50)
  test.falsy(test.get("tile").visible)
  test.truthy(test.get("holder").visible)
end)
