-- The dial's Range: morf-kit's archetype written again in Lua, for
-- lib.kit.archetype.define (what `kit.archetype` registers). It keeps the
-- native's settings, signals, keys, slots and state fields, so every range
-- still works, and turns a knob: a press or drag on a square track sets
-- the value by its angle round the centre, `angle_from` (-135, from
-- twelve o'clock) through `angle_sweep` (270). A long track slides as a
-- slider does, `drag_mode = "vertical"` (a spin button) scrubs up and
-- down, and a `range` moves the handle nearer the press.
local real = require("morf.kit.native")

local function num(v, default) return type(v) == "number" and v or default end
local function span(s) return s.to - s.from end
local function fraction(s, v)
  local d = span(s)
  return d ~= 0 and (v - s.from) / d or 0
end
local function unit(a)
  local step = num(a.settings.step, 0)
  return step > 0 and step or math.abs(span(a.state)) / 100
end
local function page(a) return num(a.settings.page_step, math.abs(span(a.state)) / 10) end

-- Positions, drawn positions and the knob's angle, from the values.
local function sync(a)
  local s, set = a.state, a.settings
  local function shown(p)
    if set.inverted == true then p = 1 - p end
    if s.mirrored and set.orientation ~= "vertical" then p = 1 - p end
    return p
  end
  local p, p1, p2 = fraction(s, s.value), fraction(s, s.first), fraction(s, s.second)
  s.position, s.visual_position = p, shown(p)
  s.first_position, s.first_visual_position = p1, shown(p1)
  s.second_position, s.second_visual_position = p2, shown(p2)
  s.angle = num(set.angle_from, -135) + p * num(set.angle_sweep, 270)
end

-- `v` on a step and within the ends.
local function fit(a, v)
  local s, step = a.state, num(a.settings.step, 0)
  if step > 0 then v = s.from + math.floor((v - s.from) / step + 0.5) * step end
  return math.max(math.min(s.from, s.to), math.min(math.max(s.from, s.to), v))
end

-- The value (a range's active handle) set to `v`; `moved` when the user did it.
local function set(a, v, user)
  local s = a.state
  v = fit(a, v)
  if a.settings.range == true then
    local key = s.active_handle == 2 and "second" or "first"
    v = key == "first" and math.min(v, s.second) or math.max(v, s.first)
    if s[key] == v then return end
    s[key] = v
    sync(a)
    if user then a:raise("moved", s.first, s.second) end
    a:raise("value_changed", s.first, s.second)
    return
  end
  if s.value == v then return end
  s.value = v
  sync(a)
  if user then a:raise("moved", v) end
  a:raise("value_changed", v)
end

local function by(a, amount)
  local s = a.state
  local at = a.settings.range == true and (s.active_handle == 2 and s.second or s.first) or s.value
  set(a, at + (s.to < s.from and -amount or amount), true)
end

-- Where (x, y) on a `w` x `h` track puts the value, from 0 to 1: by the
-- angle round a square track's centre (past the sweep, the nearer end),
-- along a long one.
local function reach(a, x, y, w, h)
  local set_ = a.settings
  if math.abs(w - h) <= math.min(w, h) / 2 then
    local sweep = math.max(1, math.abs(num(set_.angle_sweep, 270)))
    local turned = (math.deg(math.atan(x - w / 2, h / 2 - y)) - num(set_.angle_from, -135)) % 360
    if turned <= sweep then return turned / sweep end
    return turned - sweep < (360 - sweep) / 2 and 1 or 0
  end
  local p = set_.orientation == "vertical" and y / math.max(h, 1) or x / math.max(w, 1)
  if set_.inverted == true then p = 1 - p end
  if a.state.mirrored and set_.orientation ~= "vertical" then p = 1 - p end
  return math.max(0, math.min(1, p))
end

local function at(a, p) return a.state.from + p * span(a.state) end

local STEPS = { Up = 1, Right = 1, Down = -1, Left = -1 }

return {
  settings = real.settings("Range"), signals = real.signals("Range"),
  keys = real.keys("Range"), slots = real.slots("Range"),
  state = { from = 0, to = 1, value = 0, first = 0, second = 1, position = 0, visual_position = 0,
    first_position = 0, second_position = 0, first_visual_position = 0, second_visual_position = 0,
    active_handle = 1, dragging = false, angle = -135 },
  configure = function(a, field, v)
    local s = a.state
    if (field == "from" or field == "to") and type(v) == "number" then
      s[field] = v
      s.value, s.first, s.second = fit(a, s.value), fit(a, s.first), fit(a, s.second)
    elseif (field == "first" or field == "second") and type(v) == "number" then
      s[field] = fit(a, v)
    elseif field == "value" and type(v) == "number" then
      local old = s.value
      s.value = fit(a, v)
      if s.value ~= old then a:raise("value_changed", s.value) end
    end
    sync(a)
  end,
  press = function(a, x, y, w, h)
    local s = a.state
    s.dragging = true
    if a.settings.drag_mode == "vertical" then
      a.grab = { y, fraction(s, s.value) }
      return
    end
    local p = reach(a, x, y, w, h)
    if a.settings.range == true then
      s.active_handle = math.abs(p - s.first_position) <= math.abs(p - s.second_position) and 1 or 2
    end
    set(a, at(a, p), true)
  end,
  drag = function(a, x, y, w, h)
    local grab = a.grab
    if grab then
      local moved = (grab[1] - y) / math.max(1, num(a.settings.drag_travel, 200))
      set(a, at(a, math.max(0, math.min(1, grab[2] + moved))), true)
    else
      set(a, at(a, reach(a, x, y, w, h)), true)
    end
  end,
  release = function(a)
    a.state.dragging, a.grab = false, nil
  end,
  key = function(a, name, modifiers)
    local s = a.state
    if a.settings.range == true and (name == "Tab" or name == "ISO_Left_Tab") then
      local back = name == "ISO_Left_Tab" or tostring(modifiers):find("shift", 1, true) ~= nil
      if back == (s.active_handle == 2) then
        s.active_handle = back and 1 or 2
        return true
      end
      return false
    end
    if modifiers ~= "" and modifiers ~= "shift" then return false end
    local step = STEPS[name]
    if step then
      if s.mirrored and a.settings.orientation ~= "vertical" and (name == "Left" or name == "Right") then step = -step end
      by(a, step * unit(a))
      return true
    end
    if name == "Page_Up" or name == "Page_Down" then by(a, name == "Page_Up" and page(a) or -page(a)) return true end
    if name == "Home" or name == "End" then set(a, name == "Home" and s.from or s.to, true) return true end
    return false
  end,
  pointer = function(a, kind, dx, dy)
    if kind ~= "wheel" then return end
    local step = num(a.settings.step, 0)
    by(a, -((dx or 0) + (dy or 0)) * (step > 0 and step or math.abs(span(a.state)) / 20))
  end,
  accessible = function(a) return { step = unit(a) } end,
  actions = {
    set_value = function(a, v)
      if type(v) ~= "number" then return false end
      set(a, v, true)
      return true
    end,
    increment = function(a) by(a, unit(a)) return true end,
    decrement = function(a) by(a, -unit(a)) return true end,
  },
  events = {
    set = function(a, v) if type(v) == "number" then set(a, v, true) end end,
    increase = function(a) by(a, unit(a)) end,
    decrease = function(a) by(a, -unit(a)) end,
    typed = function(a, text)
      local v = tonumber(text)
      if v then set(a, v, true) else a:raise("invalid", text) end
    end,
  },
}
