-- Tsugumori 16x16 technical CAD wireframe icon pack.
local morf = require("morf")
local ui = require("morf.ui")

local VIEW_BOX = { 0, 0, 16, 16 }

-- 16x16 CAD schematics: sharp 90/45-degree wireframe strokes, focal cores, and 40% reticle ticks.
local ICONS = {
  overview = {
    stroke = "M2 2 H6.25 V6.25 H2 Z M9.75 2 H12.5 L14 3.5 V6.25 H9.75 Z M2 9.75 H6.25 V14 H3.5 L2 12.5 Z M9.75 9.75 H14 V14 H9.75 Z",
    fill = "M3.375 3.375 H4.875 V4.875 H3.375 Z",
    dim = "M8 1.5 V3.25 M8 12.75 V14.5 M1.5 8 H3.25 M12.75 8 H14.5",
  },
  wifi = {
    stroke = "M1.5 5.5 L4.5 2.5 H11.5 L14.5 5.5 M4 8.25 L6 6.25 H10 L12 8.25 M6.25 10.75 L7.25 9.75 H8.75 L9.75 10.75",
    fill = "M8 11.75 L9.5 13.25 L8 14.75 L6.5 13.25 Z",
    dim = "M3.5 13.25 H5 M11 13.25 H12.5",
  },
  wifi_2 = {
    stroke = "M4 8.25 L6 6.25 H10 L12 8.25 M6.25 10.75 L7.25 9.75 H8.75 L9.75 10.75",
    fill = "M8 11.75 L9.5 13.25 L8 14.75 L6.5 13.25 Z",
    dim = "M1.5 5.5 L4.5 2.5 H11.5 L14.5 5.5",
  },
  wifi_1 = {
    stroke = "M6.25 10.75 L7.25 9.75 H8.75 L9.75 10.75",
    fill = "M8 11.75 L9.5 13.25 L8 14.75 L6.5 13.25 Z",
    dim = "M1.5 5.5 L4.5 2.5 H11.5 L14.5 5.5 M4 8.25 L6 6.25 H10 L12 8.25",
  },
  wifi_off = {
    stroke = "M2.5 2.5 L13.5 13.5",
    dim = "M1.5 5.5 L4.5 2.5 H11.5 L14.5 5.5 M4 8.25 L6 6.25 H10 L12 8.25 M6.25 10.75 L7.25 9.75 H8.75 L9.75 10.75",
  },
  bluetooth = {
    stroke = "M8 2 V14 M8 2 L11.5 5 L4.5 11 M4.5 5 L11.5 11 L8 14",
    dim = "M2 8 H3.5 M12.5 8 H14",
  },
  bluetooth_connected = {
    stroke = "M8 2 V14 M8 2 L11.5 5 L4.5 11 M4.5 5 L11.5 11 L8 14",
    fill = "M2.75 8 L3.75 7 L4.75 8 L3.75 9 Z M11.25 8 L12.25 7 L13.25 8 L12.25 9 Z",
  },
  bluetooth_searching = {
    stroke = "M8 2 V14 M8 2 L11.5 5 L4.5 11 M4.5 5 L11.5 11 L8 14",
    dim = "M12.75 5.75 L14.25 8 L12.75 10.25 M2 8 H3.5",
  },
  volume_up = {
    stroke = "M2 6 H4.75 L8.25 2.75 V13.25 L4.75 10 H2 Z M10.75 5.5 V10.5 M13.5 3.5 V12.5",
    fill = "M3.25 7.25 H4.5 V8.75 H3.25 Z",
    dim = "M5.25 6.25 V9.75",
  },
  volume_down = {
    stroke = "M2 6 H4.75 L8.25 2.75 V13.25 L4.75 10 H2 Z M11 5.5 V10.5",
    fill = "M3.25 7.25 H4.5 V8.75 H3.25 Z",
    dim = "M5.25 6.25 V9.75 M13.5 3.5 V12.5",
  },
  volume_off = {
    stroke = "M2 6 H4.75 L8.25 2.75 V13.25 L4.75 10 H2 Z M10.5 5.75 L14.25 9.5 M14.25 5.75 L10.5 9.5",
    dim = "M5.25 6.25 V9.75",
  },
  brightness = {
    stroke = "M6.75 4.75 H9.25 L11.25 6.75 V9.25 L9.25 11.25 H6.75 L4.75 9.25 V6.75 Z M8 1.5 V3.25 M8 12.75 V14.5 M1.5 8 H3.25 M12.75 8 H14.5",
    fill = "M7 7 H9 V9 H7 Z",
    dim = "M3.25 3.25 L4.5 4.5 M12.75 3.25 L11.5 4.5 M3.25 12.75 L4.5 11.5 M12.75 12.75 L11.5 11.5",
  },
  brightness_low = {
    stroke = "M6.75 4.75 H9.25 L11.25 6.75 V9.25 L9.25 11.25 H6.75 L4.75 9.25 V6.75 Z",
    fill = "M7 7 H9 V9 H7 Z",
    dim = "M8 1.5 V3.25 M8 12.75 V14.5 M1.5 8 H3.25 M12.75 8 H14.5 M3.25 3.25 L4.5 4.5 M12.75 3.25 L11.5 4.5 M3.25 12.75 L4.5 11.5 M12.75 12.75 L11.5 11.5",
  },
  notifications = {
    stroke = "M2.5 11.5 H13.5 M4 11.5 L4.75 5.25 L6.5 3.25 H9.5 L11.25 5.25 L12 11.5 Z M8 1.75 V2.75",
    fill = "M7 13.25 H9 V14.75 H7 Z",
    dim = "M5.75 8.5 H10.25",
  },
  notifications_active = {
    stroke = "M2.5 11.5 H13.5 M4 11.5 L4.75 5.25 L6.5 3.25 H9.5 L11.25 5.25 L12 11.5 Z M8 1.75 V2.75 M1.75 4.75 L3 3.5 M14.25 4.75 L13 3.5",
    fill = "M7 13.25 H9 V14.75 H7 Z",
    dim = "M5.75 8.5 H10.25",
  },
  notifications_none = {
    stroke = "M2.5 11.5 H13.5 M4 11.5 L4.75 5.25 L6.5 3.25 H9.5 L11.25 5.25 L12 11.5 Z M8 1.75 V2.75",
    dim = "M7 13.75 H9",
  },
  dark_mode = {
    stroke = "M8.25 2.25 L4.75 3.25 L2.5 6.25 V9.75 L4.75 12.75 L8.25 13.75 L11.75 12.25 V11.25 L8.75 10.75 L6.75 8.75 V6.25 L8.25 3.5 Z M12.25 3.25 V6.25 M10.75 4.75 H13.75",
  },
  battery_full = {
    stroke = "M1.75 4.5 H12.5 V11.5 H1.75 Z",
    fill = "M13 6.25 H14.5 V9.75 H13 Z M3.5 6.25 H5.25 V9.75 H3.5 Z M6.25 6.25 H8 V9.75 H6.25 Z M9 6.25 H10.75 V9.75 H9 Z",
  },
  battery_std = {
    stroke = "M1.75 4.5 H12.5 V11.5 H1.75 Z",
    fill = "M13 6.25 H14.5 V9.75 H13 Z M3.5 6.25 H5.25 V9.75 H3.5 Z M6.25 6.25 H8 V9.75 H6.25 Z",
    dim = "M9.75 6.25 V9.75",
  },
  battery_charging = {
    stroke = "M1.75 4.5 H12.5 V11.5 H1.75 Z",
    fill = "M13 6.25 H14.5 V9.75 H13 Z M7.75 5.5 L5.25 8.25 H7.25 L6.5 10.5 L9 7.75 H7 Z",
  },
  power = {
    stroke = "M8 1.75 V7.25 M5 3.75 L2.5 6.25 V10.25 L5.5 13.5 H10.5 L13.5 10.25 V6.25 L11 3.75",
    fill = "M7.25 7.25 H8.75 V8.75 H7.25 Z",
    dim = "M1.5 8 H2.5 M13.5 8 H14.5",
  },
  mic = {
    stroke = "M5.75 2 H10.25 V8.5 H5.75 Z M3.5 6.5 V9 L5.75 11.25 H10.25 L12.5 9 V6.5 M8 11.25 V14 M5.5 14 H10.5",
    dim = "M6.5 4.25 H9.5 M6.5 6.25 H9.5",
  },
  headphones = {
    stroke = "M2.5 9.5 V6 L5.5 2.5 H10.5 L13.5 6 V9.5 M2.5 9 H5.25 V13.5 H2.5 Z M10.75 9 H13.5 V13.5 H10.75 Z",
    dim = "M5.25 11.25 H6.25 M9.75 11.25 H10.75",
  },
  settings = {
    stroke = "M6.75 1.75 H9.25 V3.5 L11.25 4.75 L12.5 6.75 H14.25 V9.25 H12.5 L11.25 11.25 L9.25 12.5 V14.25 H6.75 V12.5 L4.75 11.25 L3.5 9.25 H1.75 V6.75 H3.5 L4.75 4.75 L6.75 3.5 Z M6.5 6.5 H9.5 V9.5 H6.5 Z",
    dim = "M3 3 L3.75 3.75 M13 3 L12.25 3.75 M3 13 L3.75 12.25 M13 13 L12.25 12.25",
  },
  search = {
    stroke = "M5 2.25 H9 L11.75 5 V9 L9 11.75 H5 L2.25 9 V5 Z M10.5 10.5 L14 14",
    dim = "M7 4.75 V9.25 M4.75 7 H9.25",
  },
  lock = {
    stroke = "M5 6.5 V4.25 L6.5 2.25 H9.5 L11 4.25 V6.5 M3 7 H13 V14 H3 Z",
    fill = "M7 9.5 H9 V11.5 H7 Z",
    dim = "M4.25 10.5 H5.25 M10.75 10.5 H11.75",
  },
  terminal = {
    stroke = "M1.75 2.75 H14.25 V13.25 H1.75 Z M4.5 6.5 L6.75 8.5 L4.5 10.5 M8.5 10.5 H11.5",
    dim = "M2.5 4.5 H13.5",
  },
  calendar = {
    stroke = "M2.25 3.5 H13.75 V13.75 H2.25 Z M5 1.75 V4 M11 1.75 V4 M2.25 6.25 H13.75",
    fill = "M4.5 8.25 H6.75 V10.5 H4.5 Z",
    dim = "M8 8.25 V12 M10.75 8.25 V12 M4.5 11.5 H11.5",
  },
  bolt = {
    stroke = "M9.5 1.75 L3.75 8.75 H7.75 L6.5 14.25 L12.25 7.25 H8.25 Z",
    fill = "M7.25 7.25 H8.75 V8.75 H7.25 Z",
    dim = "M2.5 5 H4 M12 11 H13.5",
  },
  keyboard = {
    stroke = "M1.5 4 H14.5 V12 H1.5 Z M5 10 H11",
    fill = "M3.5 6 H5 V7.25 H3.5 Z M6.25 6 H7.75 V7.25 H6.25 Z M9 6 H10.5 V7.25 H9 Z M11.5 6 H12.5 V7.25 H11.5 Z",
    dim = "M3.5 8.25 H4.75 M11.25 8.25 H12.5",
  },
  camera = {
    stroke = "M1.75 5 H4.5 L5.75 3 H10.25 L11.5 5 H14.25 V13 H1.75 Z M6.75 6.75 H9.25 L10.5 8 V10 L9.25 11.25 H6.75 L5.5 10 V8 Z",
    fill = "M7.5 8.5 H8.5 V9.5 H7.5 Z",
    dim = "M11.75 6.5 H12.75",
  },
  tune = {
    stroke = "M2 4 H14 M2 8 H14 M2 12 H14",
    fill = "M4.5 2.5 H7 V5.5 H4.5 Z M9.5 6.5 H12 V9.5 H9.5 Z M5.5 10.5 H8 V13.5 H5.5 Z",
  },
  palette = {
    stroke = "M2 2.5 H14 V10.5 L11 13.5 H2 Z",
    fill = "M4 4.5 H6.5 V7 H4 Z M9.5 4.5 H12 V7 H9.5 Z M4 9 H6.5 V11.5 H4 Z",
    dim = "M8 3.5 V12.5 M3 8 H13",
  },
  play = {
    stroke = "M4 2.5 L13 8 L4 13.5 Z",
    fill = "M6.25 6.75 L8.5 8 L6.25 9.25 Z",
    dim = "M2 4 V12",
  },
  pause = {
    stroke = "M3.5 2.5 H6.5 V13.5 H3.5 Z M9.5 2.5 H12.5 V13.5 H9.5 Z",
    dim = "M8 3.5 V12.5",
  },
  skip_next = {
    stroke = "M2.75 3 L9.75 8 L2.75 13 Z",
    fill = "M11.75 3 H13.25 V13 H11.75 Z",
  },
  skip_prev = {
    stroke = "M13.25 3 L6.25 8 L13.25 13 Z",
    fill = "M2.75 3 H4.25 V13 H2.75 Z",
  },
  chevron_right = {
    stroke = "M6 3 L11 8 L6 13",
    dim = "M3.5 8 H6.5",
  },
  expand_more = {
    stroke = "M3 6 L8 11 L13 6",
    dim = "M8 3.5 V6.5",
  },
  dnd = {
    stroke = "M5.25 2 H10.75 L14 5.25 V10.75 L10.75 14 H5.25 L2 10.75 V5.25 Z",
    fill = "M4.5 7.25 H11.5 V8.75 H4.5 Z",
    dim = "M8 3.5 V5 M8 11 V12.5",
  },
  airplane = {
    stroke = "M8 1.75 V13.75 M8 4.75 L14 9 V10.5 L8 8.25 L2 10.5 V9 Z M5.25 13.25 L8 12 L10.75 13.25",
    fill = "M7.25 3.5 H8.75 V6.5 H7.25 Z",
  },
  computer = {
    stroke = "M1.75 2.75 H14.25 V10.75 H1.75 Z M8 10.75 V13.25 M4.75 13.25 H11.25",
    dim = "M3.75 4.75 H5.5 M3.75 4.75 V6.5 M10.5 8.75 H12.25 M12.25 7 V8.75",
  },
  memory = {
    stroke = "M4.25 4.25 H11.75 V11.75 H4.25 Z M6.25 1.75 V4.25 M9.75 1.75 V4.25 M6.25 11.75 V14.25 M9.75 11.75 V14.25 M1.75 6.25 H4.25 M1.75 9.75 H4.25 M11.75 6.25 H14.25 M11.75 9.75 H14.25",
    fill = "M6.5 6.5 H9.5 V9.5 H6.5 Z",
  },
  speed = {
    stroke = "M2 12.25 V7 L5 3.5 H11 L14 7 V12.25 H2 Z M8 10.25 L11.25 6.25",
    fill = "M7 9.5 H9 V11.25 H7 Z",
    dim = "M4.25 8.5 H5.25 M8 4.75 V5.75 M10.75 8.5 H11.75",
  },
  check = {
    stroke = "M2.75 8.25 L6.25 11.75 L13.25 4.25",
  },
  remove = {
    stroke = "M3 8 H13",
  },
  close = {
    stroke = "M3.25 3.25 L12.75 12.75 M12.75 3.25 L3.25 12.75",
  },
  add = {
    stroke = "M8 2.5 V13.5 M2.5 8 H13.5",
  },
  visibility = {
    stroke = "M1.5 8 L5 4.5 H11 L14.5 8 L11 11.5 H5 Z",
    fill = "M6.75 6.75 H9.25 V9.25 H6.75 Z",
  },
  visibility_off = {
    stroke = "M1.5 8 L5 4.5 H11 L14.5 8 L11 11.5 H5 Z M2.5 2.5 L13.5 13.5",
  },
}

-- Material Symbols icon names mapped to Tsugumori CAD schematic keys.
local NAMES = {
  dashboard = "overview",
  apps = "overview",
  grid_view = "overview",
  wifi = "wifi",
  network_wifi = "wifi",
  wifi_2_bar = "wifi_2",
  wifi_1_bar = "wifi_1",
  wifi_off = "wifi_off",
  bluetooth = "bluetooth",
  bluetooth_connected = "bluetooth_connected",
  bluetooth_searching = "bluetooth_searching",
  volume_up = "volume_up",
  volume_down = "volume_down",
  volume_off = "volume_off",
  volume_mute = "volume_off",
  brightness_6 = "brightness",
  brightness_high = "brightness",
  brightness_medium = "brightness",
  brightness_low = "brightness_low",
  light_mode = "brightness",
  notifications = "notifications",
  notifications_active = "notifications_active",
  notifications_none = "notifications_none",
  dark_mode = "dark_mode",
  nightlight = "dark_mode",
  bedtime = "dark_mode",
  battery_full = "battery_full",
  battery_charging_full = "battery_charging",
  battery_std = "battery_std",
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
  computer = "computer",
  monitor = "computer",
  desktop_windows = "computer",
  wallpaper = "computer",
  memory = "memory",
  speed = "speed",
  check = "check",
  check_small = "check",
  done = "check",
  remove = "remove",
  close = "close",
  clear = "close",
  add = "add",
  visibility = "visibility",
  visibility_off = "visibility_off",
}

local PLACE = {
  "id", "x", "y", "anchors", "visible", "opacity", "scale", "scale_x", "scale_y", "z",
  "translate_x", "translate_y", "rotation", "transform_origin_x", "transform_origin_y",
  "accessible_name", "accessible_hidden",
}

local M = {}

local function resolve_color(c)
  if type(c) == "function" then c = c() end
  if type(c) == "string" then c = morf.color(c) end
  return c
end

local function dim_of(color)
  if type(color) == "function" then
    return function()
      local c = resolve_color(color)
      return c and c:alpha((c.a or 1) * 0.40) or morf.color("#ffffff"):alpha(0.40)
    end
  end
  local c = resolve_color(color)
  return c and c:alpha((c.a or 1) * 0.40) or morf.color("#ffffff"):alpha(0.40)
end

function M.lookup(name)
  if type(name) == "function" then name = name() end
  local key = NAMES[name or ""]
  return key and ICONS[key] or nil
end

local function copy_box_props(box, props, size)
  local filled = props.anchors and props.anchors.fill
  if not filled then
    box.width = props.width or size
    box.height = props.height or size
  end
  for _, key in ipairs(PLACE) do box[key] = props[key] end
  if box.accessible_name == nil and box.accessible_hidden == nil then box.accessible_hidden = true end
  if props.behavior then
    local beh = {}
    for key, value in pairs(props.behavior) do
      if key ~= "axes" and key ~= "color" then beh[key] = value end
    end
    if next(beh) ~= nil then box.behavior = beh end
  end
  return box
end

-- Renders a Tsugumori 16x16 CAD icon, falling back to `fallback` for unmapped glyphs.
function M.render(name, size, color, props, fallback, reink_with)
  local dyn = type(name) == "function"
  local spec = not dyn and M.lookup(name) or nil
  if not dyn and not spec then
    return fallback and fallback(name, size, color, props) or ui.Item { width = size or 16, height = size or 16 }
  end
  props = props or {}
  size = size or 16
  local ink = color or morf.color("#ffffff")
  local color_beh = props.behavior and props.behavior.color or nil

  if not dyn then
    local box = {}
    local dim_path, stroke_path, fill_path
    if spec.dim then
      dim_path = ui.Path {
        anchors = { center_in = true }, width = size, height = size, view_box = VIEW_BOX,
        d = spec.dim, fill_color = "transparent",
        stroke_width = 1, stroke_cap = "square", stroke_join = "miter",
        stroke_color = dim_of(ink),
        behavior = color_beh and { stroke_color = color_beh } or nil,
      }
      box[#box + 1] = dim_path
    end
    if spec.stroke then
      stroke_path = ui.Path {
        anchors = { center_in = true }, width = size, height = size, view_box = VIEW_BOX,
        d = spec.stroke, fill_color = "transparent",
        stroke_width = 1.25, stroke_cap = "square", stroke_join = "miter",
        stroke_color = ink,
        behavior = color_beh and { stroke_color = color_beh } or nil,
      }
      box[#box + 1] = stroke_path
    end
    if spec.fill then
      fill_path = ui.Path {
        anchors = { center_in = true }, width = size, height = size, view_box = VIEW_BOX,
        d = spec.fill, fill_color = ink,
        behavior = color_beh and { fill_color = color_beh } or nil,
      }
      box[#box + 1] = fill_path
    end
    local node = ui.Item(copy_box_props(box, props, size))
    if reink_with then
      reink_with(node, function(c)
        if dim_path then dim_path.stroke_color = dim_of(c) end
        if stroke_path then stroke_path.stroke_color = c end
        if fill_path then fill_path.fill_color = c end
      end)
    end
    return node
  end

  local face
  if fallback then
    local face_props = {
      anchors = { center_in = true }, fill = props.fill,
      visible = function() return M.lookup(name) == nil end,
    }
    if color_beh then face_props.behavior = { color = color_beh } end
    face = fallback(name, size, ink, face_props)
  end
  local dim_path = ui.Path {
    anchors = { center_in = true }, width = size, height = size, view_box = VIEW_BOX,
    d = function() local g = M.lookup(name) return g and g.dim or "" end,
    fill_color = "transparent", stroke_width = 1, stroke_cap = "square", stroke_join = "miter",
    stroke_color = dim_of(ink),
    visible = function() local g = M.lookup(name) return g ~= nil and g.dim ~= nil end,
    behavior = color_beh and { stroke_color = color_beh } or nil,
  }
  local stroke_path = ui.Path {
    anchors = { center_in = true }, width = size, height = size, view_box = VIEW_BOX,
    d = function() local g = M.lookup(name) return g and g.stroke or "" end,
    fill_color = "transparent", stroke_width = 1.25, stroke_cap = "square", stroke_join = "miter",
    stroke_color = ink,
    visible = function() local g = M.lookup(name) return g ~= nil and g.stroke ~= nil end,
    behavior = color_beh and { stroke_color = color_beh } or nil,
  }
  local fill_path = ui.Path {
    anchors = { center_in = true }, width = size, height = size, view_box = VIEW_BOX,
    d = function() local g = M.lookup(name) return g and g.fill or "" end,
    fill_color = ink,
    visible = function() local g = M.lookup(name) return g ~= nil and g.fill ~= nil end,
    behavior = color_beh and { fill_color = color_beh } or nil,
  }
  local box = {}
  if face then box[#box + 1] = face end
  box[#box + 1] = dim_path
  box[#box + 1] = stroke_path
  box[#box + 1] = fill_path
  local node = ui.Item(copy_box_props(box, props, size))
  if reink_with then
    reink_with(node, function(c)
      dim_path.stroke_color = dim_of(c)
      stroke_path.stroke_color = c
      fill_path.fill_color = c
      if face then face.color = c end
    end)
  end
  return node
end

setmetatable(M, {
  __call = function(_, _, theme, draw)
    local P, base_icon = theme.P, draw.icon
    function draw.icon(name, size, color, props)
      local ink = color or function() return P().window_fg end
      return M.render(name, size or 16, ink, props, base_icon, draw.reink_with)
    end
  end,
})

return M
