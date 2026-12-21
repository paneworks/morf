-- The one switch for motion (lib.kit.motion): the appearance's `speed`,
-- `motion` preset and reduced motion, applied live -- the engine's clock
-- running a behavior faster or landing it, a kit's springs restyled in
-- place -- without rebuilding anything.
--
--     MORF_SPEC_FILTER=kit_motion_style_spec cargo test -p morf --test lua_specs

local test = morf.test

local ROOT = "/tmp/morf-motion-style-spec-" .. tostring(morf.process_id)

local HOST = [[
  local ui = require("morf.ui")
  local appearance = require("lib.kit.appearance")
  local motion = require("lib.kit.motion")
  local kit = require("lib.kit.skins.default").make { use = false }
  local fixed = require("lib.kit.skins.default").make { use = false, reduced_motion = false }
  local fade = ui.Rect { id = "fade", width = 10, height = 10, color = "#000000",
    behavior = { opacity = { duration = 200, easing = "linear" } } }
  ui.Item { width = 100, height = 100, fade }
  morf.ipc.set = function(name, value) appearance.override(name, value) end
  morf.ipc.speed = function() return morf.animation.speed() end
  morf.ipc.fade = function(to) fade.opacity = to end
  morf.ipc.opacity = function() return fade.opacity end
  morf.ipc.style = function()
    local s = motion.style()
    return s.preset, s.speed, s.reduced, s.rate
  end
  morf.ipc.spring = function()
    local s = kit.tokens.motion.spring
    return s.duration or -1, s.stiffness or 0, s.damping or 0, kit.theme.reduced, kit.theme.duration.small
  end
  morf.ipc.fixed = function() return fixed.theme.reduced end
  morf.ipc.styled = function(preset, damping)
    local s = motion.styled({ kind = "spring", mass = 1, stiffness = 400, damping = damping },
      { bounce = motion.PRESETS[preset].bounce })
    return s.damping
  end
]]

local function load()
  morf.fs.remove(ROOT, { recursive = true })
  morf.fs.mkdir(ROOT .. "/home/morf", { parents = true })
  test.load { source = HOST, size = { 100, 100 },
    env = { XDG_CONFIG_HOME = ROOT .. "/home", XDG_CONFIG_DIRS = ROOT .. "/etc" } }
  test.settle(50)
end

-- The fade's opacity `ms` after it is asked to go from 1 to 0.
local function faded_after(ms)
  test.ipc("fade", 1)
  test.settle(400)
  test.ipc("fade", 0)
  test.advance(ms)
  return test.ipc("opacity")
end

test.it("balanced at speed 1 runs motion as written", function()
  load()
  local preset, speed, reduced, rate = test.ipc("style")
  test.eq(preset, "balanced")
  test.eq(speed, 1)
  test.eq(reduced, false)
  test.eq(rate, 1)
  test.eq(test.ipc("speed"), 1)
  test.near(faded_after(100), 0.5, 0.06)
end)

test.it("a speed of 2 covers the same motion in half the time", function()
  load()
  test.ipc("set", "speed", 2)
  test.settle(16)
  test.eq(test.ipc("speed"), 2)
  test.near(faded_after(100), 0, 0.01)
  test.near(faded_after(50), 0.5, 0.06)
end)

test.it("a preset sets the clock's tempo and restyles the kit's springs in place", function()
  load()
  local _, stiffness, balanced = test.ipc("spring")
  test.ipc("set", "motion", "playful")
  test.settle(16)
  test.eq(test.ipc("speed"), 1.25)
  local _, playful_stiffness, playful = test.ipc("spring")
  test.eq(playful_stiffness, stiffness)
  test.truthy(playful < balanced, "playful bounces more: " .. playful .. " < " .. balanced)
  test.ipc("set", "motion", "calm")
  test.settle(16)
  test.eq(test.ipc("speed"), 0.8)
  local _, _, calm = test.ipc("spring")
  test.near(calm, balanced, 1e-9)
  test.near(test.ipc("styled", "calm", 40), 40, 1e-9)
  test.near(test.ipc("styled", "calm", 20), 0.7 * 40, 1e-9)
  test.near(test.ipc("styled", "playful", 20), 0.32 * 40, 1e-9)
  test.near(test.ipc("styled", "playful", 4), 4, 1e-9)
end)

test.it("with motion reduced everything lands at once, and comes back after", function()
  load()
  test.ipc("set", "reduce_motion", true)
  test.settle(16)
  test.eq(test.ipc("speed"), 0)
  test.near(faded_after(16), 0, 1e-9)
  local duration, _, _, reduced, small = test.ipc("spring")
  test.eq(duration, 0)
  test.eq(reduced, true)
  test.eq(small, 0)
  test.eq(test.ipc("fixed"), false)
  test.ipc("set", "reduce_motion", nil)
  test.settle(16)
  local again, _, _, moving = test.ipc("spring")
  test.eq(again, -1)
  test.eq(moving, false)
  test.near(faded_after(100), 0.5, 0.06)
end)
