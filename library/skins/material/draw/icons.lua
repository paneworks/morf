-- Material 3 expressive duotone 24x24 icon pack.
local morf = require("morf")
local ui = require("morf.ui")

local SOFT_ALPHA = 0.38

local function circle(cx, cy, r)
  return ("M%.2f %.2f A%.2f %.2f 0 1 0 %.2f %.2f A%.2f %.2f 0 1 0 %.2f %.2f Z")
    :format(cx, cy - r, r, r, cx, cy + r, r, r, cx, cy - r)
end

local function rrect(x, y, w, h, r)
  return ("M%.2f %.2f H%.2f A%.2f %.2f 0 0 1 %.2f %.2f V%.2f A%.2f %.2f 0 0 1 %.2f %.2f H%.2f A%.2f %.2f 0 0 1 %.2f %.2f V%.2f A%.2f %.2f 0 0 1 %.2f %.2f Z")
    :format(
      x + r, y, x + w - r,
      r, r, x + w, y + r,
      y + h - r,
      r, r, x + w - r, y + h,
      x + r,
      r, r, x, y + h - r,
      y + r,
      r, r, x + r, y
    )
end

local ICONS = {
  dashboard = {
    solid = rrect(2.5, 2.5, 8.5, 8.5, 3) .. " " .. rrect(2.5, 13, 8.5, 8.5, 3) .. " " .. rrect(13, 13, 8.5, 8.5, 3),
    soft = circle(17.25, 6.75, 4.25),
  },
  wifi = {
    solid = circle(12, 18.6, 2.4),
    stroke = "M7.19 13.79 A6.8 6.8 0 0 1 16.81 13.79",
    stroke_width = 2.8,
    soft_stroke = "M3.22 10.12 A12.2 12.2 0 0 1 20.78 10.12",
    soft_stroke_width = 2.8,
  },
  wifi_1_bar = {
    solid = circle(12, 18.6, 2.4),
    soft_stroke = "M7.19 13.79 A6.8 6.8 0 0 1 16.81 13.79 M3.22 10.12 A12.2 12.2 0 0 1 20.78 10.12",
    soft_stroke_width = 2.8,
  },
  bluetooth = {
    soft_stroke = "M7.0 8.3 L11.5 12.0 L7.0 15.7",
    soft_stroke_width = 2.4,
    stroke = "M11.5 12.0 L17.0 7.5 L11.5 3.2 V20.8 L17.0 16.5 L11.5 12.0",
    stroke_width = 2.4,
  },
  volume_up = {
    solid = "M4.7 8.6 H6.8 L10.7 5.2 C11.6 4.4 13 5.0 13 6.2 V17.8 C13 19.0 11.6 19.6 10.7 18.8 L6.8 15.4 H4.7 C3.5 15.4 2.5 14.4 2.5 13.2 V10.8 C2.5 9.6 3.5 8.6 4.7 8.6 Z",
    soft_stroke = "M15.6 9.2 A4.2 4.2 0 0 1 15.6 14.8 M18.2 6.1 A8.2 8.2 0 0 1 18.2 17.9",
    soft_stroke_width = 2.5,
    soft_alpha = 0.45,
  },
  volume_down = {
    solid = "M4.7 8.6 H6.8 L10.7 5.2 C11.6 4.4 13 5.0 13 6.2 V17.8 C13 19.0 11.6 19.6 10.7 18.8 L6.8 15.4 H4.7 C3.5 15.4 2.5 14.4 2.5 13.2 V10.8 C2.5 9.6 3.5 8.6 4.7 8.6 Z",
    soft_stroke = "M15.8 9.0 A4.4 4.4 0 0 1 15.8 15.0",
    soft_stroke_width = 2.5,
    soft_alpha = 0.45,
  },
  volume_off = {
    solid = "M4.7 8.6 H6.8 L10.7 5.2 C11.6 4.4 13 5.0 13 6.2 V17.8 C13 19.0 11.6 19.6 10.7 18.8 L6.8 15.4 H4.7 C3.5 15.4 2.5 14.4 2.5 13.2 V10.8 C2.5 9.6 3.5 8.6 4.7 8.6 Z",
    soft_stroke = "M4.5 4.5 L19.5 19.5",
    soft_stroke_width = 2.6,
    soft_alpha = 0.45,
  },
  brightness = {
    solid = circle(12, 12, 5),
    soft_stroke = "M12 3.3 V4.3 M12 19.7 V20.7 M3.3 12 H4.3 M19.7 12 H20.7 M5.85 5.85 L6.55 6.55 M18.15 5.85 L17.45 6.55 M5.85 18.15 L6.55 17.45 M18.15 18.15 L17.45 17.45",
    soft_stroke_width = 2.6,
  },
  notifications = {
    soft = circle(12, 3.6, 1.6) .. " M9.2 18.5 A2.8 2.8 0 0 0 14.8 18.5 Z",
    solid = "M12 4.6 C8.4 4.6 5.8 7.3 5.8 10.8 V13.6 C5.8 14.8 5.1 15.6 4.4 16.3 C3.7 17.0 4.2 18.2 5.2 18.2 H18.8 C19.8 18.2 20.3 17.0 19.6 16.3 C18.9 15.6 18.2 14.8 18.2 13.6 V10.8 C18.2 7.3 15.6 4.6 12 4.6 Z",
  },
  dark_mode = {
    solid = "M11.5 4.0 A8.4 8.4 0 1 0 19.6 14.6 A7.0 7.0 0 0 1 11.5 4.0 Z",
    soft = "M17.8 3.6 Q18.1 5.9 20.4 6.2 Q18.1 6.5 17.8 8.8 Q17.5 6.5 15.2 6.2 Q17.5 5.9 17.8 3.6 Z M20.6 8.8 Q20.8 10.2 22.2 10.4 Q20.8 10.6 20.6 12.0 Q20.4 10.6 19.0 10.4 Q20.4 10.2 20.6 8.8 Z",
  },
  battery = {
    soft = rrect(6, 4.5, 12, 17, 3) .. " " .. rrect(8.8, 2, 6.4, 3, 1.2),
    solid = rrect(8, 7.5, 8, 11.5, 1.6),
  },
  battery_charging = {
    soft = rrect(6, 4.5, 12, 17, 3) .. " " .. rrect(8.8, 2, 6.4, 3, 1.2),
    solid = "M12.8 7.2 L8.8 13.2 H11.8 L11.2 18.2 L15.2 12.2 H12.2 Z",
  },
  power = {
    soft_stroke = "M16.35 6.81 A7.4 7.4 0 1 1 7.65 6.81",
    soft_stroke_width = 2.6,
    stroke = "M12 3.4 V11.4",
    stroke_width = 2.8,
  },
  mic = {
    solid = rrect(8.5, 2.5, 7, 12, 3.5),
    soft_stroke = "M5.6 11 A6.4 6.4 0 0 0 18.4 11 M12 17.4 V20.8 M8.8 20.8 H15.2",
    soft_stroke_width = 2.4,
  },
  headphones = {
    soft_stroke = "M4.5 13.5 V12 A7.5 7.5 0 0 1 19.5 12 V13.5",
    soft_stroke_width = 2.6,
    solid = rrect(3, 12.5, 4.8, 7.5, 2.4) .. " " .. rrect(16.2, 12.5, 4.8, 7.5, 2.4),
  },
  settings = {
    solid = "M8.4 5.76 Q12 0.6 15.6 5.76 Q21.87 6.3 19.2 12 Q21.87 17.7 15.6 18.24 Q12 23.4 8.4 18.24 Q2.13 17.7 4.8 12 Q2.13 6.3 8.4 5.76 Z "
      .. circle(12, 12, 3.6),
    soft = circle(12, 12, 2.5),
  },
  search = {
    soft = circle(10.5, 10.5, 6.8),
    stroke = "M10.5 3.7 A6.8 6.8 0 1 0 10.5 17.3 A6.8 6.8 0 1 0 10.5 3.7 M15.6 15.6 L20.5 20.5",
    stroke_width = 2.4,
  },
  lock = {
    soft_stroke = "M8 10.5 V7.2 A4 4 0 0 1 16 7.2 V10.5",
    soft_stroke_width = 2.5,
    solid = rrect(4.5, 10, 15, 11, 3.2) .. " " .. circle(12, 15.5, 1.6),
  },
  terminal = {
    soft = rrect(2.5, 4, 19, 16, 3.5),
    soft_alpha = 0.28,
    stroke = "M6.6 8.8 L10.6 12.2 L6.6 15.6 M12.4 15.6 H17.4",
    stroke_width = 2.7,
  },
  calendar = {
    soft = rrect(3, 5, 18, 16, 3.5),
    solid = "M6.5 5 H17.5 A3.5 3.5 0 0 1 21 8.5 V10 H3 V8.5 A3.5 3.5 0 0 1 6.5 5 Z " .. circle(12, 15.2, 2.2),
    stroke = "M8.2 3.2 V6.2 M15.8 3.2 V6.2",
    stroke_width = 2.2,
  },
  bolt = {
    soft = circle(12, 12, 9),
    solid = "M13.2 4.8 L7.4 13.0 H11.6 L10.8 19.2 L16.6 11.0 H12.4 Z",
  },
  keyboard = {
    soft = rrect(2, 5.5, 20, 13, 3.2),
    stroke = "M6.2 9.4 H6.4 M10.1 9.4 H10.3 M13.9 9.4 H14.1 M17.6 9.4 H17.8 M8.2 14.6 H15.8",
    stroke_width = 2.1,
  },
  camera = {
    solid = "M9 4.5 H15 L16.5 6.8 H18.5 A3 3 0 0 1 21.5 9.8 V17 A3 3 0 0 1 18.5 20 H5.5 A3 3 0 0 1 2.5 17 V9.8 A3 3 0 0 1 5.5 6.8 H7.5 Z "
      .. circle(12, 13.2, 3.8),
    soft = circle(12, 13.2, 2.4),
  },
  tune = {
    soft_stroke = "M3.5 6.5 H20.5 M3.5 12 H20.5 M3.5 17.5 H20.5",
    soft_stroke_width = 2.2,
    solid = circle(8.5, 6.5, 2.4) .. " " .. circle(15.5, 12, 2.4) .. " " .. circle(10, 17.5, 2.4),
  },
  palette = {
    soft = "M12 3 C7 3 3 7 3 12 C3 17 7 21 12 21 C13.4 21 14.4 20 14.4 18.8 C14.4 18.2 14.1 17.7 13.8 17.3 C13.5 16.9 13.8 16.2 14.4 16.2 H16.5 C19.5 16.2 21 14.2 21 11.5 C21 6.8 17 3 12 3 Z",
    solid = circle(7.6, 11.4, 1.5) .. " " .. circle(9.6, 7.6, 1.5) .. " " .. circle(14.2, 7.6, 1.5) .. " " .. circle(16.6, 11.2, 1.5),
  },
  play = {
    soft = circle(12, 12, 9.2),
    solid = "M9.6 8.2 C9.6 7.3 10.6 6.8 11.4 7.3 L17.0 10.9 C17.7 11.4 17.7 12.6 17.0 13.1 L11.4 16.7 C10.6 17.2 9.6 16.7 9.6 15.8 Z",
  },
  pause = {
    soft = circle(12, 12, 9.2),
    solid = rrect(8.2, 7.5, 2.8, 9, 1.4) .. " " .. rrect(13, 7.5, 2.8, 9, 1.4),
  },
  skip_next = {
    solid = "M5.5 7.2 C5.5 6.2 6.6 5.6 7.5 6.2 L14.0 10.8 C14.7 11.3 14.7 12.7 14.0 13.2 L7.5 17.8 C6.6 18.4 5.5 17.8 5.5 16.8 Z",
    soft = rrect(16, 6.2, 2.8, 11.6, 1.4),
  },
  skip_previous = {
    soft = rrect(5.2, 6.2, 2.8, 11.6, 1.4),
    solid = "M18.5 7.2 C18.5 6.2 17.4 5.6 16.5 6.2 L10.0 10.8 C9.3 11.3 9.3 12.7 10.0 13.2 L16.5 17.8 C17.4 18.4 18.5 17.8 18.5 16.8 Z",
  },
  chevron_right = {
    soft = circle(12, 12, 8.8),
    stroke = "M10.2 8 L14.2 12 L10.2 16",
    stroke_width = 2.4,
  },
  expand_more = {
    soft = circle(12, 12, 8.8),
    stroke = "M8 10.2 L12 14.2 L16 10.2",
    stroke_width = 2.4,
  },
  dnd = {
    soft = circle(12, 12, 9),
    solid = rrect(6.8, 10.3, 10.4, 3.4, 1.7),
  },
  airplane = {
    soft = "M2.4 13.4 L10.2 8.2 V13.2 L3.6 16.2 C2.4 16.7 1.6 14.0 2.4 13.4 Z M21.6 13.4 L13.8 8.2 V13.2 L20.4 16.2 C21.6 16.7 22.4 14.0 21.6 13.4 Z M8.0 19.6 L10.6 17.6 H13.4 L16.0 19.6 C16.6 20.1 16.2 21.0 15.4 21.0 H8.6 C7.8 21.0 7.4 20.1 8.0 19.6 Z",
    solid = rrect(10.2, 2.8, 3.6, 17.2, 1.8),
  },
  computer = {
    soft = rrect(2.5, 3.8, 19, 13, 3),
    solid = rrect(5, 6.2, 14, 8.2, 1.6),
    stroke = "M12 16.8 V19.8 M8.2 19.8 H15.8",
    stroke_width = 2.2,
  },
  memory = {
    soft_stroke = "M9 3 V5.5 M15 3 V5.5 M9 18.5 V21 M15 18.5 V21 M3 9 H5.5 M3 15 H5.5 M18.5 9 H21 M18.5 15 H21",
    soft_stroke_width = 2.2,
    solid = rrect(5.5, 5.5, 13, 13, 3) .. " " .. rrect(9.2, 9.2, 5.6, 5.6, 1.4),
    soft = rrect(10.2, 10.2, 3.6, 3.6, 1),
  },
  speed = {
    soft_stroke = "M5.12 19.0 A8.4 8.4 0 1 1 18.88 19.0",
    soft_stroke_width = 2.8,
    solid = circle(12, 14.8, 2.3),
    stroke = "M12 14.8 L16.5 9.6",
    stroke_width = 2.4,
  },
}

local ALIASES = {
  dashboard = "dashboard",
  apps = "dashboard",
  grid_view = "dashboard",
  wifi = "wifi",
  wifi_1_bar = "wifi_1_bar",
  wifi_2_bar = "wifi",
  network_wifi = "wifi",
  bluetooth = "bluetooth",
  bluetooth_connected = "bluetooth",
  bluetooth_searching = "bluetooth",
  volume_up = "volume_up",
  volume_down = "volume_down",
  volume_off = "volume_off",
  volume_mute = "volume_off",
  brightness_6 = "brightness",
  brightness_high = "brightness",
  brightness_medium = "brightness",
  brightness_low = "brightness",
  light_mode = "brightness",
  notifications = "notifications",
  notifications_active = "notifications",
  notifications_none = "notifications",
  dark_mode = "dark_mode",
  nightlight = "dark_mode",
  bedtime = "dark_mode",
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
  skip_previous = "skip_previous",
  chevron_right = "chevron_right",
  expand_more = "expand_more",
  do_not_disturb_on = "dnd",
  do_not_disturb_off = "dnd",
  airplane_mode_active = "airplane",
  airplanemode_active = "airplane",
  computer = "computer",
  monitor = "computer",
  desktop_windows = "computer",
  wallpaper = "computer",
  memory = "memory",
  speed = "speed",
}

local PLACE = {
  "id", "x", "y", "anchors", "visible", "opacity", "scale", "scale_x", "scale_y", "z",
  "translate_x", "translate_y", "rotation", "transform_origin_x", "transform_origin_y",
  "accessible_name", "accessible_hidden",
}

local function to_color(c)
  if type(c) == "string" then return morf.color(c) end
  return c
end

local function make_soft(c, alpha)
  alpha = alpha or SOFT_ALPHA
  if type(c) == "function" or type(alpha) == "function" then
    return function()
      local v = to_color(type(c) == "function" and c() or c)
      local a = type(alpha) == "function" and alpha() or alpha
      return v:alpha((v.a or 1) * (a or SOFT_ALPHA))
    end
  end
  local v = to_color(c)
  return v:alpha((v.a or 1) * alpha)
end

local function resolve(name)
  if type(name) == "function" then name = name() end
  if type(name) ~= "string" then return nil end
  local key = ALIASES[name]
  return key and ICONS[key] or nil
end

local function fill_path(d, size, fill_color, color_beh, visible)
  local p = {
    anchors = { center_in = true },
    width = size, height = size,
    view_box = { 0, 0, 24, 24 },
    d = d,
    fill_rule = "evenodd",
    fill_color = fill_color,
    visible = visible,
  }
  if color_beh then p.behavior = { fill_color = color_beh } end
  return ui.Path(p)
end

local function stroke_path(d, size, stroke_color, stroke_width, color_beh, visible)
  local p = {
    anchors = { center_in = true },
    width = size, height = size,
    view_box = { 0, 0, 24, 24 },
    d = d,
    fill_color = "transparent",
    stroke_color = stroke_color,
    stroke_width = stroke_width,
    stroke_cap = "round",
    stroke_join = "round",
    visible = visible,
  }
  if color_beh then p.behavior = { stroke_color = color_beh } end
  return ui.Path(p)
end

local function copy_outer(box, props, size)
  for _, key in ipairs(PLACE) do box[key] = props[key] end
  if not (props.anchors and props.anchors.fill) then
    box.width = props.width or size
    box.height = props.height or size
  end
  if box.accessible_name == nil and box.accessible_hidden == nil then box.accessible_hidden = true end
  if props.behavior then
    local beh = {}
    for key, value in pairs(props.behavior) do
      if key ~= "axes" and key ~= "color" then beh[key] = value end
    end
    if next(beh) ~= nil then box.behavior = beh end
  end
end

local M = {}

function M.has(name)
  return resolve(name) ~= nil
end

function M.render(name, size, color, props, fallback, reink)
  local dyn = type(name) == "function"
  local spec = not dyn and resolve(name) or nil
  if not dyn and not spec then
    return fallback and fallback(name, size, color, props) or nil
  end
  props = props or {}
  size = size or 18
  local fill = color or morf.color("#ffffff")
  local alpha = dyn and function() local sp = resolve(name) return (sp and sp.soft_alpha) or SOFT_ALPHA end
    or (spec.soft_alpha or SOFT_ALPHA)
  local soft = make_soft(fill, alpha)
  local color_beh = props.behavior and props.behavior.color or nil
  local solid_fills, soft_fills, solid_strokes, soft_strokes = {}, {}, {}, {}
  local children = {}

  if not dyn then
    if spec.soft then
      local p = fill_path(spec.soft, size, soft, color_beh)
      soft_fills[#soft_fills + 1] = p
      children[#children + 1] = p
    end
    if spec.soft_stroke then
      local p = stroke_path(spec.soft_stroke, size, soft, spec.soft_stroke_width or 2.4, color_beh)
      soft_strokes[#soft_strokes + 1] = p
      children[#children + 1] = p
    end
    if spec.solid then
      local p = fill_path(spec.solid, size, fill, color_beh)
      solid_fills[#solid_fills + 1] = p
      children[#children + 1] = p
    end
    if spec.stroke then
      local p = stroke_path(spec.stroke, size, fill, spec.stroke_width or 2.2, color_beh)
      solid_strokes[#solid_strokes + 1] = p
      children[#children + 1] = p
    end
    copy_outer(children, props, size)
    local node = ui.Item(children)
    if reink then
      reink(node, function(c)
        local sc = make_soft(c, alpha)
        for _, p in ipairs(solid_fills) do p.fill_color = c end
        for _, p in ipairs(soft_fills) do p.fill_color = sc end
        for _, p in ipairs(solid_strokes) do p.stroke_color = c end
        for _, p in ipairs(soft_strokes) do p.stroke_color = sc end
      end)
    end
    return node
  end

  local face
  if fallback then
    local face_props = {
      anchors = { center_in = true },
      fill = props.fill,
      visible = function() return resolve(name) == nil end,
    }
    if color_beh then face_props.behavior = { color = color_beh } end
    face = fallback(name, size, fill, face_props)
    children[#children + 1] = face
  end

  local p_soft = fill_path(
    function() local sp = resolve(name) return sp and sp.soft or "" end,
    size, soft, color_beh,
    function() local sp = resolve(name) return sp ~= nil and sp.soft ~= nil end
  )
  local p_soft_s = stroke_path(
    function() local sp = resolve(name) return sp and sp.soft_stroke or "" end,
    size, soft,
    function() local sp = resolve(name) return sp and sp.soft_stroke_width or 2.4 end,
    color_beh,
    function() local sp = resolve(name) return sp ~= nil and sp.soft_stroke ~= nil end
  )
  local p_solid = fill_path(
    function() local sp = resolve(name) return sp and sp.solid or "" end,
    size, fill, color_beh,
    function() local sp = resolve(name) return sp ~= nil and sp.solid ~= nil end
  )
  local p_stroke = stroke_path(
    function() local sp = resolve(name) return sp and sp.stroke or "" end,
    size, fill,
    function() local sp = resolve(name) return sp and sp.stroke_width or 2.2 end,
    color_beh,
    function() local sp = resolve(name) return sp ~= nil and sp.stroke ~= nil end
  )

  children[#children + 1] = p_soft
  children[#children + 1] = p_soft_s
  children[#children + 1] = p_solid
  children[#children + 1] = p_stroke
  copy_outer(children, props, size)
  local node = ui.Item(children)
  if reink then
    reink(node, function(c)
      local sc = make_soft(c, alpha)
      p_soft.fill_color = sc
      p_soft_s.stroke_color = sc
      p_solid.fill_color = c
      p_stroke.stroke_color = c
      if face then face.color = c end
    end)
  end
  return node
end

return setmetatable(M, {
  __call = function(_, _, theme, draw)
    local P, base_icon = theme.P, draw.icon
    function draw.icon(name, size, color, props)
      local ink = color or function() return P().window_fg end
      return M.render(name, size or 16, ink, props, base_icon, draw.reink_with)
    end
  end,
})
