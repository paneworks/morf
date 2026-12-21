-- Interactive HH:MM time picker with steppers, optional 12h/24h mode, and presets.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local props = require("lib.kit.props")

local M = {}

function M.make(spec)
  spec = spec or {}
  local time_changed = props.handler(spec, "on_time_changed", "on_changed")
  local is_24h = spec.use_24h ~= false
  local hour = morf.signal("kit.time.h." .. tostring(spec), tonumber(spec.hour) or 9)
  local minute = morf.signal("kit.time.m." .. tostring(spec), tonumber(spec.minute) or 30)

  local function emit()
    if time_changed then time_changed(hour:get(), minute:get()) end
  end
  local function step_hour(d)
    hour:set((hour:get() + d) % 24)
    emit()
  end
  local function step_min(d)
    local m = minute:get() + d
    if m >= 60 then step_hour(1) m = m - 60
    elseif m < 0 then step_hour(-1) m = m + 60 end
    minute:set(m)
    emit()
  end

  local function spinner_col(prefix, get_text, on_up, on_down)
    return ui.Column { gap = 4, align = "center", width = 56,
      widgets.button { id = spec.id and (spec.id .. "-" .. prefix .. "-up") or nil,
        icon = "keyboard_arrow_up", variant = "flat", width = 44, height = 28,
        accessible_name = "Increase " .. prefix, on_clicked = on_up },
      ui.Rect { width = 54, height = 42,
        radius = function() return tokens.shape("button_radius") or 9 end,
        color = tokens.color("view_bg"), border_width = 1, border_color = tokens.color("border"),
        ui.Text { anchors = { fill = true }, text = get_text, font_size = 20, font_weight = 700,
          color = tokens.color("window_fg"), horizontal_alignment = "center", vertical_alignment = "center" } },
      widgets.button { id = spec.id and (spec.id .. "-" .. prefix .. "-down") or nil,
        icon = "keyboard_arrow_down", variant = "flat", width = 44, height = 28,
        accessible_name = "Decrease " .. prefix, on_clicked = on_down } }
  end

  local presets = spec.presets or { { "09:00", 9, 0 }, { "12:30", 12, 30 }, { "18:00", 18, 0 } }
  local preset_row = { gap = 6, align = "center" }
  for _, p in ipairs(presets) do
    preset_row[#preset_row + 1] = widgets.button { label = p[1], height = 26, variant = "flat",
      on_clicked = function() hour:set(p[2]) minute:set(p[3]) emit() end }
  end

  local node = ui.Rect {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = spec.width or 256, height = 166,
    radius = function() return tokens.shape("card_radius") or 12 end,
    color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
    ui.Column { anchors = { center_in = true }, gap = 10, align = "center",
      ui.Row { gap = 8, align = "center",
        spinner_col("hour", function()
          local h = hour:get()
          if not is_24h then h = h % 12 if h == 0 then h = 12 end end
          return ("%02d"):format(h)
        end, function() step_hour(1) end, function() step_hour(-1) end),
        ui.Text { text = ":", font_size = 24, font_weight = 700, color = tokens.color("window_fg", 0.7) },
        spinner_col("min", function() return ("%02d"):format(minute:get()) end,
          function() step_min(spec.minute_step or 5) end, function() step_min(-(spec.minute_step or 5)) end),
        not is_24h and widgets.button {
          label = function() return hour:get() < 12 and "AM" or "PM" end,
          width = 48, height = 42,
          on_clicked = function() step_hour(12) end,
        } or nil },
      ui.Row(preset_row) },
  }

  local handle = {
    node = node,
    time = function() return hour:get(), minute:get() end,
    formatted = function() return ("%02d:%02d"):format(hour:get(), minute:get()) end,
    set_time = function(h, m) hour:set(h % 24) minute:set(m % 60) emit() end,
  }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end

return M
