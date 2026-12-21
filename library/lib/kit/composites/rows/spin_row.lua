-- AdwSpinRow: a row with a spin button at its end; `value` (a number or a
-- binding), `from`, `to`, `step`, `page_step`, `digits`, `climb_rate`,
-- `numeric`, `snap_to_ticks` (false unless true), `update_policy`
-- (`"always"` or `"if_valid"`), `wrap` (`wrapped` too) with
-- `on_wrapped()` when a step goes round, `on_value_changed(value)`, `spin_width`,
-- `output(v)` (`on_output`, or `format`) writing the value and `input(text)`
-- (`on_input`) reading typed text (nil refuses it), `adjustment` (`{ value, lower, upper,
-- step_increment, page_increment }`). The handle adds `get_value()`, `set_value(v)`,
-- `set_range`, `get_adjustment`, `set_adjustment`, `configure(adjustment,
-- climb_rate, digits)`, `set_digits`, `set_climb_rate`, `update()` to
-- the frame's.
local range = require("lib.kit.archetypes.range")
local rows = require("lib.kit.composites.rows")
local props = require("lib.kit.props")

-- A GtkAdjustment: `{ value, lower, upper, step_increment, page_increment }`.
local function adjusted(spec)
  local a = spec.adjustment
  if not a then return end
  spec.from, spec.to = a.lower or spec.from, a.upper or spec.to
  spec.step, spec.page_step = a.step_increment or spec.step, a.page_increment or spec.page_step
  if spec.value == nil then spec.value = a.value end
end

local M = {}

function M.make(spec)
  spec = spec or {}
  local value_changed = props.handler(spec, "on_value_changed", "on_changed")
  adjusted(spec)
  local value = morf.signal(rows.key(spec, "spin"), tonumber(rows.get(spec.value)) or spec.from or 0)
  local wraps = spec.wrap
  if wraps == nil then wraps = spec.wrapped end
  local bounds = { from = spec.from or 0, to = spec.to or 100, step = spec.step or 1,
    page_step = spec.page_step or 10, digits = spec.digits or 0, climb_rate = spec.climb_rate or 0,
    numeric = spec.numeric == true, wrap = wraps == true, update_policy = spec.update_policy or "always",
    snap_to_ticks = spec.snap_to_ticks == true }
  local digits_sig = morf.signal(rows.key(spec, "digits"), bounds.digits)
  local function current()
    if type(spec.value) == "function" then return tonumber(spec.value()) or 0 end
    return value:get()
  end
  local SW = spec.spin_width or 136
  local spin, _, ctl = range.make_control("spin_button", { id = spec.id and (spec.id .. "-value") or nil, width = SW, height = 34,
    variant = "row",
    from = bounds.from, to = bounds.to, step = bounds.step, page_step = bounds.page_step,
    digits = function() return digits_sig:get() end, climb_rate = bounds.climb_rate,
    numeric = bounds.numeric, wrap = bounds.wrap, update_policy = bounds.update_policy,
    snap = bounds.snap_to_ticks and "always" or "none",
    format = spec.on_output or spec.output or spec.format, input = spec.on_input or spec.input,
    value = current, accessible_name = spec.title,
    on_wrapped = spec.on_wrapped,
    on_moved = function(v)
      value:set(v)
      if value_changed then value_changed(v) end
    end })
  local node, frame = rows.frame(spec, { suffix = spin })
  frame.get_value, frame.set_value = current, function(v) value:set(v) end
  --- GtkSpinButton's range: the value kept inside it.
  function frame.set_range(lo, hi)
    bounds.from, bounds.to = lo, hi
    ctl.configure("from", lo)
    ctl.configure("to", hi)
    local v = current()
    if v < lo then frame.set_value(lo) elseif v > hi then frame.set_value(hi) end
  end
  function frame.get_range() return bounds.from, bounds.to end
  function frame.get_adjustment()
    return { value = current(), lower = bounds.from, upper = bounds.to, step_increment = bounds.step,
      page_increment = bounds.page_step, page_size = 0 }
  end
  function frame.set_adjustment(a)
    bounds.step, bounds.page_step = a.step_increment or bounds.step, a.page_increment or bounds.page_step
    ctl.configure("step", bounds.step)
    ctl.configure("page_step", bounds.page_step)
    frame.set_range(a.lower or bounds.from, a.upper or bounds.to)
    if a.value then frame.set_value(a.value) end
  end
  --- adw_spin_row_configure: the adjustment, the climb rate and the digits at once.
  function frame.configure(a, climb_rate, digits)
    if a then frame.set_adjustment(a) end
    if climb_rate then bounds.climb_rate = climb_rate ctl.configure("climb_rate", climb_rate) end
    if digits then bounds.digits = digits digits_sig:set(digits) end
  end
  function frame.set_digits(d) bounds.digits = d digits_sig:set(d) end
  function frame.get_digits() return bounds.digits end
  function frame.set_climb_rate(r) bounds.climb_rate = r ctl.configure("climb_rate", r) end
  function frame.get_climb_rate() return bounds.climb_rate end
  for _, field in ipairs { "numeric", "wrap", "update_policy", "snap_to_ticks" } do
    frame["get_" .. field] = function() return bounds[field] end
    frame["set_" .. field] = function(v)
      bounds[field] = v
      if field == "snap_to_ticks" then ctl.configure("snap", v and "always" or "none")
      else ctl.configure(field, v) end
    end
  end
  function frame.set_increments(step, page)
    bounds.step, bounds.page_step = step, page or bounds.page_step
    ctl.configure("step", bounds.step)
    ctl.configure("page_step", bounds.page_step)
  end
  --- adw_spin_row_update: the value again, from what was typed, as Return would.
  function frame.update()
    local v = math.max(bounds.from, math.min(bounds.to, current()))
    frame.set_value(v)
  end
  return node, frame
end

return M
