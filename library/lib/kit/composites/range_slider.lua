-- Dual-thumb interval range slider (low..high) with pointer drag and live readout.
local morf = require("morf")
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

return function(spec)
  spec = spec or {}
  local W = spec.width or 320
  local H = spec.height or 36
  local K = 20
  local TR = 4
  local lo_bound = spec.from or 0
  local hi_bound = spec.to or 100
  local step = spec.step or 1
  local low = morf.signal("kit.range_slider.lo." .. tostring(spec), spec.low or (lo_bound + (hi_bound - lo_bound) * 0.25))
  local high = morf.signal("kit.range_slider.hi." .. tostring(spec), spec.high or (lo_bound + (hi_bound - lo_bound) * 0.75))
  local active = morf.signal("kit.range_slider.act." .. tostring(spec), nil)

  local function quantize(v)
    local clamped = math.max(lo_bound, math.min(hi_bound, v))
    if step and step > 0 then
      clamped = lo_bound + math.floor((clamped - lo_bound) / step + 0.5) * step
      clamped = math.max(lo_bound, math.min(hi_bound, clamped))
    end
    return clamped
  end

  local function track_w() return math.max(1, get(W) - K) end
  local function norm(v) return (v - lo_bound) / math.max(1e-6, hi_bound - lo_bound) end
  local function pos_of(v) return K / 2 + norm(v) * track_w() end
  local function val_at(px)
    local t = math.max(0, math.min(1, (px - K / 2) / track_w()))
    return quantize(lo_bound + t * (hi_bound - lo_bound))
  end

  local function update_thumb(which, px)
    local v = val_at(px)
    if which == "low" then
      v = math.min(v, high:get())
      if v ~= low:get() then
        low:set(v)
        if spec.on_changed then spec.on_changed(v, high:get()) end
      end
    elseif which == "high" then
      v = math.max(v, low:get())
      if v ~= high:get() then
        high:set(v)
        if spec.on_changed then spec.on_changed(low:get(), v) end
      end
    end
  end

  local function knob_radius()
    local br = tokens.shape("button_radius") or 9
    return br <= 2 and br or (K / 2)
  end

  local function knob(which, get_v)
    return ui.Rect {
      id = spec.id and (spec.id .. "-" .. which) or nil,
      x = function() return pos_of(get_v()) - K / 2 end,
      y = (H - K) / 2,
      width = K, height = K, radius = knob_radius,
      color = tokens.role("knob"),
      border_width = function() return active:get() == which and 2 or 1 end,
      border_color = function()
        if active:get() == which then return tokens.color("accent_bg")() end
        return tokens.color("window_fg")():alpha(style.dark() and 0.25 or 0.22)
      end,
      shadow_color = function() return morf.color("#000000"):alpha(style.dark() and 0.35 or 0.14) end,
      shadow_blur = 4, shadow_offset_y = 1,
    }
  end

  local node = ui.MouseArea {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W, height = H, cursor = "pointer",
    accessible_role = "slider", accessible_name = spec.accessible_name or "Range slider",
    on_pressed = function(x)
      local d_lo = math.abs(x - pos_of(low:get()))
      local d_hi = math.abs(x - pos_of(high:get()))
      local which = d_lo <= d_hi and "low" or "high"
      active:set(which)
      update_thumb(which, x)
    end,
    on_position_changed = function(x)
      local which = active:get()
      if which then update_thumb(which, x) end
    end,
    on_released = function() active:set(nil) end,
    ui.Rect { x = K / 2, y = (H - TR) / 2, width = track_w, height = TR, radius = TR / 2,
      color = tokens.role("track") },
    ui.Rect {
      x = function() return pos_of(low:get()) end,
      y = (H - TR) / 2,
      width = function() return math.max(0, pos_of(high:get()) - pos_of(low:get())) end,
      height = TR, radius = TR / 2, color = tokens.color("accent_bg"),
    },
    knob("low", function() return low:get() end),
    knob("high", function() return high:get() end),
  }

  local handle = {
    node = node,
    low = function() return low:get() end,
    high = function() return high:get() end,
    set_range = function(a, b)
      low:set(quantize(math.min(a, b)))
      high:set(quantize(math.max(a, b)))
    end,
  }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end
