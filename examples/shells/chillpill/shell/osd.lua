-- The on-screen display: a level OSD near the bottom that shows the
-- volume, the brightness or the battery as it changes, for
-- `osdDuration`, held while the pointer is on it.

local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local config = require("config")
local services = require("services")

local osd = {}

local ICONS = { brightness = "brightness_medium", timer = "timer" }
local ctl, t

local function icon(kind, muted)
  if kind == "volume" then return muted and "volume_off" or "volume_up" end
  if kind == "battery" then return services.battery_icon() end
  return ICONS[kind] or "info"
end

--- Shows one kind at `level` (0..1, or what the shell reads now).
function osd.show(kind, level, muted)
  if level == nil then
    if kind == "volume" then
      local v = services.volume()
      level, muted = v.level, v.muted
    elseif kind == "brightness" then level = services.brightness() or 0
    elseif kind == "battery" then level = services.battery().percent / 100
    else level = 1 end
  end
  if ctl then ctl.show(kind, level, muted == true) end
end

--- Whether it is showing.
function osd.visible() return t ~= nil and t.visible == true end

-- A change after the first reading shows it: the first is the services
-- filling in, not a key being pressed.
local function watch(name, read, show)
  local last
  morf.effect("chillpill.osd." .. name, function()
    local now = read()
    if last ~= nil and now ~= last then show(now) end
    last = now
  end)
end

watch("volume", function()
  local v = services.volume()
  return v.present and (services.percent(v.level) .. (v.muted and "m" or "")) or nil
end, function() osd.show("volume") end)
watch("brightness", function()
  local b = services.brightness()
  return b and services.percent(b) or nil
end, function() osd.show("brightness") end)
watch("battery", function()
  local b = services.battery()
  if not b.present then return nil end
  return (b.charging and "charging" or "") .. ((b.on_battery and b.percent <= 15) and "low" or "")
end, function() osd.show("battery") end)

function osd.build()
  local node
  node, t, ctl = widgets.level_osd { id = "chillpill-osd", kind = "volume", maximum = 1,
    timeout = config.osdDuration, width = 320, icon = icon }
  return ui.Item { anchors = { horizontal_center = true, bottom = true, bottom_margin = 96 },
    width = 320, height = 56, node }
end

return osd
