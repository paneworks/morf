-- AdwAnimation, AdwTimedAnimation and AdwSpringAnimation, by their Adw
-- names, over morf.animation (a property target moves on the engine's
-- frames) and a timer (a callback target is called each tick). The curves
-- and the spring are morf-kit's (motion.rs).
--
--     local animation = require("lib.kit.animation")
--     local fade = animation.timed {
--       target = animation.property_target(node, "opacity"),
--       value_from = 0, value_to = 1, duration = 250, easing = "ease_out_cubic",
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
-- `repeat_count` 0 repeats for ever. With animations off (lib.kit.style),
-- `play` skips to the end, as libadwaita does, unless
-- `follow_enable_animations_setting = false`. Each property has `get_` and
-- `set_`; a spring's `calculate_value(ms)` and `calculate_velocity(ms)`
-- read it at any time. `spring_params_full(damping, mass, stiffness)`,
-- `timed_new` and `spring_new` take libadwaita's arguments.
local native = require("morf.kit.native")
local style = require("lib.kit.style")

local M = {}

M.easings = native.adw_easings()
M.states = { "idle", "paused", "playing", "finished" }
M.duration_infinite = -1
local TICK = 16

local CSS = { ease = { 0.25, 0.1, 0.25, 1 }, ease_in = { 0.42, 0, 1, 1 }, ease_out = { 0, 0, 0.58, 1 },
  ease_in_out = { 0.42, 0, 0.58, 1 } }

-- The engine's curve for an Adw easing, or nil when only samples draw it.
local function engine_curve(name)
  if name == "linear" then return "linear" end
  if CSS[name] then return CSS[name] end
  if name:find("elastic", 1, true) then return nil end
  return (name:gsub("^ease_", ""))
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

--- AdwEasing's curve `name` at `t`.
function M.ease(name, t) return native.adw_ease(name, t) end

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
    easing, duration, count = spec.easing or "ease_out_cubic", spec.duration or 250, spec.repeat_count or 1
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
  local elapsed, ticker, group = 0, nil, nil
  local a = { t = st }

  local function value_at(ms)
    if springy then return (native.spring_value(springy, math.min(ms, total))) end
    local finished = ms >= total
    local iteration = finished and (count - 1) or math.floor(ms / duration)
    local t = finished and 1 or (ms - iteration * duration) / duration
    if spec.alternate and iteration % 2 == 1 then t = 1 - t end
    if spec.reverse then t = 1 - t end
    return from + (to - from) * native.adw_ease(easing, t)
  end
  local function deliver(v)
    st.value = v
    if target.kind == "callback" then target.callback(v) end
  end
  local function stop_driving()
    if ticker then ticker:cancel() ticker = nil end
    if group then local g = group group = nil g:stop() end
  end
  local function finish()
    stop_driving()
    elapsed = total
    local v = total == math.huge and to or value_at(total)
    if springy and total ~= math.huge then v = springy.value_to end
    deliver(v)
    if target.kind == "property" then target.node[target.property] = v end
    st.state = "finished"
    if spec.on_done then spec.on_done() end
  end
  local function keyframes()
    local frames, length = {}, 0
    if springy then
      local values
      length, values = native.spring_curve(springy, TICK)
      for i, v in ipairs(values) do frames[i] = { at = math.min(1, (i - 1) * TICK / math.max(length, 1)), value = v } end
    else
      length = duration
      local n = math.max(2, math.ceil(duration / TICK))
      for i = 0, n do frames[#frames + 1] = { at = i / n, value = from + (to - from) * native.adw_ease(easing, i / n) } end
    end
    return frames, length
  end
  local function tick()
    ticker = morf.time.timer(TICK, function()
      elapsed = elapsed + TICK
      if elapsed >= total then
        if target.kind ~= "property" then finish() end
        return
      end
      deliver(value_at(elapsed))
    end, true)
  end
  local function drive()
    tick()
    if target.kind ~= "property" then return end
    local step = { node = target.node, property = target.property }
    local options = { on_finished = function(reason) if reason == "completed" and group then group = nil finish() end end }
    local curve = not springy and engine_curve(easing)
    if curve then
      local forward = not spec.reverse
      step.from, step.to = forward and from or to, forward and to or from
      step.duration, step.easing = duration, curve
      options.loops = count == 0 and "forever" or count
      options.alternate = spec.alternate == true
    else
      step.keyframes, step.duration = keyframes()
      if not springy then
        options.loops = count == 0 and "forever" or count
        options.alternate = spec.alternate == true
        if spec.reverse then
          for _, frame in ipairs(step.keyframes) do frame.value = from + to - frame.value end
        end
      end
    end
    options[1] = step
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
    drive()
  end
  function a.pause()
    if st.state ~= "playing" then return end
    if ticker then ticker:cancel() ticker = nil end
    if group then group:pause() end
    st.state = "paused"
  end
  function a.resume()
    if st.state ~= "paused" then return end
    st.state = "playing"
    if group then group:resume() end
    tick()
  end
  --- Jumps to the end and says it is done.
  function a.skip() if st.state ~= "finished" then finish() end end
  --- Back to the start, idle.
  function a.reset()
    stop_driving()
    elapsed = 0
    deliver(from)
    if target.kind == "property" then target.node[target.property] = from end
    st.state = "idle"
  end
  function a.state() return st.state end
  function a.value() return st.value end
  function a.elapsed() return elapsed end
  function a.estimated_duration() return total == math.huge and M.duration_infinite or total end
  a.get_estimated_duration = a.estimated_duration
  if springy then
    function a.velocity() return select(2, native.spring_value(springy, math.min(elapsed, total))) end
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
