-- The machine as the shell reads it, from morf's library services: power
-- (UPower), media (MPRIS), audio (the default sink), the network
-- (NetworkManager), Bluetooth (BlueZ) and the backlight. Each reads as
-- empty while its service is absent; a binding that reads one follows it.

local morf = require("morf")
local config = require("config")
local sysinfo = require("lib.services.sysinfo")

local services = {}

local function bind(open)
  local ok, binding = pcall(open)
  if ok then return binding end
  morf.log("warn", "chillpill: " .. tostring(binding))
  return nil
end

services.power = bind(function() return morf.service("power") end)
services.media = bind(function() return morf.service("media") end)
services.net = bind(function() return require("lib.services.networkmanager").connect() end)
services.bt = bind(function() return require("lib.services.bluez").connect() end)

local function percent(v) return math.floor((v or 0) * 100 + 0.5) end
services.percent = percent

--- `{ present, percent, charging, on_battery }`.
function services.battery()
  local state = services.power and services.power.state
  if not (state and state.available and state.display.present) then
    return { present = false, percent = 0, charging = false, on_battery = false }
  end
  return { present = true, percent = math.floor(state.display.percentage or 0), charging = state.display.charging,
    on_battery = state.on_battery }
end

--- The battery's symbol by its charge.
function services.battery_icon()
  local b = services.battery()
  if not b.present then return "power" end
  if b.charging then return "battery_charging_full" end
  if b.percent <= 15 then return "battery_alert" end
  local steps = { "battery_0_bar", "battery_1_bar", "battery_2_bar", "battery_3_bar", "battery_4_bar",
    "battery_5_bar", "battery_6_bar", "battery_full" }
  return steps[math.min(#steps, math.floor(b.percent / 100 * (#steps - 1) + 0.5) + 1)]
end

local function sink()
  local audio = morf.audio
  return audio and audio.default_sink and audio.default_sink() or nil
end

--- `{ level (0..1.5), muted, present }`.
function services.volume()
  local row = sink()
  if not row then return { level = 0, muted = false, present = false } end
  return { level = row.volume or 0, muted = row.muted == true, present = true }
end

function services.volume_icon()
  local v = services.volume()
  if v.muted or v.level <= 0 then return "volume_off" end
  return v.level < 0.5 and "volume_down" or "volume_up"
end

function services.set_volume(level)
  local row = sink()
  if row then morf.audio.set_volume(row.id, math.max(0, math.min(1.5, level))) end
end

function services.step_volume(by) services.set_volume(services.volume().level + by) end

function services.toggle_mute()
  local row = sink()
  if row then morf.audio.set_mute(row.id, not row.muted) end
end

--- The backlight, 0..1; nil without one.
function services.brightness()
  local light = sysinfo.backlight()
  if not light or not light.name then return nil end
  return (light.percent or 0) / 100
end

function services.set_brightness(level)
  local value = percent(math.max(0.01, math.min(1, level)))
  if sysinfo.set_brightness(value) then return end
  services.run { "brightnessctl", "set", value .. "%" }
end

--- `{ kind ("wifi", "wired" or "none"), ssid, strength, vpn, address }`.
function services.network()
  local state = services.net and services.net.state
  if not (state and state.available) then return { kind = "none", ssid = "", strength = 0, vpn = false, address = "" } end
  local vpn, address = false, ""
  for i = 1, state.vpn_connections:len() do vpn = vpn or state.vpn_connections:get(i).active == true end
  for i = 1, state.devices:len() do
    local device = state.devices:get(i)
    if address == "" and (device.ip4 or "") ~= "" and device.type ~= "loopback" then address = device.ip4 end
  end
  if state.wired.connected then return { kind = "wired", ssid = "Wired", strength = 100, vpn = vpn, address = address } end
  if state.wifi.connected then
    return { kind = "wifi", ssid = state.wifi.ssid, strength = state.wifi.strength, vpn = vpn, address = address }
  end
  return { kind = "none", ssid = "", strength = 0, vpn = vpn, address = "" }
end

function services.network_icon()
  local n = services.network()
  if n.kind == "wired" then return "lan" end
  if n.kind == "none" then return "wifi_off" end
  if n.strength < 34 then return "wifi_1_bar" end
  return n.strength < 67 and "wifi_2_bar" or "wifi"
end

function services.wifi_enabled()
  local state = services.net and services.net.state
  return state and state.available and state.wifi_enabled or false
end

function services.set_wifi(on)
  if services.net then services.net.set_wifi(on) end
end

--- `{ available, powered, connected }`.
function services.bluetooth()
  local state = services.bt and services.bt.state
  if not (state and state.available) then return { available = false, powered = false, connected = 0 } end
  return { available = true, powered = state.powered == true, connected = state.connected_count or 0 }
end

function services.set_bluetooth(on)
  if services.bt then services.bt.set_powered(on) end
end

--- The player the shell shows, or nil.
function services.player()
  local state = services.media and services.media.state
  if not (state and state.available and state.active.name ~= "") then return nil end
  return state.active
end

--- Runs a command the shell does not wait on; its outcome to `done`.
function services.run(argv, done)
  local ok, problem = pcall(morf.process.run, argv, function(result) if done then done(result) end end)
  if not ok then morf.log("warn", "chillpill: " .. tostring(problem)) end
end

--- Starts a program that outlives the shell; a string runs in `sh`.
function services.launch(command, terminal)
  if type(command) == "string" then command = { "sh", "-c", command } end
  if terminal then
    local wrapped = { config.defaultTerminal, "-e" }
    for _, word in ipairs(command) do wrapped[#wrapped + 1] = word end
    command = wrapped
  end
  local ok, problem = pcall(morf.process.detach, command)
  if not ok then morf.log("warn", "chillpill: " .. tostring(problem)) end
end

return services
