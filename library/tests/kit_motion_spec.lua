-- Motion by libadwaita's names (lib.kit.animation over morf-kit's
-- motion.rs, on the engine's curves and spring) and the swipe tracker
-- (lib.kit.swipe over swipe.rs): timed and spring animations on a callback
-- and a property, a kit spring against an engine spring, and a navigation
-- view swiped back on the default skin.
--
--     MORF_SPEC_FILTER=kit_motion_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local animation = require("lib.kit.animation")
  local box = ui.Rect { id = "box", x = 0, y = 0, width = 40, height = 40, opacity = 0, color = "#3584e4" }
  local nav_node, nav = w.navigation_view { id = "nav", x = 0, y = 60, width = 300, height = 200, current = "home",
    pages = { home = function() return w.button { id = "home-button", width = 100, height = 30, label = "Home" } end,
      sound = function() return w.button { id = "sound-button", width = 100, height = 30, label = "Sound" } end } }
  local engine_box = ui.Rect { id = "engine-box", x = 0, y = 280, width = 10, height = 10,
    behavior = { rotation = ui.spring { stiffness = 400, damping_ratio = 0.5 } } }
  local kit_box = ui.Rect { id = "kit-box", x = 20, y = 280, width = 10, height = 10 }
  local curve_box = ui.Rect { id = "curve-box", x = 40, y = 280, width = 10, height = 10 }
  local thrown_box = ui.Rect { id = "thrown-box", x = 60, y = 280, width = 10, height = 10, rotation = 50 }
  ui.Item { width = 400, height = 300, box, nav_node, engine_box, kit_box, curve_box, thrown_box }
  local seen, done = {}, 0
  local timed = animation.timed { target = animation.callback_target(function(v) seen[#seen + 1] = v end),
    value_from = 0, value_to = 10, duration = 200, easing = "in_out_cubic", on_done = function() done = done + 1 end }
  local fade = animation.timed { target = animation.property_target(box, "opacity"), value_from = 0, value_to = 1,
    duration = 160, easing = "out_elastic" }
  local kit_spring = animation.spring { target = animation.property_target(kit_box, "rotation"), value_from = 0,
    value_to = 100, spring_params = animation.spring_params(0.5, 1, 400) }
  local thrown = animation.spring { target = animation.property_target(thrown_box, "rotation"), value_from = 50,
    value_to = 50, initial_velocity = 600, spring_params = animation.spring_params(0.5, 1, 400) }
  local kit_curve = animation.timed { target = animation.property_target(curve_box, "rotation"), value_from = 0,
    value_to = 100, duration = 400, easing = "out_back" }
  local timers, tickers = 0, 0
  local timer, ticker = morf.time.timer, morf.animation.ticker
  morf.time.timer = function(...) timers = timers + 1 return timer(...) end
  morf.animation.ticker = function(...) tickers = tickers + 1 return ticker(...) end
  local looped = animation.timed { value_from = 0, value_to = 1, duration = 100, repeat_count = 3, alternate = true }
  local spring = animation.spring { value_from = 0, value_to = 100, spring_params = animation.spring_params(1, 1, 400) }
  local wobbly = animation.spring { value_from = 0, value_to = 1, spring_params = animation.spring_params(0.2, 1, 400) }
  morf.ipc.play = function() seen = {} timed.play() return timed.state() end
  morf.ipc.timed = function() return timed.state(), timed.value(), done, #seen end
  morf.ipc.pause = function() timed.pause() return timed.state(), timed.value() end
  morf.ipc.resume = function() timed.resume() return timed.state() end
  morf.ipc.skip = function() timed.skip() return timed.state(), timed.value(), done end
  morf.ipc.reset = function() timed.reset() return timed.state(), timed.value() end
  morf.ipc.fade = function() timers, tickers = 0, 0 fade.play() end
  morf.ipc.clocks = function() return timers, tickers end
  morf.ipc.both = function() tickers = 0 timed.play() spring.play() return tickers end
  morf.ipc.springs = function() kit_spring.play() engine_box.rotation = 100 end
  morf.ipc.curve = function() kit_curve.play() end
  morf.ipc.thrown = function() thrown.play() end
  morf.ipc.thrown_state = function() return thrown.state(), thrown.value() end
  morf.ipc.looped = function() looped.play() return looped.estimated_duration() end
  morf.ipc.looped_state = function() return looped.state(), looped.value() end
  morf.ipc.spring = function() spring.play() return spring.estimated_duration() end
  morf.ipc.spring_state = function() return spring.state(), spring.value() end
  morf.ipc.wobbly = function() return wobbly.estimated_duration() > spring.estimated_duration() end
  morf.ipc.ease = function(name, t) return animation.ease(name, t) end
  morf.ipc.lerp = function(a, b, t) return animation.lerp(a, b, t) end
  morf.ipc.easings = function() return #animation.easings end
  morf.ipc.push = function(p) nav.push(p) end
  morf.ipc.current = function() return nav.t.current, nav.t.depth end
]]

local function load() test.load { source = HOST, size = { 400, 300 } } test.settle(50) end

test.it("a timed animation eases its value to the end and says so once", function()
  load()
  test.eq(test.ipc("play"), "playing")
  test.advance(100) test.settle(0)
  local state, value = test.ipc("timed")
  test.eq(state, "playing")
  test.truthy(value > 2 and value < 8, tostring(value))
  test.advance(200) test.settle(0)
  local finished, last, done, frames = test.ipc("timed")
  test.eq(finished, "finished")
  test.eq(last, 10)
  test.eq(done, 1)
  test.truthy(frames >= 5, tostring(frames))
end)

test.it("pause holds the value, resume goes on, skip ends it, reset starts over", function()
  load()
  test.ipc("play")
  test.advance(64) test.settle(0)
  local state, held = test.ipc("pause")
  test.eq(state, "paused")
  test.advance(300) test.settle(0)
  test.eq(select(2, test.ipc("timed")), held)
  test.eq(test.ipc("resume"), "playing")
  local skipped, value, done = test.ipc("skip")
  test.eq(skipped, "finished")
  test.eq(value, 10)
  test.eq(done, 1)
  local idle, start = test.ipc("reset")
  test.eq(idle, "idle")
  test.eq(start, 0)
end)

test.it("a property target moves the node, elastic easing included, with no Lua clock", function()
  load()
  test.ipc("fade")
  test.advance(400) test.settle(50)
  test.truthy(math.abs(test.get("box").opacity - 1) < 1e-6, tostring(test.get("box").opacity))
  local timers, tickers = test.ipc("clocks")
  test.eq(timers, 0)
  test.eq(tickers, 0)
end)

test.it("callback animations share one ticker", function()
  load()
  test.eq(test.ipc("both"), 1)
end)

test.it("a property target follows the engine's curve frame by frame", function()
  load()
  test.ipc("curve")
  for frame = 1, 6 do
    test.advance(16)
    test.near(test.get("curve-box").rotation, 100 * test.ipc("ease", "out_back", frame * 16 / 400), 1e-3)
  end
end)

test.it("a kit spring on a node and an engine spring with its settings trace one path", function()
  load()
  test.ipc("springs")
  for _ = 1, 15 do
    test.advance(16)
    test.near(test.get("kit-box").rotation, test.get("engine-box").rotation, 1e-2)
  end
  test.settle(1000)
  test.near(test.get("kit-box").rotation, 100, 1e-9)
end)

test.it("a kit spring on a node thrown from where it rests moves and comes back", function()
  load()
  test.ipc("thrown")
  test.advance(48) test.settle(0)
  local moved = test.get("thrown-box").rotation
  test.truthy(moved > 55, tostring(moved))
  test.near(select(2, test.ipc("thrown_state")), moved, 1e-6)
  test.settle(1500)
  test.eq(test.ipc("thrown_state"), "finished")
  test.near(test.get("thrown-box").rotation, 50, 1e-9)
end)

test.it("repeats count in the duration and an odd alternate count ends at value_to", function()
  load()
  test.eq(test.ipc("looped"), 300)
  test.advance(400) test.settle(0)
  local state, value = test.ipc("looped_state")
  test.eq(state, "finished")
  test.eq(value, 1)
end)

test.it("a spring settles on its target and a loose one takes longer", function()
  load()
  local duration = test.ipc("spring")
  test.truthy(duration > 100 and duration < 1000, tostring(duration))
  test.advance(duration + 100) test.settle(0)
  local state, value = test.ipc("spring_state")
  test.eq(state, "finished")
  test.eq(value, 100)
  test.truthy(test.ipc("wobbly"))
end)

test.it("easings carry Adw's names and lerp is a straight line", function()
  load()
  test.eq(test.ipc("easings"), 35)
  test.eq(test.ipc("ease", "linear", 0.25), 0.25)
  test.truthy(test.ipc("ease", "out_back", 0.6) > 1)
  test.eq(test.ipc("ease", "ease_out_back", 0.6), test.ipc("ease", "out_back", 0.6))
  test.truthy(math.abs(test.ipc("ease", "ease", 0.5) - 0.8024) < 0.01)
  test.eq(test.ipc("lerp", 10, 20, 0.5), 15)
end)

test.it("a navigation view on the default skin swipes back to the page under it", function()
  load()
  test.ipc("push", "sound") test.settle(500)
  test.eq(test.ipc("current"), "sound")
  test.swipe({ 40, 160 }, { 240, 160 }, { duration = 120 })
  test.settle(600)
  local current, depth = test.ipc("current")
  test.eq(current, "home")
  test.eq(depth, 1)
  test.truthy(test.get("home-button").visible)
end)

test.it("a short slow swipe springs back and keeps the page", function()
  load()
  test.ipc("push", "sound") test.settle(500)
  test.touch("down", 0, 40, 160)
  for step = 1, 10 do test.advance(40) test.touch("move", 0, 40 + step * 6, 160) end
  test.settle(0)
  test.truthy(test.get("sound-button").x > 30, "the page follows the finger")
  test.advance(200)
  test.touch("up", 0, 100, 160)
  test.settle(600)
  test.eq(test.ipc("current"), "sound")
  test.truthy(test.get("sound-button").visible)
end)

test.it("a spinner keeps turning with motion reduced, as AdwSpinner does", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    local kit = require("lib.kit.skins.default").make { reduced_motion = true }
    package.loaded.kit = kit
    local w = require("lib.kit.widgets")
    local on = morf.signal("spec.spinner.on", true)
    local spinner = w.spinner { id = "sp", size = 32, active = function() return on:get() end }
    morf.ipc.turn = function() return spinner.rotation or 0 end
    morf.ipc.stop = function() on:set(false) end
    return ui.Item { width = 100, height = 100, spinner }
  ]==], size = { 100, 100 } }
  test.settle(50)
  local first = test.ipc("turn")
  test.advance(300)
  local later = test.ipc("turn")
  test.ne(later, first, "it turns")
  test.ipc("stop") test.settle(20)
  local stopped = test.ipc("turn")
  test.advance(300)
  test.eq(test.ipc("turn"), stopped, "stopped, it stands")
end)
