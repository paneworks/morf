-- halo's pixel sprites (crates/halo-protocol/src/tokens.rs, and a dash for
-- a partial check): 12 x 12 pixel glyphs drawn for the icons they stand
-- for under `tokens.extra.halo.sprites`, at whole pixels; any other icon
-- is the face's.
local ui = require("morf.ui")

local SPRITES = {
  activity = "M1 6h2V4h1V2h1v2h1v3h1v1h1V6h1V5h2v1h-1v1H9v2H8v1H7V9H6V8H5V6H4v1H1z",
  book = "M1 2h4v1h2V2h4v8H7v1H5v-1H1zM2 3v6h3V4H4V3zM10 3H8v1H7v5h3z",
  box = "M4 1h4v1h2v1h1v6h-1v1H8v1H4v-1H2V9H1V3h1V2h2zM4 2v1H3v1h2v1h2V4h2V3H8V2zM2 5v3h1v1h2V6H4V5zM10 5H8v1H7v3h2V8h1z",
  branch = "M1 1h3v3H3v3h1V6h3V5h2V4H8V1h3v3h-1v2H8v1H5v1H4v3H1V8h1V4H1zM2 2v1h1V2zM9 2v1h1V2zM2 9v1h1V9z",
  builds = "M5 1h2v2H5zM5 9h2v2H5zM1 5h2v2H1zM9 5h2v2H9zM2 2h2v2H2zM8 2h2v2H8zM2 8h2v2H2zM8 8h2v2H8zM4 4h4v4H4zM5 5v2h2V5z",
  check = "M1 6h2v1h1v1h1V7h1V6h1V5h1V4h1V3h2v2h-1v1H9v1H8v1H7v1H6v1H4V9H3V8H2V7H1z",
  clock = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1zM3 2v1H2v6h1v1h6V9h1V3H9V2zM5 3h1v3h2v1H5z",
  copy = "M1 3h8v8H1zM2 4v6h6V4zM3 1h8v8h-1V2H3z",
  database = "M3 1h6v1h2v8H9v1H3v-1H1V2h2zM3 2v1h6V2zM2 4v2h1v1h6V6h1V4H9v1H3V4zM2 7v2h1v1h6V9h1V7H9v1H3V7z",
  disk = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1zM3 2v1H2v6h1v1h6V9h1V3H9V2zM4 4h4v4H4zM5 5v2h2V5z",
  drive = "M1 2h10v8H1zM2 3v6h8V3zM3 6h2v2H3zM6 7h3v1H6z",
  folder = "M1 2h4v1h1v1h5v6H1zM2 5v4h8V5z",
  fork = "M1 1h3v3H3v1h6V4H8V1h3v3h-1v2H7v2h1v3H4V8h1V6H2V4H1zM2 2v1h1V2zM9 2v1h1V2zM5 9v1h2V9z",
  globe = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1zM3 2v1H2v2h2V3h1V2zM9 2H7v1h1v2h2V3H9zM2 7v2h1v1h2V9H4V7zM10 7H8v2H7v1h2V9h1zM5 4v1h2V4zM5 7v1h2V7z",
  issue = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1zM3 2v1H2v6h1v1h6V9h1V3H9V2zM5 5h2v2H5z",
  key = "M6 1h4v1h1v4h-1v1H6v1H5v1H4v2H1V8h1V7h1V6h1V5h1V2h1zM7 3v2h2V3z",
  list = "M1 2h2v2H1zM5 2h6v2H5zM1 5h2v2H1zM5 5h6v2H5zM1 8h2v2H1zM5 8h6v2H5z",
  lock = "M4 1h4v1h1v3h2v6H1V5h2V2h1zM5 2v1H4v2h4V3H7V2zM2 6v4h8V6zM5 7h2v2H5z",
  overview = "M1 1h4v4H1zM2 2v2h2V2zM7 1h4v4H7zM8 2v2h2V2zM1 7h4v4H1zM2 8v2h2V8zM7 7h4v4H7zM8 8v2h2V8z",
  paths = "M3 1h4v1h1v1h1v4H8v1h1v1h1v1h1v1H9v-1H8V9H7V8H3V7H2V6H1V3h1V2h1zM3 2v1H2v3h1v1h4V6h1V3H7V2z",
  plus = "M5 2h2v3h3v2H7v3H5V7H2V5h3z",
  pr = "M1 1h3v3H3v4h1v3H1V8h1V4H1zM2 2v1h1V2zM2 9v1h1V9zM7 1h1v1h2v1h1v8H8V8h1V4H8v1H7V4H6V3H5V2h2zM9 9v1h1V9z",
  private = "M4 1h4v1h1v3h2v6H1V5h2V2h1zM5 2v1H4v2h4V3H7V2zM2 6v4h8V6zM5 7h2v2H5z",
  remove = "M2 5h8v2H2z",
  repo = "M3 1h8v9H3v1H2v-1H1V3h1V2h1zM3 2v6h7V2H8v4L7 5 6 6V2z",
  search = "M3 1h4v1h1v1h1v4H8v1h1v1h1v1h1v1H9v-1H8V9H7V8H3V7H2V6H1V3h1V2h1zM3 2v1H2v3h1v1h4V6h1V3H7V2z",
  server = "M1 1h10v4H1zM2 2v2h8V2zM3 3h2v1H3zM1 7h10v4H1zM2 8v2h8V8zM3 9h2v1H3z",
  settings = "M1 3h2V2h3v1h5v1H6v1H3V4H1zM1 8h5V7h3v1h2v1H9v1H6V9H1z",
  shield = "M5 1h2v1h3v1h1v4h-1v1H9v1H8v1H7v1H5v-1H4V9H3V8H2V7H1V3h1V2h3zM5 3H3v4h1v1h1v1h2V8h1V7h1V3H7V2H5z",
  star = "M5 1h2v2h1v1h3v2h-1v1H9v2h1v2H8v-1H7V9H5v1H4v1H2V9h1V7H2V6H1V4h3V3h1zM5 4v1H3v1h1v3h1V8h2v1h1V6h1V5H7V4z",
  user = "M4 1h4v1h1v3H8v1H4V5H3V2h1zM5 2v1H4v1h1v1h2V4h1V3H7V2zM3 7h6v1h1v1h1v2H1V9h1V8h1zM4 8v1H3v1h6V9H8V8z",
  x = "M2 2h2v1h1v1h2V3h1V2h2v2H9v1H8v2h1v1h1v2H8V9H7V8H5v1H4v1H2V8h1V7h1V5H3V4H2z",
  wifi = "M3 2h6v1h2v1H9V3H3v1H1V3h2zM4 5h4v1h1v1H7V6H5v1H3V6h1zM5 8h2v2H5z",
  bluetooth = "M5 1h1v10H5zM3 3h1v1H3zM4 4h1v1H4zM4 7h1v1H4zM3 8h1v1H3zM6 1h1v1H6zM7 2h1v1H7zM8 3h1v1H8zM7 4h1v1H7zM6 5h1v2H6zM7 7h1v1H7zM8 8h1v1H8zM7 9h1v1H7zM6 10h1v1H6z",
  volume = "M1 4h3V3h1V2h2v8H5V9H4V8H1zM8 4h1v4H8zM10 2h1v8h-1z",
  volume_off = "M1 4h3V3h1V2h2v8H5V9H4V8H1zM8 4h1v1h1V4h1v1h-1v2h1v1h-1V7H9v1H8V7h1V5H8V4z",
  brightness = "M5 1h2v2H5zM5 9h2v2H5zM1 5h2v2H1zM9 5h2v2H9zM2 2h1v1H2zM9 2h1v1H9zM2 9h1v1H2zM9 9h1v1H9zM4 4h4v4H4z",
  battery = "M1 3h9v2h1v2h-1v2H1V3zM2 4v4h7V4H2zM3 5h4v2H3V5z",
  bell = "M5 1h2v1h2v2h1v4h1v1H1V8h1V4h1V2h2V1zM4 3h4v1h1v4H3V4h1V3zM5 10h2v1H5z",
  moon = "M4 1h3v1H6v1H4v4h1v1h1v1h2V8h1V7h1v3H9v1H5v-1H4V9H3V8H2V3h1V2h1V1z",
  power = "M5 1h2v5H5V1zM3 2h1v2H3v4h6V4H8V2h1v1h1v6H9v1H3V9H2V3h1V2z",
  mic = "M4 1h4v5H4V1zM2 5h1v2h6V5h1v3H7v2h2v1H3v-1h2V8H2V5z",
  headphones = "M3 2h6v1h1v6H8V6h1V4H3v2h1v3H2V3h1V2z",
  terminal = "M1 2h10v8H1V2zM2 3v6h8V3H2zM3 4h1v1h1v1H4v1H3V6h1V5H3V4zM6 7h3v1H6V7z",
  calendar = "M1 2h2V1h1v1h4V1h1v1h2v9H1V2zM2 4v6h8V4H2zM3 5h2v2H3V5zM7 5h2v2H7V5z",
  bolt = "M6 1h3v1H8v2h2v1H9v1H8v1H7v1H6v2H4V8h1V6H3V5h1V4h1V3h1V1z",
  keyboard = "M1 3h10v6H1V3zM2 4v4h8V4H2zM3 5h1v1H3zM5 5h1v1H5zM7 5h1v1H7zM3 7h6v1H3z",
  camera = "M4 2h4v1h3v7H1V3h3V2zM2 4v5h8V4H2zM5 5h2v3H5V5z",
  tune = "M1 3h4V2h2v3H5V4H1V3zM7 3h4v1H7V3zM1 8h2v1H1V8zM3 7h2v3H3V7zM5 8h6v1H5V8z",
  palette = "M3 1h6v1h2v5H9v1H7v2H4V9H2V7H1V3h2V2zM3 3h2v2H3zM7 3h2v2H7zM3 6h2v2H3z",
  play = "M3 2h2v1h2v1h2v1h1v2H9v1H7v1H5v1H3V2z",
  pause = "M2 2h3v8H2V2zM7 2h3v8H7V2z",
  skip_next = "M2 2h2v1h2v1h2v4H6v1H4v1H2V2zM9 2h2v8H9V2z",
  skip_prev = "M1 2h2v8H1V2zM8 2h2v8H8V9H6V8H4V4h2V3h2V2z",
  chevron_right = "M4 2h2v1h1v1h1v1h1v2H8v1H7v1H6v1H4V8h1V7h1V5H5V4H4V2z",
  expand_more = "M2 4h2v1h1v1h2V5h1V4h2v2H9v1H8v1H7v1H5V8H4V7H3V6H2V4z",
  dnd = "M3 1h6v1h1v1h1v6h-1v1H9v1H3v-1H2V9H1V3h1V2h1V1zM3 2v1H2v6h1v1h6V9h1V3H9V2H3zM3 5h6v2H3V5z",
  airplane = "M5 1h2v3h4v2H7v2h2v2H7V9H5v1H3V8h2V6H1V4h4V1z",
  display = "M1 2h10v7H1V2zM2 3v5h8V3H2zM4 10h4v1H4v-1z",
  memory = "M3 3h6v6H3V3zM4 4v4h4V4H4zM4 1h1v2H4V1zM7 1h1v2H7V1zM4 9h1v2H4V9zM7 9h1v2H7V9zM1 4h2v1H1V4zM1 7h2v1H1V7zM9 4h2v1H9V4zM9 7h2v1H9V7z",
  speed = "M3 2h6v1h1v1h1v4h-1v1H2V8H1V4h1V3h1V2zM3 3v1H2v4h8V4H9V3H3zM6 5h2v2H6V5z",
}

-- Material Symbols names to the sprite drawn for them.
local NAMES = {
  account_circle = "user",
  account_tree = "branch",
  add = "plus",
  book = "book",
  build = "builds",
  check = "check",
  check_small = "check",
  clear = "x",
  close = "x",
  code = "repo",
  content_copy = "copy",
  dashboard = "overview",
  database = "database",
  dns = "server",
  done = "check",
  error = "issue",
  folder = "folder",
  folder_open = "folder",
  fork_right = "fork",
  format_list_bulleted = "list",
  grid_view = "overview",
  hard_drive = "drive",
  inventory_2 = "box",
  key = "key",
  language = "globe",
  list = "list",
  lock = "lock",
  lock_outline = "private",
  menu_book = "book",
  merge = "pr",
  monitoring = "activity",
  person = "user",
  public = "globe",
  route = "paths",
  save = "disk",
  schedule = "clock",
  search = "search",
  security = "shield",
  settings = "settings",
  shield = "shield",
  star = "star",
  storage = "database",
  view_list = "list",
  vpn_key = "key",
  remove = "remove",
  wifi = "wifi",
  wifi_1_bar = "wifi",
  wifi_2_bar = "wifi",
  network_wifi = "wifi",
  bluetooth = "bluetooth",
  bluetooth_connected = "bluetooth",
  bluetooth_searching = "bluetooth",
  volume_up = "volume",
  volume_down = "volume",
  volume_mute = "volume_off",
  volume_off = "volume_off",
  brightness_6 = "brightness",
  brightness_high = "brightness",
  brightness_medium = "brightness",
  brightness_low = "brightness",
  light_mode = "brightness",
  dark_mode = "moon",
  battery_full = "battery",
  battery_charging_full = "battery",
  battery_std = "battery",
  notifications = "bell",
  notifications_active = "bell",
  notifications_none = "bell",
  power_settings_new = "power",
  mic = "mic",
  mic_none = "mic",
  headphones = "headphones",
  terminal = "terminal",
  calendar_today = "calendar",
  event = "calendar",
  bolt = "bolt",
  flash_on = "bolt",
  keyboard = "keyboard",
  camera = "camera",
  photo_camera = "camera",
  tune = "tune",
  palette = "palette",
  apps = "overview",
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
  nightlight = "moon",
  bedtime = "moon",
  computer = "display",
  monitor = "display",
  desktop_windows = "display",
  wallpaper = "display",
  screenshot = "camera",
  memory = "memory",
  speed = "speed",
}

local PLACE = { "id", "x", "y", "anchors", "visible", "opacity", "scale", "z", "translate_x", "translate_y",
  "rotation", "transform_origin_x", "transform_origin_y", "accessible_name", "accessible_hidden" }

return function(_, theme, draw)
  local H = (theme.extra or {}).halo or {}
  if not H.sprites then return end
  local P, icon = theme.P, draw.icon

  local function sprite(name)
    if type(name) == "function" then name = name() end
    return SPRITES[NAMES[name] or ""]
  end

  function draw.icon(name, size, color, props)
    local dyn = type(name) == "function"
    local static_d = not dyn and sprite(name) or nil
    if not dyn and not static_d then return icon(name, size, color, props) end
    props = props or {}
    size = size or 16
    local cell = math.max(1, math.floor(size / 12))
    local px = 12 * cell
    local w, h = props.width or size, props.height or size
    local fill = color or function() return P().window_fg end
    if not dyn then
      if w == px and h == px then
        local p = { width = px, height = px, view_box = { 0, 0, 12, 12 }, d = static_d,
          fill_rule = "evenodd", fill_color = fill }
        for _, key in ipairs(PLACE) do p[key] = props[key] end
        if p.accessible_name == nil and p.accessible_hidden == nil then p.accessible_hidden = true end
        if props.behavior then
          p.behavior = {}
          for key, value in pairs(props.behavior) do
            if key ~= "axes" then p.behavior[key == "color" and "fill_color" or key] = value end
          end
        end
        local path = ui.Path(p)
        if draw.reink_with then draw.reink_with(path, function(c) path.fill_color = c end) end
        return path
      end
      local p = { anchors = { center_in = true }, width = px, height = px, view_box = { 0, 0, 12, 12 },
        d = static_d, fill_rule = "evenodd", fill_color = fill }
      if props.behavior and props.behavior.color then p.behavior = { fill_color = props.behavior.color } end
      local path = ui.Path(p)
      local box = { width = w, height = h, path }
      for _, key in ipairs(PLACE) do box[key] = props[key] end
      if box.accessible_name == nil and box.accessible_hidden == nil then box.accessible_hidden = true end
      if props.behavior then
        local beh = {}
        for key, value in pairs(props.behavior) do
          if key ~= "axes" and key ~= "color" then beh[key] = value end
        end
        if next(beh) ~= nil then box.behavior = beh end
      end
      local node = ui.Item(box)
      if draw.reink_with then draw.reink_with(node, function(c) path.fill_color = c end) end
      return node
    end
    local face_props = { anchors = { center_in = true }, fill = props.fill,
      visible = function() return sprite(name) == nil end }
    if props.behavior and props.behavior.color then face_props.behavior = { color = props.behavior.color } end
    local face = icon(name, size, fill, face_props)
    local path_props = { anchors = { center_in = true }, width = px, height = px, view_box = { 0, 0, 12, 12 },
      d = function() return sprite(name) or "" end, fill_rule = "evenodd", fill_color = fill,
      visible = function() return sprite(name) ~= nil end }
    if props.behavior and props.behavior.color then path_props.behavior = { fill_color = props.behavior.color } end
    local path = ui.Path(path_props)
    local box = { width = w, height = h, face, path }
    for _, key in ipairs(PLACE) do box[key] = props[key] end
    if box.accessible_name == nil and box.accessible_hidden == nil then box.accessible_hidden = true end
    if props.behavior then
      local beh = {}
      for key, value in pairs(props.behavior) do
        if key ~= "axes" and key ~= "color" then beh[key] = value end
      end
      if next(beh) ~= nil then box.behavior = beh end
    end
    local node = ui.Item(box)
    if draw.reink_with then
      draw.reink_with(node, function(c) path.fill_color = c face.color = c end)
    end
    return node
  end
end
