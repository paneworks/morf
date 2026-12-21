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
-- (`on_changed`) hears each change. The handle: `get_low()`,
-- `get_high()`, `set_range(low, high)`. Ids: `<id>`, `<id>-low`,
-- `<id>-high`.
local morf = require("morf")
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local control = require("lib.kit.control")
local props = require("lib.kit.props")
local read = props.read

local M = {}

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 320
  local H = spec.height or 36
  local K = 20
  local TR = 4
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
    width = W, height = H, cursor = "pointer", enabled = spec.enabled,
    from = lo_bound, to = hi_bound, step = step, snap = step > 0 and "always" or "none",
    range = true, handle_size = K,
    first = bound and function() return (ends()) end or first,
    second = bound and function() return select(2, ends()) end or second,
    accessible_name = spec.accessible_name or "Range slider",
    on_value_changed = function(a, b) if changed then changed(whole(a), whole(b)) end end,
    on_key_pressed = function(_, _, modifiers, _, name)
      if name ~= "Tab" and name ~= "ISO_Left_Tab" then return false end
      if name == "ISO_Left_Tab" or tostring(modifiers or ""):find("shift", 1, true) then
        morf.focus.previous()
      else
        morf.focus.next()
      end
      return true
    end,
  })
  node.tab_navigation = false

  local function set_range(a, b)
    ctl.configure("first", math.min(a, b))
    ctl.configure("second", math.max(a, b))
  end

  local function track_w() return math.max(1, read(W) - K) end
  local function at(which) return (which == "low" and t.first_visual_position or t.second_visual_position) * track_w() end
  local function active(which) return t.active_handle == (which == "low" and 1 or 2) end
  local function knob_radius()
    local br = tokens.shape("button_radius") or 9
    return br <= 2 and br or (K / 2)
  end
  local function knob(which)
    return ui.Rect {
      id = spec.id and (spec.id .. "-" .. which) or nil,
      x = function() return at(which) end,
      y = (H - K) / 2,
      width = K, height = K, radius = knob_radius,
      color = tokens.role("knob"),
      border_width = function() return active(which) and (t.dragging or t.visual_focus) and 2 or 1 end,
      border_color = function()
        if active(which) and t.visual_focus then return tokens.role("focus")() end
        if active(which) and t.dragging then return tokens.color("accent_bg")() end
        return tokens.color("window_fg")():alpha(style.dark() and 0.25 or 0.22)
      end,
      shadow_color = function() return tokens.role("shade")():alpha(style.dark() and 0.35 or 0.14) end,
      shadow_blur = 4, shadow_offset_y = 1,
    }
  end
  for _, child in ipairs {
    ui.Rect { x = K / 2, y = (H - TR) / 2, width = track_w, height = TR, radius = TR / 2,
      color = tokens.role("track") },
    ui.Rect {
      x = function() return K / 2 + math.min(at("low"), at("high")) end,
      y = (H - TR) / 2,
      width = function() return math.abs(at("high") - at("low")) end,
      height = TR, radius = TR / 2, color = tokens.color("accent_bg"),
    },
    knob("low"),
    knob("high"),
  } do ui.reparent(child, node) end

  local handle = { node = node, set_range = set_range }
  function handle.get_low() return whole(t.first) end
  function handle.get_high() return whole(t.second) end
  props.keep(node, handle)
  return node, handle
end

return M
