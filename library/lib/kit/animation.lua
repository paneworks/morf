-- AdwAnimation, AdwTimedAnimation and AdwSpringAnimation, by their Adw
-- names, on the engine's motion. A property target is moved by
-- morf.animation.play with the engine's curve, or its spring as a curve; a
-- callback target is called from one shared morf.animation.ticker with the
-- same curves and spring (morf-kit's motion.rs over morf-scene).
--
--     local animation = require("lib.kit.animation")
--     local fade = animation.timed {
--       target = animation.property_target(node, "opacity"),
--       value_from = 0, value_to = 1, duration = 250, easing = "out_cubic",
--       repeat_count = 1, reverse = false, alternate = false,
--       on_done = function() end,
--     }
--     fade.play() fade.pause() fade.resume() fade.skip() fade.reset()
--     fade.state()        -- "idle", "paused", "playing", "finished"
--     fade.value()
--
--     animation.spring {
--       target = animation.callback_target(function(v) end),
--       value_from = 0, value_to = 100, initial_velocity = 0,
--       spring_params = animation.spring_params(1, 1, 300),   -- damping ratio, mass, stiffness
--       epsilon = 0.001, clamp = false,
--     }
--
-- `easing` is an engine curve name (`M.easings`, AdwEasing's members in its
-- order); AdwEasing's own names (`ease_out_cubic`) are aliases of them.
-- `repeat_count` 0 repeats for ever. With animations off (lib.kit.style),
-- `play` skips to the end, as libadwaita does, unless
-- `follow_enable_animations_setting = false`. Each property has `get_` and
-- `set_`; a spring's `calculate_value(ms)` and `calculate_velocity(ms)`
-- read it at any time. `spring_params_full(damping, mass, stiffness)`,
-- `timed_new` and `spring_new` take libadwaita's arguments. A spring
-- with `value_from` equal to `value_to` and an `initial_velocity` swings
-- out and back, as AdwSpringAnimation's does, on the ticker for a node too.
local native = require("morf.kit.native")
local style = require("lib.kit.style")

local M = {}

M.easings = native.easings()
M.states = { "idle", "paused", "playing", "finished" }
M.duration_infinite = -1
-- How long a spring that never settles runs on a node, in ms.
local FOREVER = 2 ^ 31

local known = {}
for _, name in ipairs(M.easings) do known[name] = true end

-- The engine's name for a curve, given it or AdwEasing's.
local function curve(name)
  if known[name] then return name end
  local engine = name:match("^ease_(.+)$")
  return engine and known[engine] and engine or name
end

-- The callback animations under way, and the one ticker that moves them.
local running, ticker = {}, nil
local function on_tick(ms)
  local now = {}
  for advance in pairs(running) do now[#now + 1] = advance end
  for _, advance in ipairs(now) do
    if running[advance] then advance(ms) end
  end
end
local function run(advance)
  running[advance] = true
  if not ticker then ticker = morf.animation.ticker(on_tick) end
end
local function halt(advance)
  running[advance] = nil
  if ticker and next(running) == nil then
    ticker:stop()
    ticker = nil
  end
end

function M.property_target(node, property)
  local t = { kind = "property", node = node, property = property }
  function t.get_object() return node end
  function t.get_property_name() return property end
  function t.get_pspec() return { name = property } end
  return t
end
M.property_target_new_for_pspec = function(node, pspec) return M.property_target(node, pspec.name or pspec) end
function M.callback_target(callback) return { kind = "callback", callback = callback } end
function M.none_target() return { kind = "none" } end
function M.spring_params(damping_ratio, mass, stiffness)
  local p = { damping_ratio = damping_ratio, mass = mass, stiffness = stiffness }
  p.damping = damping_ratio * 2 * math.sqrt(mass * stiffness)
  function p.get_damping_ratio() return p.damping_ratio end
  function p.get_damping() return p.damping end
  function p.get_mass() return p.mass end
  function p.get_stiffness() return p.stiffness end
  -- (Reference counting is Lua's own.)
  function p.ref() return p end
  function p.unref() end
  return p
end
--- adw_spring_params_new_full: by damping, not its ratio.
function M.spring_params_full(damping, mass, stiffness)
  return M.spring_params(damping / (2 * math.sqrt(mass * stiffness)), mass, stiffness)
end
--- The constructors by libadwaita's arguments.
function M.timed_new(widget, value_from, value_to, duration, target)
  return M.timed { widget = widget, value_from = value_from, value_to = value_to, duration = duration, target = target }
end
function M.spring_new(widget, value_from, value_to, spring_params, target)
  return M.spring { widget = widget, value_from = value_from, value_to = value_to, spring_params = spring_params,
    target = target }
end

--- The curve `name` (the engine's, or AdwEasing's) at `t`.
function M.ease(name, t) return native.ease(curve(name), t) end

--- libadwaita's lerp.
function M.lerp(a, b, t) return a + (b - a) * t end

local function spring_spec(spec)
  local p = spec.spring_params or {}
  return { damping_ratio = p.damping_ratio or 1, mass = p.mass or 1, stiffness = p.stiffness or 100,
    value_from = spec.value_from or 0, value_to = spec.value_to or 1, initial_velocity = spec.initial_velocity or 0,
    epsilon = spec.epsilon or 0.001, clamp = spec.clamp == true }
end

local function make(kind, spec)
  local target = spec.target or M.none_target()
  local from, to, easing, duration, count, springy, total
  -- What the spec says, read again after a setter changes it.
  local function recompute()
    from, to = spec.value_from or 0, spec.value_to or 1
    easing, duration, count = curve(spec.easing or "out_cubic"), spec.duration or 250, spec.repeat_count or 1
    springy = kind == "spring" and spring_spec(spec) or nil
    if springy then
      total = native.spring_duration(springy)
      if total < 0 then total = math.huge end
    else
      total = count == 0 and math.huge or duration * count
    end
  end
  recompute()
  local st = morf.state { state = "idle", value = from }
  local elapsed, group, advance = 0, nil, nil
  local a = { t = st }

  local function value_at(ms)
    if springy then return (native.spring_value(springy, math.min(ms, total))) end
    local finished = ms >= total
    local iteration = finished and (count - 1) or math.floor(ms / duration)
    local t = finished and 1 or (ms - iteration * duration) / duration
    if spec.alternate and iteration % 2 == 1 then t = 1 - t end
    if spec.reverse then t = 1 - t end
    return from + (to - from) * native.ease(easing, t)
  end
  -- A spring thrown from where it rests (no distance, a velocity): the
  -- engine's spring runs between two ends and cannot carry it, so the
  -- ticker moves even a node target.
  local function thrown()
    return springy ~= nil and springy.value_to == springy.value_from and springy.initial_velocity ~= 0
  end
  local function on_node() return target.kind == "property" and not thrown() end
  -- How far a node target's engine animation has gone, in ms.
  local function node_elapsed()
    local progress = morf.animation.progress(target.node, target.property)
    if not progress then return elapsed end
    return progress * (springy and total or duration)
  end
  local function deliver(v)
    st.value = v
    if target.kind == "callback" then target.callback(v)
    elseif target.kind == "property" and not on_node() then target.node[target.property] = v end
  end
  local function stop_driving()
    halt(advance)
    if group then local g = group group = nil g:stop() end
  end
  local function finish()
    stop_driving()
    elapsed = total
    local v = total == math.huge and to or value_at(total)
    if springy and total ~= math.huge then v = springy.value_to end
    deliver(v)
    if on_node() then target.node[target.property] = v end
    st.state = "finished"
    if spec.on_done then spec.on_done() end
  end
  advance = function(ms)
    elapsed = elapsed + ms
    if elapsed >= total then return finish() end
    deliver(value_at(elapsed))
  end
  -- The engine moves a node target: the curve, or the spring as a curve.
  local function drive_node()
    local step = { node = target.node, property = target.property }
    local options = { step, on_finished = function(reason)
      if reason == "completed" and group then group = nil finish() end
    end }
    if springy then
      local distance = springy.value_to - springy.value_from
      step.from, step.to = springy.value_from, springy.value_to
      step.duration = total == math.huge and FOREVER or total
      step.easing = { spring = { mass = springy.mass, stiffness = springy.stiffness,
        damping_ratio = springy.damping_ratio,
        velocity = distance ~= 0 and springy.initial_velocity / distance or 0 } }
    else
      local forward = not spec.reverse
      step.from, step.to = forward and from or to, forward and to or from
      step.duration, step.easing = duration, easing
      options.loops = count == 0 and "forever" or count
      options.alternate = spec.alternate == true
    end
    group = morf.animation.play(options)
  end

  --- Starts from the beginning, whatever it was doing.
  function a.play()
    stop_driving()
    elapsed = 0
    deliver(value_at(0))
    if (spec.follow_enable_animations_setting ~= false and not style.enable_animations()) or total == 0 then
      return finish()
    end
    st.state = "playing"
    if on_node() then drive_node() else run(advance) end
  end
  function a.pause()
    if st.state ~= "playing" then return end
    halt(advance)
    if group then
      elapsed = node_elapsed()
      group:pause()
      morf.animation.pause(target.node, target.property)
      st.value = target.node[target.property]
    end
    st.state = "paused"
  end
  function a.resume()
    if st.state ~= "paused" then return end
    st.state = "playing"
    if group then
      group:resume()
      morf.animation.resume(target.node, target.property)
    else
      run(advance)
    end
  end
  --- Jumps to the end and says it is done.
  function a.skip() if st.state ~= "finished" then finish() end end
  --- Back to the start, idle.
  function a.reset()
    stop_driving()
    elapsed = 0
    deliver(from)
    if on_node() then target.node[target.property] = from end
    st.state = "idle"
  end
  function a.state() return st.state end
  function a.value()
    if group and st.state == "playing" then return target.node[target.property] end
    return st.value
  end
  function a.elapsed()
    if group and st.state == "playing" then return node_elapsed() end
    return elapsed
  end
  function a.estimated_duration() return total == math.huge and M.duration_infinite or total end
  a.get_estimated_duration = a.estimated_duration
  if springy then
    function a.velocity() return select(2, native.spring_value(springy, math.min(a.elapsed(), total))) end
    a.get_velocity = a.velocity
    --- adw_spring_animation_calculate_value and _velocity: where the spring is, and how fast, at `ms`.
    function a.calculate_value(ms) return (native.spring_value(springy, ms)) end
    function a.calculate_velocity(ms) return select(2, native.spring_value(springy, ms)) end
  end
  -- AdwAnimation's, AdwTimedAnimation's and AdwSpringAnimation's properties.
  local FIELDS = { "value_from", "value_to", "duration", "easing", "repeat_count", "reverse", "alternate",
    "spring_params", "initial_velocity", "epsilon", "clamp", "follow_enable_animations_setting", "widget" }
  for _, field in ipairs(FIELDS) do
    a["get_" .. field] = function()
      if field == "follow_enable_animations_setting" then return spec[field] ~= false end
      return spec[field]
    end
    a["set_" .. field] = function(v) spec[field] = v recompute() end
  end
  function a.get_target() return target end
  function a.set_target(t) target = t or M.none_target() end
  a.get_state, a.get_value = a.state, a.value
  return a
end

function M.timed(spec) return make("timed", spec or {}) end
function M.spring(spec) return make("spring", spec or {}) end

return M
