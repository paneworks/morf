-- AdwSpinRow: a row with a spin button at its end; `value` (a number or a
-- binding), `from`, `to`, `step`, `page_step`, `digits`, `climb_rate`,
-- `numeric`, `snap_to_ticks` (true unless false), `update_policy`
-- (`"always"` or `"if_valid"`), `wrap` (`wrapped` too) with
-- `on_wrapped()` when a step goes round, `on_changed(value)`, `spin_width`,
-- `output(v)` (or `format`) writing the value and `input(text)` reading
-- typed text (nil refuses it). The handle adds `value()` and `set(v)` to
-- the frame's.
local widgets = require("lib.kit.widgets")
local rows = require("lib.kit.composites.rows")

return function(spec)
  spec = spec or {}
  local value = morf.signal(rows.key(spec, "spin"), tonumber(rows.get(spec.value)) or spec.from or 0)
  local function current()
    if type(spec.value) == "function" then return tonumber(spec.value()) or 0 end
    return value:get()
  end
  local SW = spec.spin_width or 150
  local wraps = spec.wrap
  if wraps == nil then wraps = spec.wrapped end
  local spin = widgets.spin_button { id = spec.id and (spec.id .. "-value") or nil, width = SW, height = 34,
    variant = "row",
    from = spec.from or 0, to = spec.to or 100, step = spec.step or 1, page_step = spec.page_step,
    digits = spec.digits, climb_rate = spec.climb_rate, numeric = spec.numeric, wrap = wraps,
    update_policy = spec.update_policy, snap = spec.snap_to_ticks == false and "none" or "always",
    format = spec.output or spec.format, input = spec.input,
    value = current, accessible_name = spec.title,
    on_wrapped = spec.on_wrapped,
    on_moved = function(v)
      value:set(v)
      if spec.on_changed then spec.on_changed(v) end
    end }
  local node, frame = rows.frame(spec, { suffix = spin })
  frame.value, frame.set = current, function(v) value:set(v) end
  return node, frame
end
