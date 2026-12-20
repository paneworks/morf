-- A stepped easing (CSS steps()) holds its value between equal jumps, in a
-- group, with `jump = "start"`, and in a behavior.
--
--     MORF_SPEC_FILTER=motion_steps_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local node = ui.Rect { id = "mover", width = 10, height = 10, color = "#ffffff" }
  morf.ipc.play = function(easing, to)
    node.x = 0
    morf.animation.play { { node = node, property = "x", to = to, duration = 400, easing = easing } }
  end
  local held = ui.Rect { id = "held", y = 20, width = 10, height = 10, color = "#ffffff",
    behavior = { x = { duration = 300, easing = "steps(3, end)" } } }
  ui.Item { width = 200, height = 60, node, held }
  morf.ipc.step = function(to) held.x = to end
]==]

local function x() return test.get("mover").x end

test.it("holds between four jumps at the end of each quarter", function()
  test.load { source = HOST, size = { 200, 60 } }
  test.settle(100)
  test.ipc("play", "steps(4)", 100)
  test.advance(16)
  test.eq(x(), 0)
  test.advance(100)
  test.eq(x(), 25)
  test.advance(120)
  test.eq(x(), 50)
  test.advance(300)
  test.eq(x(), 100)
end)

test.it("jumps at the start of each interval with jump = start", function()
  test.load { source = HOST, size = { 200, 60 } }
  test.settle(100)
  test.ipc("play", { steps = 2, jump = "start" }, 80)
  test.advance(32)
  test.eq(x(), 40)
  test.advance(240)
  test.eq(x(), 80)
end)

test.it("steps a behavior's writes", function()
  test.load { source = HOST, size = { 200, 60 } }
  test.settle(100)
  test.ipc("step", 90)
  test.advance(16)
  test.eq(test.get("held").x, 0)
  test.advance(120)
  test.eq(test.get("held").x, 30)
  test.advance(300)
  test.eq(test.get("held").x, 90)
end)
