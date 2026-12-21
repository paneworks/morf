-- A range slider: two handles on one track, `low` and `high` between
-- `from` (0) and `to` (100) -- a range (the Range archetype) holding a
-- pair.
--
--     local node, range = composites.range_slider { from = 0, to = 100, low = 20, high = 80,
--       on_value_changed = function(low, high) end }
--
-- A press moves the nearer handle there and a drag follows; the handles
-- never cross. The keys move the handle last pressed (their sense
-- following the text direction); Tab passes from the low handle to the
-- high one before focus leaves, Shift+Tab back. `step` (1) snaps.
-- `low` and `high` may be bindings; `on_value_changed(low, high)`
-- (`on_changed`) hears each change. The skin draws it
-- (`kit.skins.range_slider`). The handle: `get_low()`, `get_high()`,
-- `set_range(low, high)`. Ids: `<id>`, `<id>-low`, `<id>-high`.
local control = require("lib.kit.control")
local props = require("lib.kit.props")
local read = props.read

local M = {}

function M.make(spec)
  spec = spec or {}
  local lo_bound = spec.from or 0
  local hi_bound = spec.to or 100
  local step = spec.step or 1
  local changed = props.handler(spec, "on_value_changed", "on_changed")
  local low = spec.low or (lo_bound + (hi_bound - lo_bound) * 0.25)
  local high = spec.high or (lo_bound + (hi_bound - lo_bound) * 0.75)
  local function ends() local a, b = read(low), read(high) return math.min(a, b), math.max(a, b) end
  local bound = type(low) == "function" or type(high) == "function"
  local first, second = ends()
  local function whole(v) return math.tointeger(v) or v end
  local node, t, ctl = control.make("Range", "range_slider", {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = spec.width or 320, height = spec.height or 36, cursor = "pointer", enabled = spec.enabled,
    from = lo_bound, to = hi_bound, step = step, snap = step > 0 and "always" or "none",
    range = true,
    first = bound and function() return (ends()) end or first,
    second = bound and function() return select(2, ends()) end or second,
    accessible_name = spec.accessible_name or "Range slider",
    on_value_changed = function(a, b) if changed then changed(whole(a), whole(b)) end end,
  })

  local function set_range(a, b)
    ctl.configure("first", math.min(a, b))
    ctl.configure("second", math.max(a, b))
  end

  local handle = { node = node, set_range = set_range }
  function handle.get_low() return whole(t.first) end
  function handle.get_high() return whole(t.second) end
  props.keep(node, handle)
  return node, handle
end

return M
