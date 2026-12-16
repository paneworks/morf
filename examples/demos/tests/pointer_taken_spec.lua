-- A press the compositor takes over mid-drag (a drag out, a window move or
-- resize): the pointer leaves the surface and its release goes elsewhere.
local test = morf.test

local SOURCE = [[
  local ui = require("morf.ui")
  local seen = { dragged = 0, finished = 0, released = 0, clicked = 0 }
  local area = ui.MouseArea { width = 200, height = 100,
    on_dragged = function() seen.dragged = seen.dragged + 1 end,
    on_drag_finished = function() seen.finished = seen.finished + 1 end,
    on_released = function() seen.released = seen.released + 1 end,
    on_clicked = function() seen.clicked = seen.clicked + 1 end }
  morf.ipc.seen = function()
    return ("dragged %d finished %d released %d clicked %d pressed %s"):format(seen.dragged,
      seen.finished, seen.released, seen.clicked, tostring(area.pressed))
  end
  ui.Item { width = 400, height = 300, area }
]]

local function load() test.load { source = SOURCE, size = { 400, 300 } } test.settle(30) end

test.it("a drag the pointer leaves mid-press ends there, and clicks nothing", function()
  load()
  test.press(40, 40) test.move(80, 40) test.move(120, 40)
  test.eq(test.ipc("seen"), "dragged 2 finished 0 released 0 clicked 0 pressed true")
  test.leave()
  test.eq(test.ipc("seen"), "dragged 2 finished 1 released 1 clicked 0 pressed false")
  test.move(150, 60)
  test.eq(test.ipc("seen"), "dragged 2 finished 1 released 1 clicked 0 pressed false",
    "the pointer came back with no button held and still dragged")
end)

test.it("a press the pointer leaves before it drags is no click either", function()
  load()
  test.press(40, 40) test.leave()
  test.eq(test.ipc("seen"), "dragged 0 finished 0 released 1 clicked 0 pressed false")
  test.click(60, 60)
  test.eq(test.ipc("seen"), "dragged 0 finished 0 released 2 clicked 1 pressed false")
end)
