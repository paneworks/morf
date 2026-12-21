-- The pill: a panel centred under the top edge with the modules the config
-- lists, left to right -- battery, volume, workspaces, network, clock, and
-- also bluetooth, weather and vpn. Each is a tray icon with its reading
-- beside it; a press opens the panel it belongs to, and the wheel over the
-- volume or the workspaces changes them.

local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local clock = require("lib.util.clock")
local config = require("config")
local services = require("services")
local hypr = require("hypr")

local bar = {}

bar.HEIGHT = 40
local PAD = 14

--- What the pill takes from the top of the output: the gap above it, the
--- pill, and the gap below less what the compositor keeps between the
--- reserved zone and the windows.
function bar.zone()
  return config.pillTopMargin + bar.HEIGHT + math.max(0, config.pillBottomMargin - hypr.gaps_out())
end

-- What a press on a module opens; init.lua fills these in.
bar.open = {
  control = function() end,
  dashboard = function() end,
  wifi = function() end,
  bluetooth = function() end,
}

local ctl

local function module(name, spec)
  local icon = widgets.tray_icon { id = "chillpill-" .. name, icon = spec.icon, title = spec.title,
    on_activated = spec.on_activated, on_secondary_activated = spec.on_secondary,
    on_scrolled = spec.on_scrolled }
  if not spec.label then return icon end
  return ui.Row { gap = 2, align = "center", icon,
    widgets.label { text = spec.label, variant = "caption_heading" } }
end

local function workspaces()
  local function shown()
    local _ = hypr.state.serial
    return hypr.rows
  end
  local function current()
    for index, row in ipairs(shown()) do
      if row.active then return index end
    end
    return #shown() == 0 and 1 or 0
  end
  local function occupied()
    local out = {}
    for index, row in ipairs(shown()) do
      if row.exists then out[#out + 1] = index end
    end
    return out
  end
  return widgets.workspace_indicator { id = "chillpill-workspaces",
    count = function() return math.max(1, #shown() == 0 and config.maxWorkspaces or #shown()) end,
    current = current, occupied = occupied,
    on_activated = function(index)
      local row = hypr.rows[index]
      if row then hypr.go_to(row.id) end
    end }
end

local MODULES = {
  battery = function()
    if not services.battery().present then return nil end
    return module("battery", { icon = services.battery_icon, title = "Battery",
      label = function() return services.battery().percent .. "%" end,
      on_activated = function() bar.open.dashboard() end })
  end,
  volume = function()
    return module("volume", { icon = services.volume_icon, title = "Volume",
      label = function() return services.percent(services.volume().level) .. "%" end,
      on_activated = function() bar.open.control() end, on_secondary = services.toggle_mute,
      on_scrolled = function(delta) services.step_volume((delta or 0) < 0 and 0.05 or -0.05) end })
  end,
  workspaces = workspaces,
  network = function()
    return module("network", { icon = services.network_icon, title = "Network",
      label = function()
        local n = services.network()
        if n.kind == "none" then return "Offline" end
        if not config.showSensitiveInfo then return n.kind == "wifi" and "Wi-Fi" or "Wired" end
        return n.ssid
      end,
      on_activated = function() bar.open.wifi() end })
  end,
  bluetooth = function()
    return module("bluetooth", { title = "Bluetooth",
      icon = function()
        local b = services.bluetooth()
        if not b.powered then return "bluetooth_disabled" end
        return b.connected > 0 and "bluetooth_connected" or "bluetooth"
      end,
      on_activated = function() bar.open.bluetooth() end })
  end,
  vpn = function()
    return module("vpn", { title = "VPN",
      icon = function() return services.network().vpn and "vpn_key" or "vpn_key_off" end,
      on_activated = function() bar.open.control() end })
  end,
  weather = function()
    local weather = require("weather")
    return module("weather", { title = "Weather", icon = function() return weather.state.icon end,
      label = function() return weather.state.temperature ~= "" and weather.state.temperature or "--" end,
      on_activated = function() bar.open.dashboard() end })
  end,
  clock = function()
    return widgets.button { id = "chillpill-clock", variant = "flat", height = 28,
      label = function() return clock.format(config.clockFormat == "12h" and "%I:%M %p" or "%H:%M") end,
      on_clicked = function() bar.open.dashboard() end }
  end,
}

--- Shows a pill that hides itself, as the pointer reaches the top edge.
function bar.reveal() if ctl then ctl.edge_reached() end end

--- Keeps a hiding pill shown while one of its panels is open.
function bar.hold(on) if ctl then ctl.hold(on) end end

--- The pill. Returns the node.
function bar.build()
  local row = ui.Row { gap = 10, align = "center" }
  for _, name in ipairs(config.pillModules) do
    local make = MODULES[name]
    local node = make and make()
    if node then ui.reparent(node, row) end
  end
  local node, _
  node, _, ctl = widgets.panel { id = "chillpill-pill", edge = "top", size = bar.HEIGHT,
    exclusive = false, autohide = config.pillOnHover, hide_delay = 400, peek = 0,
    anchors = { top = true, horizontal_center = true, top_margin = config.pillTopMargin },
    width = function() return (row.layout_width or 0) + 2 * PAD end,
    center = { row } }
  return node
end

return bar
