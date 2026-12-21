-- The control center: the player, four quick tiles (Wi-Fi, silent, a
-- timer and Bluetooth) whose arrows open their lists, the volume and the
-- brightness, and the notifications so far.

local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local composites = require("lib.kit.composites")
local config = require("config")
local services = require("services")
local notify = require("notify")

local control = {}

local W, PAD, GAP = 380, 16, 12
local TILE = (W - GAP) / 2

-- Which list is open under the tiles: "", "wifi", "bluetooth" or "timer".
control.detail = morf.signal("chillpill.control.detail", "")
-- Filled in by init.lua: the OSD, and a password asked for a network.
control.osd = function() end
control.prompt = function() end

-- ------------------------------------------------------------------- timer --

control.timer = morf.state { running = false, preset = 1, left = 0 }
local timer = control.timer

local function minutes() return config.timerPresets[timer.preset] or 5 end

function control.start_timer(preset)
  if preset then timer.preset = preset end
  timer.left, timer.running = minutes() * 60, true
end

function control.stop_timer() timer.running, timer.left = false, 0 end

--- Counts a running timer down; at zero it says so.
function control.timer_tick(step_ms)
  if not timer.running then return end
  timer.left = math.max(0, timer.left - (step_ms or 500) / 1000)
  if timer.left > 0 then return end
  control.stop_timer()
  control.osd("timer", 1)
  notify.local_notice("Timer", "Time's up", minutes() .. " min timer finished", "timer")
end

local function clock(seconds)
  seconds = math.ceil(seconds)
  return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

-- ------------------------------------------------------------------- lists --

local wifi_rows, bt_rows, timer_rows = morf.list_model({}), morf.list_model({}), morf.list_model({})

morf.effect("chillpill.control.wifi", function()
  local rows, aps = {}, services.net and services.net.state.access_points
  for i = 1, aps and aps:len() or 0 do
    local ap = aps:get(i)
    rows[#rows + 1] = { key = ap.key, title = ap.ssid, ap = ap,
      icon = ap.strength < 34 and "wifi_1_bar" or (ap.strength < 67 and "wifi_2_bar" or "wifi"),
      subtitle = ap.secure and ap.security or "open",
      trailing = ap.in_use and "Connected" or (ap.known and "Saved" or nil) }
  end
  wifi_rows:replace(rows, "key")
end)

morf.effect("chillpill.control.bluetooth", function()
  local rows, devices = {}, services.bt and services.bt.state.devices
  for i = 1, devices and devices:len() or 0 do
    local device = devices:get(i)
    rows[#rows + 1] = { key = device.path, title = device.alias, device = device,
      icon = device.connected and "bluetooth_connected" or "bluetooth",
      subtitle = device.paired and "Paired" or "Nearby", trailing = device.connected and "Connected" or nil }
  end
  bt_rows:replace(rows, "key")
end)

local presets = {}
for index, value in ipairs(config.timerPresets) do
  presets[index] = { key = tostring(index), title = value .. " min", icon = "timer", preset = index }
end
timer_rows:replace(presets, "key")

local function join(row)
  local ap, net = row.ap, services.net
  if not net then return end
  if ap.in_use then net.disconnect() return end
  if ap.known or not ap.secure then net.connect(ap) return end
  control.prompt("Password for " .. ap.ssid, function(password) net.connect(ap, password) end)
end

local function pair(row)
  local bt, device = services.bt, row.device
  if not bt then return end
  if device.connected then bt.disconnect(device.path) else bt.connect(device.path) end
end

--- Opens one list under the tiles, or closes it when it is open.
function control.open_detail(name)
  control.detail:set(control.detail:get() == name and "" or name)
  if control.detail:get() == "wifi" and services.net then services.net.request_scan() end
  if control.detail:get() == "bluetooth" and services.bt then services.bt.start_discovery() end
end

-- -------------------------------------------------------------------- view --

local function detail_list(name, rows, on_activated, empty)
  local list = widgets.list_view { id = "chillpill-" .. name .. "-list", rows = rows, width = W, height = 220,
    row_height = 48, placeholder = empty,
    on_activated = function(index)
      local row = rows:get(index)
      if row then on_activated(row) end
    end }
  return ui.Item { width = W, height = function() return control.detail:get() == name and 220 or 0 end,
    visible = function() return control.detail:get() == name end, clip = true, list }
end

local function tile(id, spec)
  spec.id, spec.width, spec.height = "chillpill-tile-" .. id, TILE, 56
  if spec.has_detail then
    spec.detail_open = function() return control.detail:get() == id end
    spec.on_detail_toggled = function() control.open_detail(id) end
  end
  return (widgets.quick_tile(spec))
end

local function slider(id, icon, value, set)
  return ui.Row { gap = 8, align = "center",
    widgets.image { icon = icon, pixel_size = 20 },
    widgets.scale { id = "chillpill-" .. id, width = W - 92, from = 0, to = 1, value = value, on_moved = set },
    (widgets.label { width = 56, horizontal_alignment = "right", variant = "numeric",
      text = function() return services.percent(value()) .. "%" end }) }
end

local function player()
  local function active() return services.player() end
  local function field(name) return function() local p = active() return p and p[name] or 0 end end
  return ui.Column { gap = 4, visible = function() return active() ~= nil end,
    widgets.label { width = W, elide = "right", variant = "heading",
      text = function() local p = active() return p and p.title or "" end },
    widgets.label { width = W, elide = "right", variant = "dim",
      text = function() local p = active() return p and table.concat(p.artist or {}, ", ") or "" end },
    (composites.media_controls { id = "chillpill-player", width = W, volume = false,
      playing = function() local p = active() return p ~= nil and p.playing end,
      position = field("position"), length = field("length"),
      on_play_pause = function() services.media.play_pause() end,
      on_previous = function() services.media.previous() end,
      on_next = function() services.media.next() end,
      on_seek = function(seconds) services.media.set_position(seconds) end }) }
end

--- The panel, `top` px down, shown while `shown()`. Returns the node.
function control.build(top, shown)
  local column = ui.Column { x = PAD, y = PAD, gap = GAP,
    player(),
    ui.Row { gap = GAP,
      tile("wifi", { icon = services.network_icon, title = "Wi-Fi", has_detail = true,
        subtitle = function() local n = services.network() return n.kind == "none" and "Off" or n.ssid end,
        active = services.wifi_enabled, on_toggled = services.set_wifi }),
      tile("silent", { icon = function() return notify.silent:get() and "notifications_off" or "notifications" end,
        title = "Silent", subtitle = function() return notify.silent:get() and "On" or "Off" end,
        active = function() return notify.silent:get() end,
        on_toggled = function(on) notify.silent:set(on) end }) },
    ui.Row { gap = GAP,
      tile("timer", { icon = "timer", title = "Timer", has_detail = true,
        subtitle = function() return timer.running and clock(timer.left) or (minutes() .. " min") end,
        active = function() return timer.running end,
        on_toggled = function(on) if on then control.start_timer() else control.stop_timer() end end }),
      tile("bluetooth", { icon = function() return services.bluetooth().powered and "bluetooth" or "bluetooth_disabled" end,
        title = "Bluetooth", has_detail = true,
        subtitle = function()
          local b = services.bluetooth()
          if not b.powered then return "Off" end
          return b.connected > 0 and (b.connected .. " connected") or "On"
        end,
        active = function() return services.bluetooth().powered end, on_toggled = services.set_bluetooth }) },
    detail_list("wifi", wifi_rows, join, "No networks"),
    detail_list("bluetooth", bt_rows, pair, "No devices"),
    detail_list("timer", timer_rows, function(row) control.start_timer(row.preset) end),
    slider("volume", services.volume_icon, function() return math.min(1, services.volume().level) end,
      services.set_volume),
    ui.Item { width = W, height = 38, visible = function() return services.brightness() ~= nil end,
      slider("brightness", function() return "brightness_medium" end,
        function() return services.brightness() or 0 end, services.set_brightness) },
    notify.build_center(W) }
  return widgets.box { id = "chillpill-control", variant = "card", orientation = "vertical", visible = shown,
    anchors = { top = true, horizontal_center = true, top_margin = top },
    ui.Item { width = W + 2 * PAD, height = function() return (column.layout_height or 0) + 2 * PAD end, column } }
end

return control
