-- ChillPill, on morf: the pill bar for Hyprland
-- (github.com/LUCKYS1NGHH/ChillPill-Shell) made of morf's shell archetypes
-- and kit widgets, drawn by its own skin (skins/chillpill) unless the
-- appearance names another.
--
-- The pill and every panel that takes only the pointer live on one
-- fullscreen layer surface; the launcher, clipboard manager, wallpaper
-- switcher and password prompt each get a layer surface with the keyboard.
-- The IPC verbs, sent by the same example given one (`chillpill launcher`):
--
--   launcher   cliphist   control   dashboard   wallpapers   wifi   bluetooth
--   toggle <name>   close   osd <kind> [level]   notify <summary> [body]   skin
--
-- Settings are read from ~/.config/chillpill/config.json; see config.lua.

local morf = require("morf")
local ui = require("morf.ui")
local appearance = require("lib.kit.appearance")

appearance.DEFAULTS.skin = "chillpill"
appearance.DEFAULTS.scheme = "dark"
appearance.reload()
local live = require("lib.kit.live")
live.start()

local sysinfo = require("lib.services.sysinfo")
local config = require("config")
local hypr = require("hypr")
local bar = require("bar")
local notify = require("notify")
local osd = require("osd")
local control = require("control")
local dashboard = require("dashboard")
local mediapopup = require("mediapopup")
local keyboard = require("keyboard")
local launcher = require("launcher")
local cliphist = require("cliphist")
local wallpapers = require("wallpapers")
local widgets = require("lib.kit.widgets")

local screen = (morf.screens or {})[1] or {}
local WIDTH, HEIGHT = tonumber(screen.width) or 1920, tonumber(screen.height) or 1080

morf.surface.namespace = "chillpill"
morf.surface.width, morf.surface.height = WIDTH, HEIGHT
morf.surface.anchors = { top = true, left = true, right = true, bottom = true }
morf.surface.layer = "top"
morf.surface.keyboard_focus = "none"
-- The overlay reserves the pill's zone at the top, unless the pill hides.
morf.surface.exclusive_zone = -1
morf.surface.reserve = { top = config.pillOnHover and 0 or bar.zone() }

local TOP = config.pillTopMargin + bar.HEIGHT + 10

-- ------------------------------------------------------------------ panels --

-- Which panel is open, one at a time: "", "control" or "dashboard".
local panel = morf.signal("chillpill.panel", morf.env("CHILLPILL_OPEN") or "")
local function is_open(name) return function() return panel:get() == name end end

local function set_panel(name)
  panel:set(name)
  bar.hold(name ~= "")
  if name ~= "control" then control.detail:set("") end
end

local function toggle(name) set_panel(panel:get() == name and "" or name) end

local function open_detail(name)
  if panel:get() ~= "control" then set_panel("control") end
  control.open_detail(name)
end

bar.open.control = function() toggle("control") end
bar.open.dashboard = function() toggle("dashboard") end
bar.open.wifi = function() open_detail("wifi") end
bar.open.bluetooth = function() open_detail("bluetooth") end
control.osd = osd.show

-- -------------------------------------------------------------------- look --

-- What each surface holds, built again from its state after a skin switch.
local mounts = {}
local function mount(holder, build, window)
  local entry = { holder = holder, build = build }
  entry.node = build()
  ui.reparent(entry.node, holder)
  mounts[#mounts + 1] = entry
  live.surface(holder, window)
end
live.before_switch(function()
  for _, entry in ipairs(mounts) do
    if entry.node then ui.destroy(entry.node, true) end
    entry.node = nil
  end
end)
live.on_switch(function()
  for _, entry in ipairs(mounts) do
    entry.node = entry.build()
    ui.reparent(entry.node, entry.holder)
  end
  bar.hold(panel:get() ~= "")
end)

-- `CHILLPILL_ONLY=bar|control|dashboard|notify|media|osd` builds one part.
local only = morf.env("CHILLPILL_ONLY") or ""
local function part(name, build, ...)
  if only ~= "" and only ~= name then return ui.Item { width = 1, height = 1 } end
  return build(...)
end

local scene = ui.Item { width = WIDTH, height = HEIGHT,
  -- A press on the desktop closes the open panel; there only while one is.
  ui.MouseArea { anchors = { fill = true }, z = -10, visible = function() return panel:get() ~= "" end,
    on_clicked = function() set_panel("") end },
  -- The top edge shows a pill that hides.
  ui.MouseArea { anchors = { left = true, right = true, top = true }, height = 2, z = 10,
    visible = config.pillOnHover, on_entered = bar.reveal } }

mount(scene, function()
  local function busy() return panel:get() ~= "" end
  return ui.Item { anchors = { fill = true },
    part("control", control.build, TOP, is_open("control")),
    part("dashboard", dashboard.build, TOP, is_open("dashboard")),
    ui.Item { anchors = { top = true, horizontal_center = true, top_margin = TOP }, width = 380, height = 1,
      visible = function() return not busy() end, part("notify", notify.build_popups) },
    part("media", mediapopup.build, TOP + 8, busy),
    part("osd", osd.build),
    part("bar", bar.build) }
end)

if hypr.available then morf.time.timer(40, hypr.tick, true) end
morf.time.timer(500, function() control.timer_tick(500) end, true)

-- ------------------------------------------------------------------ prompt --

-- A password, asked on a surface of its own so it can take the keyboard.
local prompt_title = morf.signal("chillpill.prompt.title", "")
local prompt_answer, prompt_input, prompt
prompt = keyboard.surface({ name = "prompt", width = 420, height = 140,
  build = function()
    local field
    field, prompt_input = widgets.password_entry { id = "chillpill-password", width = 372, height = 44,
      placeholder = "Password",
      on_accepted = function(text)
        local answer = prompt_answer
        prompt_answer = nil
        prompt.close()
        if answer then answer(text) end
      end,
      on_escape = function()
        prompt_answer = nil
        prompt.close()
      end }
    return widgets.box { variant = "card", orientation = "vertical",
      ui.Item { width = 420, height = 140,
        ui.Column { x = 24, y = 24, gap = 14,
          widgets.label { variant = "heading", text = function() return prompt_title:get() end }, field } } }
  end,
  on_open = function() if prompt_input then prompt_input.text = "" end end }, mount)

control.prompt = function(title, answer)
  prompt_title:set(title)
  prompt_answer = answer
  prompt.open()
end

launcher.surface(mount)
cliphist.surface(mount)
wallpapers.surface(mount)
live.blend(live.active())

-- --------------------------------------------------------------------- IPC --

-- Every output runs this file, and a verb reaches each; the instance on the
-- focused monitor acts, the others answer nothing.
local own_output = screen.name or ""
local function here(verb)
  return function(...)
    if hypr.state.monitor ~= "" and hypr.state.monitor ~= own_output then return end
    return verb(...)
  end
end

local closers = { launcher.close, cliphist.close, wallpapers.close, prompt.close }
local function solo(open_one)
  return function()
    for _, close in ipairs(closers) do close() end
    set_panel("")
    return open_one()
  end
end

local PANELS = { control = "control", controlCenter = "control", dashboard = "dashboard",
  miniDashboard = "dashboard" }
local SURFACES = { launcher = launcher, appLauncher = launcher, cliphist = cliphist, clipboard = cliphist,
  wallpapers = wallpapers, wallpaperSwitcher = wallpapers }

morf.ipc.control = here(function() toggle("control") return panel:get() end)
morf.ipc.dashboard = here(function() toggle("dashboard") return panel:get() end)
morf.ipc.wifi = here(function() open_detail("wifi") return control.detail:get() == "wifi" end)
morf.ipc.bluetooth = here(function() open_detail("bluetooth") return control.detail:get() == "bluetooth" end)
morf.ipc.launcher = here(solo(launcher.toggle))
morf.ipc.cliphist = here(solo(cliphist.toggle))
morf.ipc.wallpapers = here(solo(wallpapers.toggle))
morf.ipc.toggle = here(function(name)
  if PANELS[name] then toggle(PANELS[name]) return panel:get() end
  if SURFACES[name] then return solo(SURFACES[name].toggle)() end
  return panel:get()
end)
-- Every instance closes: a panel may be open on any of them.
morf.ipc.close = function()
  set_panel("")
  for _, close in ipairs(closers) do close() end
  return "closed"
end
-- Which skin draws it now.
morf.ipc.skin = function()
  local kit = live.active()
  return kit and kit.package and kit.package.id or ""
end
morf.ipc.osd = here(function(kind, level)
  osd.show(kind or "volume", level and tonumber(level) and tonumber(level) / 100 or nil)
  return "shown"
end)
morf.ipc.notify = here(function(summary, body)
  return notify.local_notice("ChillPill", summary or "", body or "", "notifications")
end)

-- The bandwidth alert: once, when this session has pulled more than the
-- config's megabytes.
if config.bandwidthAlertMB > 0 then
  local start
  morf.time.timer(10000, function()
    local primary = sysinfo.network().primary
    if not primary or start == false then return end
    start = start or primary.rx_bytes
    if (primary.rx_bytes - start) / 1048576 >= config.bandwidthAlertMB then
      start = false
      notify.local_notice("Bandwidth", "Bandwidth Alert",
        ("Download usage exceeded %d MB"):format(config.bandwidthAlertMB), "network_check")
    end
  end, true)
end
