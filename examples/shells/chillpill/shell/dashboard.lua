-- The mini dashboard: who and where (the picture, the user and host, the
-- uptime and the battery, the address and the traffic), the session's
-- buttons (lock, silent, reboot and power off, the last two pressed twice
-- within three seconds), a calendar marking the public holidays, and the
-- weather.

local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local composites = require("lib.kit.composites")
local sysinfo = require("lib.services.sysinfo")
local config = require("config")
local services = require("services")
local notify = require("notify")
local weather = require("weather")

local dashboard = {}

local W, PAD, GAP = 300, 16, 12

local day = morf.signal("chillpill.dashboard.day", morf.time.format("%Y-%m-%d"))
local armed = morf.signal("chillpill.dashboard.armed", "")
local holidays = morf.signal("chillpill.dashboard.holidays", {})

local function fetch_holidays()
  if config.country == "" then return end
  local year = morf.time.format("%Y")
  services.run({ "curl", "-sL", "--max-time", "15",
    "https://date.nager.at/api/v3/PublicHolidays/" .. year .. "/" .. config.country }, function(result)
    local ok, list = pcall(morf.json.decode, result.ok and result.stdout or "")
    if not ok or type(list) ~= "table" then return end
    local by_date = {}
    for _, entry in ipairs(list) do
      if type(entry) == "table" and entry.date then by_date[entry.date] = entry.localName or entry.name end
    end
    holidays:set(by_date)
  end)
end
fetch_holidays()

local function uptime()
  local seconds = math.floor(sysinfo.system().uptime or 0)
  local days, hours, minutes = seconds // 86400, seconds % 86400 // 3600, seconds % 3600 // 60
  if days > 0 then return ("up %dd %dh"):format(days, hours) end
  return ("up %dh %dm"):format(hours, minutes)
end

local function rate(bytes)
  bytes = bytes or 0
  if bytes >= 1048576 then return ("%.1f MB/s"):format(bytes / 1048576) end
  return ("%.0f KB/s"):format(bytes / 1024)
end

local function picture()
  if config.displayPicture ~= "" then return config.displayPicture end
  local face = config.home .. "/.face"
  return morf.fs.exists(face) and face or nil
end

--- Runs `command` on the second press within three seconds.
local function twice(name, command)
  return function()
    if armed:get() ~= name then
      armed:set(name)
      morf.time.timer(3000, function() if armed:get() == name then armed:set("") end end, false)
      return
    end
    armed:set("")
    services.launch(command)
  end
end

local function power_button(name, icon, command)
  return (widgets.button { id = "chillpill-" .. name, width = 44, height = 44, variant = "circular",
    icon = function() return armed:get() == name and "priority_high" or icon end,
    accessible_name = name, on_clicked = twice(name, command) })
end

local function profile()
  return ui.Column { gap = GAP,
    ui.Row { gap = GAP, align = "center",
      widgets.avatar { size = 64, custom_image = picture(),
        text = function() return sysinfo.system().user or "" end },
      ui.Column { gap = 2,
        widgets.label { variant = "title_4", text = function() return sysinfo.system().user or "" end },
        widgets.label { variant = "dim", text = function() return "@" .. (sysinfo.system().hostname or "") end },
        widgets.label { variant = "caption", text = uptime } } },
    widgets.label { variant = "caption", visible = function() return services.battery().present end,
      text = function()
        local b = services.battery()
        return ("Battery %d%%%s"):format(b.percent, b.charging and ", charging" or "")
      end },
    widgets.label { variant = "caption", visible = config.showSensitiveInfo,
      text = function()
        local address = services.network().address
        return address ~= "" and address or "No address"
      end },
    widgets.label { variant = "caption numeric",
      text = function()
        local net = sysinfo.network()
        return ("down %s  up %s"):format(rate(net.rx_rate), rate(net.tx_rate))
      end },
    ui.Row { gap = 8,
      widgets.button { id = "chillpill-lock", icon = "lock", width = 44, height = 44, variant = "circular",
        accessible_name = "Lock", on_clicked = function() services.launch(config.screenLockAppCommand) end },
      widgets.toggle_button { id = "chillpill-silent", width = 44, height = 44, variant = "circular",
        icon = function() return notify.silent:get() and "notifications_off" or "notifications" end,
        accessible_name = "Silent", checked = function() return notify.silent:get() end,
        on_toggled = function(on) notify.silent:set(on) end },
      power_button("reboot", "restart_alt", { "systemctl", "reboot" }),
      power_button("poweroff", "power_settings_new", { "systemctl", "poweroff" }) } }
end

local function forecast()
  local state = weather.state
  local days = ui.Row { gap = GAP }
  for i = 1, 3 do
    local function at(name) return function() local row = state.days:get(i) return row and row[name] or "" end end
    ui.reparent(ui.Column { gap = 2, width = (W - 2 * GAP) / 3,
      widgets.label { variant = "caption_heading", text = at("name") },
      widgets.image { pixel_size = 20, icon = function() local row = state.days:get(i) return row and row.icon or "cloud" end },
      widgets.label { variant = "caption", text = function() return at("high")() .. " " .. at("low")() end } }, days)
  end
  return ui.Column { gap = 6,
    ui.Row { gap = GAP, align = "center",
      widgets.image { pixel_size = 36, icon = function() return state.icon end },
      ui.Column { gap = 2,
        widgets.label { variant = "title_3", text = function() return state.ready and state.temperature or "--" end },
        widgets.label { variant = "dim", width = W - 60, elide = "right",
          text = function() return state.ready and state.description or state.error end } } },
    widgets.label { variant = "caption", visible = function() return state.ready end,
      text = function()
        return ("%s  feels %s  %s  sunrise %s  sunset %s"):format(state.location, state.feels, state.humidity,
          state.sunrise, state.sunset)
      end, width = W, wrap = true },
    days }
end

local function calendar()
  local node = composites.calendar { id = "chillpill-calendar", width = W,
    value = function() return day:get() end, on_date_changed = function(date) day:set(date) end,
    marked = function(date) return holidays:get()[date] ~= nil end }
  return ui.Column { gap = 6, node,
    widgets.label { variant = "caption accent", width = W, elide = "right",
      text = function() return holidays:get()[day:get()] or "" end } }
end

--- The panel, `top` px down, shown while `shown()`. Returns the node.
function dashboard.build(top, shown)
  local row = ui.Row { x = PAD, y = PAD, gap = 2 * PAD,
    ui.Column { gap = 2 * GAP, width = W, profile(), forecast() },
    calendar() }
  return widgets.box { id = "chillpill-dashboard", variant = "card", orientation = "vertical", visible = shown,
    anchors = { top = true, horizontal_center = true, top_margin = top },
    ui.Item { width = function() return (row.layout_width or 0) + 2 * PAD end,
      height = function() return (row.layout_height or 0) + 2 * PAD end, row } }
end

return dashboard
