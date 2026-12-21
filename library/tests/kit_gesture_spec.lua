-- Gestures (lib.kit.gesture) and the verbs they feed: a card swiped away
-- or let go short, a drawer dragged past its end, a list pulled past its
-- start, a skin restyling a swipe through its `dismiss` verb and a
-- drawer through its `drawer` verb, and a release landing at once with
-- motion reduced.
--
--     MORF_SPEC_FILTER=kit_gesture_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local gesture = require("lib.kit.gesture")
  local skin = require("lib.kit.skin")
  local default = require("lib.kit.skins.default")
  local dismissed, pulls, refreshes = {}, {}, 0
  local asked
  skin.define("leaning", { motion = {
    drawer = function(base, o)
      asked = o.property
      return base(o)
    end,
    dismiss = function(base, node, o)
      base(node, o)
      return gesture.pose(node, { rotation = o.offset / 10 }, o.release,
        ui.spring { stiffness = 400, damping_ratio = 1 })
    end,
  } }, { extends = "default" })

  local card = ui.MouseArea { id = "card", x = 50, y = 20, width = 300, height = 60 }
  local swipe = gesture.swipe(card, { ways = { right = true },
    on_dismiss = function(way) dismissed[#dismissed + 1] = way end })
  card.on_pressed = function(x, y) swipe.press(x, y) end
  card.on_dragged = function(x, y) swipe.drag(x, y) end
  card.on_released = function() swipe.release() end
  local still = ui.MouseArea { id = "still", x = 50, y = 320, width = 300, height = 60 }
  gesture.swipe(still, { ways = { right = true }, motion = default.make { reduced_motion = true, use = false }.motion })

  local flick = ui.Flickable { id = "list", x = 0, y = 0, width = 200, height = 200, clip = true,
    ui.MouseArea { width = 200, height = 600 } }
  local holder = ui.Item { x = 0, y = 100, width = 200, height = 200, flick }
  local finish
  gesture.overscroll(holder, { flick = flick, room = function() return 400 end,
    on_pull = function(fraction) pulls[#pulls + 1] = fraction end,
    on_refresh = function(done) refreshes = refreshes + 1 finish = done end })

  local open = morf.signal("spec.drawer.open", false)
  local drawer = ui.MouseArea { id = "drawer", x = 320, y = 100, width = 150, height = 200 }
  local axis = gesture.axis { node = drawer, property = "translate_x",
    out = function() return open:get() end, away = function() return -120 end }
  local start
  drawer.on_panned = function(phase, dx, _, vx)
    if phase == "begin" then start = axis.grab() end
    if phase == "begin" or phase == "update" then axis.drag(gesture.between(start + dx, -120, 0)) return true end
    local at = gesture.between(start + dx, -120, 0)
    open:set(at > -60 or vx > gesture.FLING)
    axis.release(phase == "end" and vx or 0)
    return true
  end

  ui.Item { width = 400, height = 400, card, holder, drawer, still }
  morf.ipc.card = function() return card.translate_x, card.opacity, card.rotation end
  morf.ipc.still = function() return still.translate_x end
  morf.ipc.dismissed = function() return table.concat(dismissed, ",") end
  morf.ipc.list = function() return flick.content_y end
  morf.ipc.pulls = function() return pulls[#pulls], #pulls, refreshes end
  morf.ipc.refreshed = function() finish() end
  morf.ipc.drawer = function() return drawer.translate_x, axis.arrived() end
  morf.ipc.use = function(name) skin.use(name) end
  morf.ipc.sheet = function()
    local sheet = ui.Item { width = 10, height = 10 }
    gesture.axis { node = sheet, property = "translate_y", out = function() return true end,
      away = function() return 100 end }
    return asked
  end
  morf.ipc.math = function()
    return gesture.band(90), gesture.between(-30, 0, 100, 60), gesture.between(50, 0, 100),
      gesture.fling(20, 500), gesture.fling(10, 900), gesture.release(10, 110, 50).velocity
  end
]==]

local function load()
  test.load { source = HOST, size = { 400, 400 } }
  test.advance(100)
end

-- A finger down at `x`, `y` and moved through `path` ({ dx, dy } from
-- there), 20 ms a step, held still a moment when `hold`.
local function touch(x, y, path, hold)
  test.touch("down", 0, x, y)
  local last = { 0, 0 }
  for _, step in ipairs(path) do
    test.advance(20)
    test.touch("move", 0, x + step[1], y + step[2])
    last = step
  end
  if hold then test.advance(80) end
  return function() test.touch("up", 0, x + last[1], y + last[2]) end
end

local function line(dx, dy, steps)
  local path = {}
  for i = 1, steps do path[i] = { dx * i / steps, dy * i / steps } end
  return path
end

test.it("bands, holds and flings by number", function()
  load()
  local band, below, inside, short, slow, velocity = test.ipc("math")
  test.eq(band, 45)
  test.near(below, -20, 1e-9)
  test.eq(inside, 50)
  test.eq(short, true)
  test.eq(slow, false)
  test.near(velocity, 0.5, 1e-9)
end)

test.it("a card swiped past its distance flies off and is dismissed", function()
  load()
  local lift = touch(100, 50, line(120, 0, 6))
  local x = test.ipc("card")
  test.near(x, 120, 1)
  lift()
  test.eq(test.ipc("dismissed"), "right")
  test.advance(48)
  local flying = test.ipc("card")
  test.truthy(flying > 120 and flying < 332, "flying: " .. flying)
  test.settle(2000)
  local gone, opacity = test.ipc("card")
  test.near(gone, 332, 0.01)
  test.eq(opacity, 0)
end)

test.it("a mouse drag past its distance dismisses the card too", function()
  load()
  test.drag({ 100, 50 }, { 220, 50 })
  test.eq(test.ipc("dismissed"), "right")
  test.settle(2000)
  test.near(test.ipc("card"), 332, 0.01)
end)

test.it("a card let go short of its distance springs back and stays", function()
  load()
  local lift = touch(100, 50, line(40, 0, 4), true)
  local held, opacity = test.ipc("card")
  test.near(held, 40, 1)
  test.truthy(opacity < 1 and opacity > 0.9, "opacity: " .. opacity)
  lift()
  test.advance(48)
  local back = test.ipc("card")
  test.truthy(back > 0 and back < 40, "on its way back: " .. back)
  test.settle(2000)
  local x, faded = test.ipc("card")
  test.near(x, 0, 0.01)
  test.near(faded, 1, 1e-6)
  test.eq(test.ipc("dismissed"), "")
end)

test.it("a card pulled back past rest the way it may not leave resists, then springs back", function()
  load()
  local path = { { 20, 0 } }
  for i = 1, 6 do path[#path + 1] = { 20 - i * 20, 0 } end
  local lift = touch(200, 50, path, true)
  local x = test.ipc("card")
  test.near(x, -100 / (1 + 100 / 24), 0.5)
  lift()
  test.settle(2000)
  test.near(test.ipc("card"), 0, 0.01)
  test.eq(test.ipc("dismissed"), "")
end)

test.it("a drawer dragged past its open end rubber-bands and settles open", function()
  load()
  local lift = touch(220, 200, line(150, 0, 10), true)
  test.advance(16)
  test.near(test.ipc("drawer"), 30 / (1 + 30 / 90), 0.5)
  lift()
  test.settle(2000)
  local x, arrived = test.ipc("drawer")
  test.near(x, 0, 0.01)
  test.eq(arrived, true)
end)

test.it("a list pulled past its start runs on elastically and settles back", function()
  load()
  local lift = touch(100, 150, line(0, 100, 10), true)
  test.near(test.ipc("list"), -100 / (1 + 100 / 120), 0.5)
  local fraction = test.ipc("pulls")
  test.near(fraction, (100 / (1 + 100 / 120)) / 64, 0.01)
  lift()
  test.advance(48)
  local settling = test.ipc("list")
  test.truthy(settling < 0 and settling > -54, "settling: " .. settling)
  test.settle(2000)
  test.near(test.ipc("list"), 0, 0.01)
  test.eq(test.ipc("pulls"), 0)
end)

test.it("a list pulled past the refresh distance holds there until refreshed", function()
  load()
  local lift = touch(100, 150, line(0, 160, 10), true)
  lift()
  test.settle(2000)
  local _, _, refreshes = test.ipc("pulls")
  test.eq(refreshes, 1)
  test.near(test.ipc("list"), -64, 0.01)
  test.ipc("refreshed")
  test.settle(2000)
  test.near(test.ipc("list"), 0, 0.01)
end)

test.it("a skin that replaces dismiss restyles the drag and the release", function()
  load()
  test.ipc("use", "leaning")
  local lift = touch(100, 50, line(40, 0, 4), true)
  local x, _, rotation = test.ipc("card")
  test.near(x, 40, 1)
  test.near(rotation, 4, 0.1)
  lift()
  test.advance(48)
  local _, _, turning = test.ipc("card")
  test.truthy(turning > 0 and turning < 4, "turning back: " .. turning)
  test.settle(2000)
  local back, _, upright = test.ipc("card")
  test.near(back, 0, 0.01)
  test.near(upright, 0, 0.01)
end)

test.it("with motion reduced a release lands at once", function()
  load()
  local lift = touch(100, 350, line(120, 0, 6))
  lift()
  test.near(test.ipc("still"), 332, 0.01)
end)

test.it("a drawer takes its spring from the skin's drawer verb", function()
  load()
  test.eq(test.ipc("sheet"), nil)
  test.ipc("use", "leaning")
  test.eq(test.ipc("sheet"), "translate_y")
end)
