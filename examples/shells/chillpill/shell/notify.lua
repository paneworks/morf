-- Notifications: the server (lib.services.notifications), the cards that
-- come in under the pill (the notification composite) and the history the
-- control center lists (a notification center). Both are kept here, so a
-- skin switch builds their views again with what they held.

local morf = require("morf")
local composites = require("lib.kit.composites")
local widgets = require("lib.kit.widgets")
local config = require("config")
local notifications = require("lib.services.notifications")

local notify = {}

notify.count = morf.signal("chillpill.notify.count", 0)
notify.silent = morf.signal("chillpill.notify.silent", false)

local history = {}
local floating = {}
local stack, center
local center_ids, center_notes = {}, {}
local seen, serial = {}, 0

local ICONS = {
  { "git", "commit" }, { "spotify", "music_note" }, { "music", "music_note" }, { "firefox", "public" },
  { "zen", "public" }, { "brave", "public" }, { "chrom", "public" }, { "discord", "forum" }, { "telegram", "forum" },
  { "signal", "forum" }, { "slack", "forum" }, { "mail", "mail" }, { "thunderbird", "mail" },
  { "bandwidth", "network_check" }, { "network", "network_check" }, { "wallpaper", "wallpaper" },
  { "screenshot", "screenshot_monitor" }, { "grim", "screenshot_monitor" }, { "battery", "battery_alert" },
  { "power", "power" }, { "timer", "timer" }, { "volume", "volume_up" },
}

--- A symbol for an application's notes.
function notify.icon_for(app)
  app = tostring(app or ""):lower()
  for _, pair in ipairs(ICONS) do
    if app:find(pair[1], 1, true) then return pair[2] end
  end
  return "notifications"
end

local function find(list, id)
  for index, row in ipairs(list) do
    if row.id == id then return index end
  end
end

local server

local function card_of(row)
  local actions = {}
  for _, action in ipairs(row.actions or {}) do
    actions[#actions + 1] = { label = action.label, on_clicked = function() notify.invoke(row.id, action.key) end }
  end
  return { key = row.id, title = row.summary, body = row.body, icon = row.icon, app = row.app, time = row.time,
    urgency = row.urgency >= 2 and "critical" or "normal", actions = actions }
end

local function add_to_center(row)
  if not center then return end
  local n = center.add { app = row.app, summary = row.summary, body = row.body, icon = row.icon,
    urgency = row.urgency >= 2 and "critical" or "normal" }
  center_ids[n], center_notes[row.id] = row.id, n
end

local function float(row)
  floating[#floating + 1] = row.id
  if stack then stack.notify(card_of(row)) end
end

local function unlist(id)
  local n = center_notes[id]
  center_notes[id] = nil
  if n then center_ids[n] = nil end
  return n
end

local function receive(row)
  table.insert(history, 1, row)
  while #history > config.maxNotificationsInStack do
    local n = unlist(table.remove(history).id)
    if n and center then center.remove(n) end
  end
  notify.count:set(#history)
  add_to_center(row)
  if not notify.silent:get() or row.urgency >= 2 then float(row) end
end

server, notify.error = notifications.serve {
  replace = true,
  default_timeout_ms = config.notificationDisplayTime,
  on_change = function(list)
    for _, entry in ipairs(list) do
      if not seen[entry.id] and not entry.closed_reason then
        seen[entry.id] = true
        receive { id = entry.id, app = entry.app, icon = notify.icon_for(entry.app), summary = entry.summary,
          body = entry.body, urgency = entry.urgency or 1, time = morf.time.format("%H:%M"), actions = entry.actions }
      end
    end
  end,
}

--- Forgets one everywhere, and tells its sender.
function notify.dismiss(id)
  local listed, shown = find(history, id), find(floating, id)
  if not listed and not shown then return end
  if listed then table.remove(history, listed) end
  if shown then table.remove(floating, shown) end
  notify.count:set(#history)
  if stack and shown then stack.dismiss(tostring(id)) end
  local n = unlist(id)
  if n and center then center.dismiss(n) end
  if server and type(id) == "number" then server.dismiss(id) end
end

function notify.clear()
  local ids = {}
  for _, row in ipairs(history) do ids[#ids + 1] = row.id end
  for _, id in ipairs(ids) do notify.dismiss(id) end
end

function notify.invoke(id, key)
  if server and type(id) == "number" then server.invoke(id, key) end
  notify.dismiss(id)
end

--- One from the shell itself, not over the bus.
function notify.local_notice(app, summary, body, icon)
  serial = serial + 1
  local row = { id = "local-" .. serial, app = app, icon = icon or notify.icon_for(app), summary = summary,
    body = body or "", urgency = 1, time = morf.time.format("%H:%M"), actions = {} }
  receive(row)
  return row.id
end

--- What is listed, newest first.
function notify.history() return history end

--- The cards under the pill, for the main surface.
function notify.build_popups()
  local node
  node, stack = composites.notification { id = "chillpill-notes", inline = true, width = 380,
    timeout = config.notificationDisplayTime, max_visible = 4,
    anchors = { top = true, horizontal_center = true },
    on_dismissed = function(note, reason)
      local key = note and note.key
      local index = find(floating, key)
      if index then table.remove(floating, index) end
      if reason ~= "timeout" and reason ~= "overflow" and reason ~= "replaced" and key then notify.dismiss(key) end
    end }
  local alive = floating
  floating = {}
  for i = #alive, 1, -1 do
    local index = find(history, alive[i])
    if index then float(history[index]) end
  end
  return node
end

--- The history, for the control center.
function notify.build_center(width)
  local node
  center_ids, center_notes = {}, {}
  node, center = widgets.notification_center { id = "chillpill-history", width = width, title = "Notifications",
    on_dismissed = function(n)
      local id = center_ids[n]
      if id then notify.dismiss(id) end
    end }
  for i = #history, 1, -1 do add_to_center(history[i]) end
  return node
end

return notify
