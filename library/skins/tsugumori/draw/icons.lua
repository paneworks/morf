-- Tsugumori 16x16 technical CAD wireframe icon pack.
local morf = require("morf")
local ui = require("morf.ui")

local VIEW_BOX = { 0, 0, 16, 16 }

-- 16x16 CAD schematics: .5-aligned 1px strokes, integer focal cores, and 40% reticle ticks.
local ICONS = {
  overview = {
    stroke = "M1.5 1.5 H6.5 V6.5 H1.5 Z M9.5 1.5 H12.5 L14.5 3.5 V6.5 H9.5 Z M1.5 9.5 H6.5 V14.5 H3.5 L1.5 12.5 Z M9.5 9.5 H14.5 V14.5 H9.5 Z",
    fill = "M3 3 H5 V5 H3 Z",
    dim = "M7.5 1.5 V3.5 M7.5 12.5 V14.5 M1.5 7.5 H3.5 M12.5 7.5 H14.5",
  },
  wifi = {
    stroke = "M1.5 5.5 L4.5 2.5 H11.5 L14.5 5.5 M3.5 8.5 L5.5 6.5 H10.5 L12.5 8.5 M5.5 10.5 L6.5 9.5 H9.5 L10.5 10.5",
    fill = "M7 12 H9 V14 H7 Z",
    dim = "M3.5 12.5 H4.5 M11.5 12.5 H12.5",
  },
  wifi_2 = {
    stroke = "M3.5 8.5 L5.5 6.5 H10.5 L12.5 8.5 M5.5 10.5 L6.5 9.5 H9.5 L10.5 10.5",
    fill = "M7 12 H9 V14 H7 Z",
    dim = "M1.5 5.5 L4.5 2.5 H11.5 L14.5 5.5",
  },
  wifi_1 = {
    stroke = "M5.5 10.5 L6.5 9.5 H9.5 L10.5 10.5",
    fill = "M7 12 H9 V14 H7 Z",
    dim = "M1.5 5.5 L4.5 2.5 H11.5 L14.5 5.5 M3.5 8.5 L5.5 6.5 H10.5 L12.5 8.5",
  },
  wifi_off = {
    stroke = "M2.5 2.5 L13.5 13.5",
    dim = "M1.5 5.5 L4.5 2.5 H11.5 L14.5 5.5 M3.5 8.5 L5.5 6.5 H10.5 L12.5 8.5 M5.5 10.5 L6.5 9.5 H9.5 L10.5 10.5",
  },
  bluetooth = {
    stroke = "M7.5 1.5 V14.5 M7.5 1.5 L11.5 5.5 L4.5 11.5 M4.5 4.5 L11.5 10.5 L7.5 14.5",
    dim = "M1.5 7.5 H2.5 M13.5 7.5 H14.5",
  },
  bluetooth_connected = {
    stroke = "M7.5 1.5 V14.5 M7.5 1.5 L11.5 5.5 L4.5 11.5 M4.5 4.5 L11.5 10.5 L7.5 14.5",
    fill = "M2 7 H4 V9 H2 Z M12 7 H14 V9 H12 Z",
  },
  bluetooth_searching = {
    stroke = "M7.5 1.5 V14.5 M7.5 1.5 L11.5 5.5 L4.5 11.5 M4.5 4.5 L11.5 10.5 L7.5 14.5",
    dim = "M12.5 5.5 L14.5 7.5 L12.5 9.5 M1.5 7.5 H2.5",
  },
  volume_up = {
    stroke = "M1.5 5.5 H4.5 L8.5 2.5 V13.5 L4.5 10.5 H1.5 Z M11.5 5.5 V10.5 M14.5 3.5 V12.5",
    fill = "M3 7 H4 V9 H3 Z",
    dim = "M5.5 6.5 V9.5",
  },
  volume_down = {
    stroke = "M1.5 5.5 H4.5 L8.5 2.5 V13.5 L4.5 10.5 H1.5 Z M11.5 5.5 V10.5",
    fill = "M3 7 H4 V9 H3 Z",
    dim = "M5.5 6.5 V9.5 M14.5 3.5 V12.5",
  },
  volume_off = {
    stroke = "M1.5 5.5 H4.5 L8.5 2.5 V13.5 L4.5 10.5 H1.5 Z M10.5 5.5 L14.5 9.5 M14.5 5.5 L10.5 9.5",
    dim = "M5.5 6.5 V9.5",
  },
  brightness = {
    stroke = "M6.5 4.5 H9.5 L11.5 6.5 V9.5 L9.5 11.5 H6.5 L4.5 9.5 V6.5 Z M7.5 1.5 V2.5 M7.5 13.5 V14.5 M1.5 7.5 H2.5 M13.5 7.5 H14.5",
    fill = "M7 7 H9 V9 H7 Z",
    dim = "M2.5 2.5 L3.5 3.5 M13.5 2.5 L12.5 3.5 M2.5 13.5 L3.5 12.5 M13.5 13.5 L12.5 12.5",
  },
  brightness_low = {
    stroke = "M6.5 4.5 H9.5 L11.5 6.5 V9.5 L9.5 11.5 H6.5 L4.5 9.5 V6.5 Z",
    fill = "M7 7 H9 V9 H7 Z",
    dim = "M7.5 1.5 V2.5 M7.5 13.5 V14.5 M1.5 7.5 H2.5 M13.5 7.5 H14.5 M2.5 2.5 L3.5 3.5 M13.5 2.5 L12.5 3.5 M2.5 13.5 L3.5 12.5 M13.5 13.5 L12.5 12.5",
  },
  notifications = {
    stroke = "M2.5 11.5 H13.5 M3.5 11.5 L4.5 5.5 L6.5 3.5 H9.5 L11.5 5.5 L12.5 11.5 M7.5 1.5 V2.5",
    fill = "M7 13 H9 V15 H7 Z",
    dim = "M5.5 8.5 H10.5",
  },
  notifications_active = {
    stroke = "M2.5 11.5 H13.5 M3.5 11.5 L4.5 5.5 L6.5 3.5 H9.5 L11.5 5.5 L12.5 11.5 M7.5 1.5 V2.5 M1.5 4.5 L3.5 2.5 M14.5 4.5 L12.5 2.5",
    fill = "M7 13 H9 V15 H7 Z",
    dim = "M5.5 8.5 H10.5",
  },
  notifications_none = {
    stroke = "M2.5 11.5 H13.5 M3.5 11.5 L4.5 5.5 L6.5 3.5 H9.5 L11.5 5.5 L12.5 11.5 M7.5 1.5 V2.5",
    dim = "M6.5 13.5 H9.5",
  },
  dark_mode = {
    stroke = "M8.5 2.5 L4.5 3.5 L2.5 6.5 V9.5 L4.5 12.5 L8.5 13.5 L11.5 12.5 V11.5 L8.5 10.5 L6.5 8.5 V6.5 L8.5 3.5 Z M12.5 3.5 V5.5 M11.5 4.5 H13.5",
  },
  battery_full = {
    stroke = "M1.5 4.5 H12.5 V11.5 H1.5 Z",
    fill = "M13 6 H15 V10 H13 Z M3 6 H5 V10 H3 Z M6 6 H8 V10 H6 Z M9 6 H11 V10 H9 Z",
  },
  battery_std = {
    stroke = "M1.5 4.5 H12.5 V11.5 H1.5 Z",
    fill = "M13 6 H15 V10 H13 Z M3 6 H5 V10 H3 Z M6 6 H8 V10 H6 Z",
    dim = "M9.5 6.5 V9.5",
  },
  battery_charging = {
    stroke = "M1.5 4.5 H12.5 V11.5 H1.5 Z",
    fill = "M13 6 H15 V10 H13 Z M8 5 L5 8 H7 L6 11 L9 8 H7 Z",
  },
  power = {
    stroke = "M7.5 1.5 V7.5 M4.5 3.5 L2.5 5.5 V10.5 L5.5 13.5 H10.5 L13.5 10.5 V5.5 L11.5 3.5",
    dim = "M5.5 11.5 H10.5",
  },
  mic = {
    stroke = "M5.5 1.5 H10.5 V8.5 H5.5 Z M3.5 6.5 V9.5 L5.5 11.5 H10.5 L12.5 9.5 V6.5 M7.5 11.5 V14.5 M5.5 14.5 H10.5",
    dim = "M6.5 3.5 H9.5 M6.5 5.5 H9.5",
  },
  headphones = {
    stroke = "M2.5 9.5 V5.5 L5.5 2.5 H10.5 L13.5 5.5 V9.5 M2.5 8.5 H5.5 V13.5 H2.5 Z M10.5 8.5 H13.5 V13.5 H10.5 Z",
    dim = "M6.5 10.5 V11.5 M9.5 10.5 V11.5",
  },
  settings = {
    stroke = "M6.5 1.5 H9.5 V3.5 L11.5 4.5 L12.5 6.5 H14.5 V9.5 H12.5 L11.5 11.5 L9.5 12.5 V14.5 H6.5 V12.5 L4.5 11.5 L3.5 9.5 H1.5 V6.5 H3.5 L4.5 4.5 L6.5 3.5 Z M6.5 6.5 H9.5 V9.5 H6.5 Z",
    dim = "M2.5 2.5 L3.5 3.5 M13.5 2.5 L12.5 3.5 M2.5 13.5 L3.5 12.5 M13.5 13.5 L12.5 12.5",
  },
  search = {
    stroke = "M4.5 2.5 H8.5 L10.5 4.5 V8.5 L8.5 10.5 H4.5 L2.5 8.5 V4.5 Z M10.5 10.5 L13.5 13.5",
    dim = "M6.5 4.5 V8.5 M4.5 6.5 H8.5",
  },
  lock = {
    stroke = "M5.5 6.5 V4.5 L7.5 2.5 H8.5 L10.5 4.5 V6.5 M2.5 6.5 H13.5 V14.5 H2.5 Z",
    fill = "M7 9 H9 V12 H7 Z",
    dim = "M4.5 10.5 H5.5 M10.5 10.5 H11.5",
  },
  terminal = {
    stroke = "M1.5 2.5 H14.5 V13.5 H1.5 Z M4.5 6.5 L6.5 8.5 L4.5 10.5 M8.5 10.5 H11.5",
    dim = "M2.5 4.5 H13.5",
  },
  calendar = {
    stroke = "M2.5 3.5 H13.5 V13.5 H2.5 Z M5.5 1.5 V3.5 M10.5 1.5 V3.5 M2.5 6.5 H13.5",
    fill = "M4 8 H7 V11 H4 Z",
    dim = "M8.5 8.5 V11.5 M11.5 8.5 V11.5 M8.5 11.5 H11.5",
  },
  bolt = {
    stroke = "M9.5 1.5 L3.5 8.5 H7.5 L6.5 14.5 L12.5 7.5 H8.5 Z",
    fill = "M7 7 H9 V9 H7 Z",
    dim = "M2.5 4.5 H3.5 M12.5 11.5 H13.5",
  },
  keyboard = {
    stroke = "M1.5 3.5 H14.5 V12.5 H1.5 Z M5.5 10.5 H10.5",
    fill = "M3 5 H5 V7 H3 Z M6 5 H8 V7 H6 Z M9 5 H11 V7 H9 Z M12 5 H13 V7 H12 Z",
    dim = "M3.5 8.5 H4.5 M11.5 8.5 H12.5",
  },
  camera = {
    stroke = "M1.5 4.5 H4.5 L5.5 2.5 H10.5 L11.5 4.5 H14.5 V13.5 H1.5 Z M6.5 6.5 H9.5 L10.5 7.5 V10.5 L9.5 11.5 H6.5 L5.5 10.5 V7.5 Z",
    fill = "M7 8 H9 V10 H7 Z",
    dim = "M11.5 6.5 H12.5",
  },
  tune = {
    stroke = "M1.5 3.5 H14.5 M1.5 7.5 H14.5 M1.5 11.5 H14.5",
    fill = "M4 2 H7 V5 H4 Z M9 6 H12 V9 H9 Z M5 10 H8 V13 H5 Z",
  },
  palette = {
    stroke = "M1.5 2.5 H14.5 V10.5 L11.5 13.5 H1.5 Z",
    fill = "M3 4 H6 V7 H3 Z M9 4 H12 V7 H9 Z M3 9 H6 V12 H3 Z",
    dim = "M7.5 3.5 V12.5 M2.5 7.5 H13.5",
  },
  play = {
    stroke = "M4.5 2.5 L13.5 8 L4.5 13.5 Z",
    fill = "M6 7 H8 V9 H6 Z",
    dim = "M2.5 4.5 V11.5",
  },
  pause = {
    stroke = "M3.5 2.5 H6.5 V13.5 H3.5 Z M9.5 2.5 H12.5 V13.5 H9.5 Z",
    dim = "M7.5 3.5 V12.5",
  },
  skip_next = {
    stroke = "M2.5 2.5 L9.5 8 L2.5 13.5 Z",
    fill = "M12 2 H14 V14 H12 Z",
  },
  skip_prev = {
    stroke = "M13.5 2.5 L6.5 8 L13.5 13.5 Z",
    fill = "M2 2 H4 V14 H2 Z",
  },
  chevron_right = {
    stroke = "M6.5 2.5 L11.5 7.5 L6.5 12.5",
    dim = "M3.5 7.5 H6.5",
  },
  expand_more = {
    stroke = "M2.5 6.5 L7.5 11.5 L12.5 6.5",
    dim = "M7.5 3.5 V6.5",
  },
  dnd = {
    stroke = "M5.5 1.5 H10.5 L14.5 5.5 V10.5 L10.5 14.5 H5.5 L1.5 10.5 V5.5 Z",
    fill = "M4 7 H12 V9 H4 Z",
    dim = "M7.5 3.5 V4.5 M7.5 11.5 V12.5",
  },
  airplane = {
    stroke = "M7.5 1.5 V13.5 M7.5 4.5 L13.5 8.5 V10.5 L7.5 8.5 L1.5 10.5 V8.5 Z M4.5 13.5 L7.5 12.5 L10.5 13.5",
    fill = "M7 4 H8 V6 H7 Z",
  },
  computer = {
    stroke = "M1.5 2.5 H14.5 V10.5 H1.5 Z M7.5 10.5 V13.5 M4.5 13.5 H11.5",
    dim = "M3.5 4.5 H5.5 M3.5 4.5 V6.5 M10.5 8.5 H12.5 M12.5 6.5 V8.5",
  },
  memory = {
    stroke = "M4.5 4.5 H11.5 V11.5 H4.5 Z M6.5 1.5 V3.5 M9.5 1.5 V3.5 M6.5 12.5 V14.5 M9.5 12.5 V14.5 M1.5 6.5 H3.5 M1.5 9.5 H3.5 M12.5 6.5 H14.5 M12.5 9.5 H14.5",
    fill = "M6 6 H10 V10 H6 Z",
  },
  speed = {
    stroke = "M1.5 12.5 V6.5 L4.5 3.5 H11.5 L14.5 6.5 V12.5 H1.5 Z M7.5 10.5 L11.5 6.5",
    fill = "M7 10 H9 V12 H7 Z",
    dim = "M3.5 8.5 H4.5 M7.5 5.5 V6.5 M11.5 8.5 H12.5",
  },
  check = {
    stroke = "M2.5 8.5 L6.5 12.5 L13.5 4.5",
  },
  remove = {
    stroke = "M2.5 7.5 H13.5",
  },
  close = {
    stroke = "M3.5 3.5 L12.5 12.5 M12.5 3.5 L3.5 12.5",
  },
  add = {
    stroke = "M7.5 2.5 V13.5 M2.5 7.5 H13.5",
  },
  visibility = {
    stroke = "M1.5 8 L5 4.5 H11 L14.5 8 L11 11.5 H5 Z",
    fill = "M7 7 H9 V9 H7 Z",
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

local function snap_size(size)
  if size >= 16 then return 16 * math.floor(size / 16) end
  return math.max(12, math.floor(size + 0.5))
end

local function place_path(target, props, size, px)
  target.width, target.height, target.view_box = px, px, VIEW_BOX
  local filled = props.anchors and props.anchors.fill
  local bw, bh = props.width or size, props.height or size
  if not filled and type(bw) == "number" and type(bh) == "number" then
    target.x = math.floor((bw - px) / 2)
    target.y = math.floor((bh - px) / 2)
  else
    target.anchors = { center_in = true }
  end
  return target
end

local STROKE = "fill='none' stroke='#000' stroke-width='1' stroke-linecap='square' stroke-linejoin='miter'"

-- An icon's ink (its strokes and fills) or its dim strokes as an SVG document.
local function document(spec, part)
  if not spec then return nil end
  local paths = {}
  if part == "ink" and spec.stroke then paths[#paths + 1] = "<path " .. STROKE .. " d='" .. spec.stroke .. "'/>" end
  if part == "ink" and spec.fill then paths[#paths + 1] = "<path d='" .. spec.fill .. "'/>" end
  if part == "dim" and spec.dim then paths[#paths + 1] = "<path " .. STROKE .. " d='" .. spec.dim .. "'/>" end
  if #paths == 0 then return nil end
  return "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'>" .. table.concat(paths) .. "</svg>"
end

-- Renders a CAD icon as a `ui.Sdf` of its outline: `field.shape` adds to
-- each layer, `field.field` to the field, and `props.trace` strokes its
-- outline that far round.
local function render_field(name, size, ink, props, fallback, reink_with, field)
  if fallback and type(name) ~= "function" and not M.lookup(name) then
    return fallback(name, size, ink, props)
  end
  local px = snap_size(size)
  local function part(which)
    if type(name) ~= "function" then return document(M.lookup(name), which) end
    return function()
      local spec = M.lookup(name)
      return spec and document(spec, which) or ""
    end
  end
  local function layer(which, color)
    local source = part(which)
    local shape = { source = source or "", fit = "canvas", width = px, height = px, anchors = { center_in = true },
      fill_color = color }
    if type(source) == "function" then shape.visible = function() return source() ~= "" end
    elseif source == nil then shape.visible = false end
    for key, value in pairs(field.shape or {}) do shape[key] = value end
    return ui.SdfShape(shape)
  end
  local dim = layer("dim", dim_of(ink))
  local box = { fill_color = ink, layer("ink"), dim }
  for key, value in pairs(field.field or {}) do box[key] = value end
  if props.trace ~= nil then
    box.stroke_color, box.stroke_width, box.stroke_trim_end = ink, box.stroke_width or 1, props.trace
  end
  local face
  if fallback and type(name) == "function" then
    local face_props = { anchors = { center_in = true }, fill = props.fill, trace = props.trace,
      visible = function() return M.lookup(name) == nil end }
    if props.behavior and props.behavior.color then face_props.behavior = { color = props.behavior.color } end
    face = fallback(name, size, ink, face_props)
  end
  local sdf, node
  if face then
    box.anchors = { fill = true }
    sdf = ui.Sdf(box)
    node = ui.Item(copy_box_props({ sdf, face }, props, size))
  else
    copy_box_props(box, props, size)
    if props.behavior and props.behavior.color then
      box.behavior = box.behavior or {}
      box.behavior.fill_color = props.behavior.color
    end
    sdf = ui.Sdf(box)
    node = sdf
  end
  if reink_with then
    reink_with(node, function(c)
      sdf.fill_color = c
      dim.fill_color = dim_of(c)
      if face and field.ink_icon then field.ink_icon(face, c) end
    end)
  end
  return node
end

-- Renders a Tsugumori 16x16 CAD icon, falling back to `fallback` for unmapped glyphs.
function M.render(name, size, color, props, fallback, reink_with, field)
  if field then
    return render_field(name, size or 16, color or morf.color("#ffffff"), props or {}, fallback, reink_with, field)
  end
  local dyn = type(name) == "function"
  local spec = not dyn and M.lookup(name) or nil
  if not dyn and not spec then
    return fallback and fallback(name, size, color, props) or ui.Item { width = size or 16, height = size or 16 }
  end
  props = props or {}
  size = size or 16
  local px = snap_size(size)
  local ink = color or morf.color("#ffffff")
  local color_beh = props.behavior and props.behavior.color or nil

  if not dyn then
    local box = {}
    local dim_path, stroke_path, fill_path
    if spec.dim then
      dim_path = ui.Path(place_path({
        d = spec.dim, fill_color = "transparent",
        stroke_width = 1, stroke_cap = "square", stroke_join = "miter",
        stroke_color = dim_of(ink),
        behavior = color_beh and { stroke_color = color_beh } or nil,
      }, props, size, px))
      box[#box + 1] = dim_path
    end
    if spec.stroke then
      stroke_path = ui.Path(place_path({
        d = spec.stroke, fill_color = "transparent",
        stroke_width = 1, stroke_cap = "square", stroke_join = "miter",
        stroke_color = ink,
        behavior = color_beh and { stroke_color = color_beh } or nil,
      }, props, size, px))
      box[#box + 1] = stroke_path
    end
    if spec.fill then
      fill_path = ui.Path(place_path({
        d = spec.fill, fill_color = ink,
        behavior = color_beh and { fill_color = color_beh } or nil,
      }, props, size, px))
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
  local dim_path = ui.Path(place_path({
    d = function() local g = M.lookup(name) return g and g.dim or "" end,
    fill_color = "transparent", stroke_width = 1, stroke_cap = "square", stroke_join = "miter",
    stroke_color = dim_of(ink),
    visible = function() local g = M.lookup(name) return g ~= nil and g.dim ~= nil end,
    behavior = color_beh and { stroke_color = color_beh } or nil,
  }, props, size, px))
  local stroke_path = ui.Path(place_path({
    d = function() local g = M.lookup(name) return g and g.stroke or "" end,
    fill_color = "transparent", stroke_width = 1, stroke_cap = "square", stroke_join = "miter",
    stroke_color = ink,
    visible = function() local g = M.lookup(name) return g ~= nil and g.stroke ~= nil end,
    behavior = color_beh and { stroke_color = color_beh } or nil,
  }, props, size, px))
  local fill_path = ui.Path(place_path({
    d = function() local g = M.lookup(name) return g and g.fill or "" end,
    fill_color = ink,
    visible = function() local g = M.lookup(name) return g ~= nil and g.fill ~= nil end,
    behavior = color_beh and { fill_color = color_beh } or nil,
  }, props, size, px))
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
    local P, base_icon, X = theme.P, draw.icon, theme.extra or {}
    local field = X.icon_mode == "field" and { shape = X.icon_shape, field = X.icon_field, ink_icon = draw.ink_icon } or nil
    function draw.icon(name, size, color, props)
      local ink = color or function() return P().window_fg end
      return M.render(name, size or 16, ink, props, base_icon, draw.reink_with, field)
    end
  end,
})

return M
