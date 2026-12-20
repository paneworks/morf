-- Adwaita GNOME symbolic 16x16 vector icons.
local ui = require("morf.ui")

local ICONS = {
  overview = {
    fill = "M3.1 1.5H5.4Q7.0 1.5 7.0 3.1V5.4Q7.0 7.0 5.4 7.0H3.1Q1.5 7.0 1.5 5.4V3.1Q1.5 1.5 3.1 1.5Z",
    stroke = "M10.9 2.3H12.6Q13.7 2.3 13.7 3.4V5.1Q13.7 6.2 12.6 6.2H10.9Q9.8 6.2 9.8 5.1V3.4Q9.8 2.3 10.9 2.3Z"
      .. " M3.4 9.8H5.1Q6.2 9.8 6.2 10.9V12.6Q6.2 13.7 5.1 13.7H3.4Q2.3 13.7 2.3 12.6V10.9Q2.3 9.8 3.4 9.8Z"
      .. " M10.9 9.8H12.6Q13.7 9.8 13.7 10.9V12.6Q13.7 13.7 12.6 13.7H10.9Q9.8 13.7 9.8 12.6V10.9Q9.8 9.8 10.9 9.8Z",
    sw = 1.6,
  },
  wifi = {
    fill = "M6.65 12.8A1.35 1.35 0 1 0 9.35 12.8A1.35 1.35 0 1 0 6.65 12.8Z",
    stroke = "M5.3 10.1A3.8 3.8 0 0 1 10.7 10.1 M3.4 7.9A6.6 6.6 0 0 1 12.6 7.9 M1.8 5.7A9.4 9.4 0 0 1 14.2 5.7",
    sw = 1.55,
  },
  bluetooth = {
    stroke = "M3.9 5.55L11.4 10.8L7.4 13.8V2.2L11.4 5.2L3.9 10.45",
    sw = 1.75,
  },
  volume = {
    fill = "M2.8 5.8H4.6L7.2 3.5Q8.2 2.7 8.2 4.0V12.0Q8.2 13.3 7.2 12.5L4.6 10.2H2.8Q1.8 10.2 1.8 9.2V6.8Q1.8 5.8 2.8 5.8Z",
    stroke = "M10.4 5.8A3.1 3.1 0 0 1 10.4 10.2 M12.3 4.0A5.6 5.6 0 0 1 12.3 12.0",
    sw = 1.65,
  },
  volume_off = {
    fill = "M2.5 5.8H4.3L6.9 3.5Q7.9 2.7 7.9 4.0V12.0Q7.9 13.3 6.9 12.5L4.3 10.2H2.5Q1.5 10.2 1.5 9.2V6.8Q1.5 5.8 2.5 5.8Z",
    stroke = "M10.4 6.2L14.0 9.8 M14.0 6.2L10.4 9.8",
    sw = 1.75,
  },
  brightness = {
    fill = "M4.9 8.0A3.1 3.1 0 1 0 11.1 8.0A3.1 3.1 0 1 0 4.9 8.0Z",
    stroke = "M8.0 1.9V2.7 M8.0 13.3V14.1 M1.9 8.0H2.7 M13.3 8.0H14.1"
      .. " M3.7 3.7L4.25 4.25 M12.3 3.7L11.75 4.25 M3.7 12.3L4.25 11.75 M12.3 12.3L11.75 11.75",
    sw = 1.75,
  },
  bell = {
    stroke = "M8.0 2.0V2.9 M4.2 7.4A3.8 3.8 0 0 1 11.8 7.4V9.3C11.8 10.5 12.5 11.1 13.2 11.5H2.8C3.5 11.1 4.2 10.5 4.2 9.3Z"
      .. " M6.5 13.3A1.6 1.6 0 0 0 9.5 13.3",
    sw = 1.7,
  },
  moon = {
    fill = "M7.5 2.4A5.6 5.6 0 1 0 13.4 9.5A4.9 4.9 0 0 1 7.5 2.4Z",
    stroke = "M7.5 2.4A5.6 5.6 0 1 0 13.4 9.5A4.9 4.9 0 0 1 7.5 2.4Z",
    sw = 0.7,
  },
  battery = {
    fill = "M13.3 6.2H14.0Q14.8 6.2 14.8 7.0V9.0Q14.8 9.8 14.0 9.8H13.3Z"
      .. " M4.6 6.0H9.8Q10.6 6.0 10.6 6.8V9.2Q10.6 10.0 9.8 10.0H4.6Q3.8 10.0 3.8 9.2V6.8Q3.8 6.0 4.6 6.0Z",
    stroke = "M3.6 4.2H10.8Q12.4 4.2 12.4 5.8V10.2Q12.4 11.8 10.8 11.8H3.6Q2.0 11.8 2.0 10.2V5.8Q2.0 4.2 3.6 4.2Z",
    sw = 1.65,
  },
  battery_charging = {
    fill = "M13.3 6.2H14.0Q14.8 6.2 14.8 7.0V9.0Q14.8 9.8 14.0 9.8H13.3Z"
      .. " M7.8 5.5L5.3 8.3H7.2L6.6 10.5L9.1 7.7H7.2Z",
    stroke = "M3.6 4.2H10.8Q12.4 4.2 12.4 5.8V10.2Q12.4 11.8 10.8 11.8H3.6Q2.0 11.8 2.0 10.2V5.8Q2.0 4.2 3.6 4.2Z",
    sw = 1.65,
  },
  power = {
    stroke = "M8.0 2.2V7.4 M11.2 4.7A5.0 5.0 0 1 1 4.8 4.7",
    sw = 1.8,
  },
  mic = {
    fill = "M8.0 1.8A2.2 2.2 0 0 1 10.2 4.0V7.0A2.2 2.2 0 0 1 5.8 7.0V4.0A2.2 2.2 0 0 1 8.0 1.8Z",
    stroke = "M3.8 7.0A4.2 4.2 0 0 0 12.2 7.0 M8.0 11.2V13.8 M5.6 13.8H10.4",
    sw = 1.65,
  },
  headphones = {
    fill = "M3.4 8.6H3.9Q5.3 8.6 5.3 10.0V12.2Q5.3 13.6 3.9 13.6H3.4Q2.0 13.6 2.0 12.2V10.0Q2.0 8.6 3.4 8.6Z"
      .. " M12.1 8.6H12.6Q14.0 8.6 14.0 10.0V12.2Q14.0 13.6 12.6 13.6H12.1Q10.7 13.6 10.7 12.2V10.0Q10.7 8.6 12.1 8.6Z",
    stroke = "M2.8 9.2V8.0A5.2 5.2 0 0 1 13.2 8.0V9.2",
    sw = 1.75,
  },
  settings = {
    stroke = "M4.5 8.0A3.5 3.5 0 1 0 11.5 8.0A3.5 3.5 0 1 0 4.5 8.0Z"
      .. " M8.0 2.3V3.2 M8.0 12.8V13.7 M2.3 8.0H3.2 M12.8 8.0H13.7"
      .. " M4.0 4.0L4.6 4.6 M12.0 4.0L11.4 4.6 M4.0 12.0L4.6 11.4 M12.0 12.0L11.4 11.4",
    sw = 1.85,
  },
  search = {
    stroke = "M2.6 6.9A4.3 4.3 0 1 0 11.2 6.9A4.3 4.3 0 1 0 2.6 6.9Z M10.1 10.1L13.7 13.7",
    sw = 1.85,
  },
  lock = {
    fill = "M4.8 7.0H11.2Q13.0 7.0 13.0 8.8V12.4Q13.0 14.2 11.2 14.2H4.8Q3.0 14.2 3.0 12.4V8.8Q3.0 7.0 4.8 7.0Z"
      .. " M6.9 10.6A1.1 1.1 0 1 0 9.1 10.6A1.1 1.1 0 1 0 6.9 10.6Z",
    stroke = "M5.2 7.2V5.0A2.8 2.8 0 0 1 10.8 5.0V7.2",
    sw = 1.75,
  },
  terminal = {
    stroke = "M3.8 2.6H12.2Q14.0 2.6 14.0 4.4V11.6Q14.0 13.4 12.2 13.4H3.8Q2.0 13.4 2.0 11.6V4.4Q2.0 2.6 3.8 2.6Z"
      .. " M4.8 6.2L7.0 8.2L4.8 10.2 M8.4 10.2H11.2",
    sw = 1.65,
  },
  calendar = {
    fill = "M5.6 9.0H6.6Q7.2 9.0 7.2 9.6V10.6Q7.2 11.2 6.6 11.2H5.6Q5.0 11.2 5.0 10.6V9.6Q5.0 9.0 5.6 9.0Z",
    stroke = "M3.8 3.6H12.2Q13.8 3.6 13.8 5.2V12.2Q13.8 13.8 12.2 13.8H3.8Q2.2 13.8 2.2 12.2V5.2Q2.2 3.6 3.8 3.6Z"
      .. " M5.4 2.1V4.2 M10.6 2.1V4.2 M2.4 6.8H13.6",
    sw = 1.6,
  },
  bolt = {
    fill = "M9.2 2.0L3.8 8.8H7.8L6.8 14.0L12.2 7.2H8.2Z",
    stroke = "M9.2 2.0L3.8 8.8H7.8L6.8 14.0L12.2 7.2H8.2Z",
    sw = 0.75,
  },
  keyboard = {
    stroke = "M3.4 3.8H12.6Q14.2 3.8 14.2 5.4V10.6Q14.2 12.2 12.6 12.2H3.4Q1.8 12.2 1.8 10.6V5.4Q1.8 3.8 3.4 3.8Z"
      .. " M4.6 6.8H4.7 M8.0 6.8H8.1 M11.4 6.8H11.5 M5.4 9.6H10.6",
    sw = 1.6,
  },
  camera = {
    stroke = "M3.4 4.8H5.2L6.0 3.2H10.0L10.8 4.8H12.6Q14.0 4.8 14.0 6.2V11.6Q14.0 13.0 12.6 13.0H3.4Q2.0 13.0 2.0 11.6V6.2Q2.0 4.8 3.4 4.8Z"
      .. " M5.8 8.9A2.2 2.2 0 1 0 10.2 8.9A2.2 2.2 0 1 0 5.8 8.9Z",
    sw = 1.65,
  },
  tune = {
    fill = "M3.75 4.2A1.75 1.75 0 1 0 7.25 4.2A1.75 1.75 0 1 0 3.75 4.2Z"
      .. " M9.05 8.0A1.75 1.75 0 1 0 12.55 8.0A1.75 1.75 0 1 0 9.05 8.0Z"
      .. " M4.75 11.8A1.75 1.75 0 1 0 8.25 11.8A1.75 1.75 0 1 0 4.75 11.8Z",
    stroke = "M2.4 4.2H13.6 M2.4 8.0H13.6 M2.4 11.8H13.6",
    sw = 1.65,
  },
  palette = {
    fill = "M4.4 6.2A1.0 1.0 0 1 0 6.4 6.2A1.0 1.0 0 1 0 4.4 6.2Z"
      .. " M7.2 4.9A1.0 1.0 0 1 0 9.2 4.9A1.0 1.0 0 1 0 7.2 4.9Z"
      .. " M4.6 9.6A1.0 1.0 0 1 0 6.6 9.6A1.0 1.0 0 1 0 4.6 9.6Z",
    stroke = "M8.0 2.2A5.8 5.8 0 1 0 9.2 13.7C10.4 13.5 10.8 12.5 10.3 11.5C9.9 10.7 10.4 9.8 11.4 9.8H12.2A2.0 2.0 0 0 0 13.8 7.8A5.8 5.8 0 0 0 8.0 2.2Z",
    sw = 1.65,
  },
  play = {
    fill = "M4.6 3.2L12.6 8.0L4.6 12.8Z",
    stroke = "M4.6 3.2L12.6 8.0L4.6 12.8Z",
    sw = 1.3,
  },
  pause = {
    fill = "M4.5 2.8H5.5Q6.7 2.8 6.7 4.0V12.0Q6.7 13.2 5.5 13.2H4.5Q3.3 13.2 3.3 12.0V4.0Q3.3 2.8 4.5 2.8Z"
      .. " M10.5 2.8H11.5Q12.7 2.8 12.7 4.0V12.0Q12.7 13.2 11.5 13.2H10.5Q9.3 13.2 9.3 12.0V4.0Q9.3 2.8 10.5 2.8Z",
  },
  skip_next = {
    fill = "M3.4 3.6L9.8 8.0L3.4 12.4Z"
      .. " M11.6 3.4H12.2Q13.0 3.4 13.0 4.2V11.8Q13.0 12.6 12.2 12.6H11.6Q10.8 12.6 10.8 11.8V4.2Q10.8 3.4 11.6 3.4Z",
    stroke = "M3.4 3.6L9.8 8.0L3.4 12.4Z",
    sw = 1.1,
  },
  skip_prev = {
    fill = "M12.6 3.6L6.2 8.0L12.6 12.4Z"
      .. " M3.8 3.4H4.4Q5.2 3.4 5.2 4.2V11.8Q5.2 12.6 4.4 12.6H3.8Q3.0 12.6 3.0 11.8V4.2Q3.0 3.4 3.8 3.4Z",
    stroke = "M12.6 3.6L6.2 8.0L12.6 12.4Z",
    sw = 1.1,
  },
  chevron_right = {
    stroke = "M6.0 3.4L10.6 8.0L6.0 12.6",
    sw = 1.9,
  },
  expand_more = {
    stroke = "M3.4 6.0L8.0 10.6L12.6 6.0",
    sw = 1.9,
  },
  dnd = {
    stroke = "M2.4 8.0A5.6 5.6 0 1 0 13.6 8.0A5.6 5.6 0 1 0 2.4 8.0Z M5.4 8.0H10.6",
    sw = 1.8,
  },
  airplane = {
    fill = "M8.0 2.0C8.7 2.0 9.1 2.6 9.1 3.4V6.2L13.8 9.0V10.5L9.1 9.0V11.9L10.8 13.0V14.1L8.0 13.3L5.2 14.1V13.0L6.9 11.9V9.0L2.2 10.5V9.0L6.9 6.2V3.4C6.9 2.6 7.3 2.0 8.0 2.0Z",
    stroke = "M8.0 2.0C8.7 2.0 9.1 2.6 9.1 3.4V6.2L13.8 9.0V10.5L9.1 9.0V11.9L10.8 13.0V14.1L8.0 13.3L5.2 14.1V13.0L6.9 11.9V9.0L2.2 10.5V9.0L6.9 6.2V3.4C6.9 2.6 7.3 2.0 8.0 2.0Z",
    sw = 0.6,
  },
  display = {
    stroke = "M3.4 2.6H12.6Q14.0 2.6 14.0 4.0V9.4Q14.0 10.8 12.6 10.8H3.4Q2.0 10.8 2.0 9.4V4.0Q2.0 2.6 3.4 2.6Z"
      .. " M8.0 10.8V13.4 M5.2 13.4H10.8",
    sw = 1.65,
  },
  memory = {
    fill = "M6.8 6.4H9.2Q9.6 6.4 9.6 6.8V9.2Q9.6 9.6 9.2 9.6H6.8Q6.4 9.6 6.4 9.2V6.8Q6.4 6.4 6.8 6.4Z",
    stroke = "M5.2 4.2H10.8Q11.8 4.2 11.8 5.2V10.8Q11.8 11.8 10.8 11.8H5.2Q4.2 11.8 4.2 10.8V5.2Q4.2 4.2 5.2 4.2Z"
      .. " M6.2 2.2V4.0 M9.8 2.2V4.0 M6.2 12.0V13.8 M9.8 12.0V13.8"
      .. " M2.2 6.2H4.0 M2.2 9.8H4.0 M12.0 6.2H13.8 M12.0 9.8H13.8",
    sw = 1.6,
  },
  speed = {
    fill = "M6.7 10.2A1.3 1.3 0 1 0 9.3 10.2A1.3 1.3 0 1 0 6.7 10.2Z",
    stroke = "M3.4 11.8A5.6 5.6 0 1 1 12.6 11.8 M8.0 10.2L10.8 6.6",
    sw = 1.75,
  },
  check = {
    stroke = "M3.2 8.4L6.5 11.7L12.8 4.6",
    sw = 2.0,
  },
  remove = {
    stroke = "M3.4 8.0H12.6",
    sw = 2.0,
  },
}

local NAMES = {
  dashboard = "overview",
  apps = "overview",
  grid_view = "overview",
  wifi = "wifi",
  wifi_1_bar = "wifi",
  wifi_2_bar = "wifi",
  network_wifi = "wifi",
  bluetooth = "bluetooth",
  bluetooth_connected = "bluetooth",
  bluetooth_searching = "bluetooth",
  volume_up = "volume",
  volume_down = "volume",
  volume_off = "volume_off",
  volume_mute = "volume_off",
  brightness_6 = "brightness",
  brightness_high = "brightness",
  brightness_medium = "brightness",
  brightness_low = "brightness",
  light_mode = "brightness",
  notifications = "bell",
  notifications_active = "bell",
  notifications_none = "bell",
  dark_mode = "moon",
  nightlight = "moon",
  bedtime = "moon",
  battery_full = "battery",
  battery_std = "battery",
  battery_charging_full = "battery_charging",
  power_settings_new = "power",
  mic = "mic",
  mic_none = "mic",
  headphones = "headphones",
  settings = "settings",
  search = "search",
  lock = "lock",
  lock_outline = "lock",
  terminal = "terminal",
  calendar_today = "calendar",
  event = "calendar",
  bolt = "bolt",
  flash_on = "bolt",
  keyboard = "keyboard",
  camera = "camera",
  photo_camera = "camera",
  screenshot = "camera",
  tune = "tune",
  palette = "palette",
  play_arrow = "play",
  pause = "pause",
  skip_next = "skip_next",
  skip_previous = "skip_prev",
  chevron_right = "chevron_right",
  expand_more = "expand_more",
  do_not_disturb_on = "dnd",
  do_not_disturb_off = "dnd",
  airplane_mode_active = "airplane",
  airplanemode_active = "airplane",
  computer = "display",
  monitor = "display",
  desktop_windows = "display",
  wallpaper = "display",
  memory = "memory",
  speed = "speed",
  check = "check",
  check_small = "check",
  done = "check",
  remove = "remove",
}

local PLACE = { "id", "x", "y", "anchors", "visible", "opacity", "scale", "z", "translate_x", "translate_y",
  "rotation", "transform_origin_x", "transform_origin_y", "accessible_name", "accessible_hidden" }

local VIEW = { 0, 0, 16, 16 }

return function(_, theme, draw)
  local P, base_icon = theme.P, draw.icon

  local function glyph(name)
    if type(name) == "function" then name = name() end
    return ICONS[NAMES[name] or ""]
  end

  local function apply_box_props(box, props)
    for _, key in ipairs(PLACE) do box[key] = props[key] end
    if box.accessible_name == nil and box.accessible_hidden == nil then box.accessible_hidden = true end
    if props.behavior then
      local beh = {}
      for key, value in pairs(props.behavior) do
        if key ~= "axes" and key ~= "color" then beh[key] = value end
      end
      if next(beh) ~= nil then box.behavior = beh end
    end
  end

  function draw.icon(name, size, color, props)
    local dyn = type(name) == "function"
    local static_g = not dyn and glyph(name) or nil
    if not dyn and not static_g then return base_icon(name, size, color, props) end
    props = props or {}
    size = size or 16
    local w, h = props.width or size, props.height or size
    local ink = color or function() return P().window_fg end
    local cbeh = props.behavior and props.behavior.color or nil

    if not dyn then
      local fill_path, stroke_path
      local box = { width = w, height = h }
      if static_g.fill then
        local fp = {
          anchors = { center_in = true }, width = size, height = size, view_box = VIEW,
          d = static_g.fill, fill_rule = "evenodd", fill_color = ink,
        }
        if cbeh then fp.behavior = { fill_color = cbeh } end
        fill_path = ui.Path(fp)
        box[#box + 1] = fill_path
      end
      if static_g.stroke then
        local sp = {
          anchors = { center_in = true }, width = size, height = size, view_box = VIEW,
          d = static_g.stroke, fill_color = "transparent",
          stroke_color = ink, stroke_width = static_g.sw or 1.75,
          stroke_cap = "round", stroke_join = "round",
        }
        if cbeh then sp.behavior = { stroke_color = cbeh } end
        stroke_path = ui.Path(sp)
        box[#box + 1] = stroke_path
      end
      apply_box_props(box, props)
      local node = ui.Item(box)
      if draw.reink_with then
        draw.reink_with(node, function(c)
          if fill_path then fill_path.fill_color = c end
          if stroke_path then stroke_path.stroke_color = c end
        end)
      end
      return node
    end

    local face_props = {
      anchors = { center_in = true }, fill = props.fill,
      visible = function() return glyph(name) == nil end,
    }
    if cbeh then face_props.behavior = { color = cbeh } end
    local face = base_icon(name, size, ink, face_props)

    local fp = {
      anchors = { center_in = true }, width = size, height = size, view_box = VIEW,
      d = function() local g = glyph(name) return (g and g.fill) or "" end,
      fill_rule = "evenodd", fill_color = ink,
      visible = function() local g = glyph(name) return g ~= nil and g.fill ~= nil end,
    }
    if cbeh then fp.behavior = { fill_color = cbeh } end
    local fill_path = ui.Path(fp)

    local sp = {
      anchors = { center_in = true }, width = size, height = size, view_box = VIEW,
      d = function() local g = glyph(name) return (g and g.stroke) or "" end,
      fill_color = "transparent", stroke_color = ink,
      stroke_width = function() local g = glyph(name) return (g and g.sw) or 1.75 end,
      stroke_cap = "round", stroke_join = "round",
      visible = function() local g = glyph(name) return g ~= nil and g.stroke ~= nil end,
    }
    if cbeh then sp.behavior = { stroke_color = cbeh } end
    local stroke_path = ui.Path(sp)

    local box = { width = w, height = h, face, fill_path, stroke_path }
    apply_box_props(box, props)
    local node = ui.Item(box)
    if draw.reink_with then
      draw.reink_with(node, function(c)
        fill_path.fill_color = c
        stroke_path.stroke_color = c
        face.color = c
      end)
    end
    return node
  end
end
