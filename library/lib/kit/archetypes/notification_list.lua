-- Notification centres (the NotificationList archetype): notifications
-- grouped by their app, the newest group first; a group of several shows
-- its newest under a header until expanded; each goes alone, a group at
-- once, or all together.
--
--     local node, center = widgets.notification_center {
--       width = 380, title = "Notifications",
--       on_dismissed = function(id, reason) end, on_activated = function(id) end,
--     }
--     local note = center.add { app = "Mail", summary = "New mail", body = "...", icon = "mail" }
--     center.dismiss(note) center.clear() center.count()
--
-- A note is a notification card's spec (lib.kit.archetypes.notification),
-- its `app` the group it joins; in a centre it stays until dismissed. The
-- keys walk the rows: Delete dismisses one (or a header's group), Return
-- activates one or expands a group, Left collapses it. `width` (380),
-- `padding` (12), `header_height` (40), `spacing` (8). The skin draws
-- `background`, `header` (`spec.title` across the top, where a Clear
-- button sits), `empty` (while there are none) and `content`, where the
-- cards and each group's header row go. Ids: `<id>-clear`,
-- `<id>-note-<n>`, `<id>-group-<n>`, `<id>-group-<n>-expand`,
-- `<id>-group-<n>-dismiss`. A card added comes in through the kit's
-- `notify` verb.
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")
local notification = require("lib.kit.archetypes.notification")
local gesture = require("lib.kit.gesture")
local motion = require("lib.kit.motion")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local widgets = require("lib.kit.widgets")
  local W, pad = spec.width or 380, spec.padding or 12
  local header_h, gap = spec.header_height or 40, spec.spacing or 8
  local full = desktop.full(widget, spec)
  full.padding, full.header_height, full.spacing = pad, header_h, gap
  local id = spec.id
  local function named(part) return id and (id .. "-" .. part) or nil end
  local notes, cards, heads, group_of, groups, apps, arriving = {}, {}, {}, {}, {}, {}, {}
  local last_note = 0
  local root, t, ctl, holder
  local clear = widgets.button { id = named("clear"), label = "Clear", variant = "flat", height = 28,
    on_clicked = function() ctl.send("clear") end }
  local clear_box = ui.Item { anchors = { top = true, right = true, top_margin = (header_h - 28) / 2 + pad / 2,
    right_margin = pad }, width = 72, height = 28, clear }
  local column
  local function card(n)
    if cards[n] then return cards[n] end
    local note = {}
    for k, v in pairs(notes[n]) do note[k] = v end
    note.id, note.width, note.timeout = named("note-" .. n), W - 2 * pad, 0
    note.on_dismissed = function() ctl.send("dismiss", n) end
    note.on_activated = function() ctl.send("activate", n) end
    cards[n] = notification.make("notification_card", note)
    if arriving[n] then
      arriving[n] = nil
      local verbs = motion.current()
      verbs.notify(cards[n], { progress = 0 })
      verbs.notify(cards[n], { progress = 1, release = gesture.release(0, 1, 0) })
    end
    return cards[n]
  end
  local function head(g)
    if heads[g] then return heads[g] end
    local base = named("group-" .. g)
    heads[g] = ui.Item { id = base, width = W - 2 * pad, height = 32, accessible_role = "heading",
      accessible_name = apps[g],
      widgets.label { anchors = { left = true, vertical_center = true }, text = apps[g], variant = "heading" },
      ui.Row { anchors = { right = true, vertical_center = true }, gap = 4,
        widgets.button { id = base and (base .. "-expand"), icon = "expand_more", variant = "flat circular",
          width = 28, height = 28, accessible_name = "Expand", on_clicked = function() ctl.send("expand", g) end },
        widgets.button { id = base and (base .. "-dismiss"), icon = "close", variant = "flat circular",
          width = 28, height = 28, accessible_name = "Dismiss", on_clicked = function() ctl.send("dismiss_group", g) end } } }
    return heads[g]
  end
  local function lay_out()
    local keep, rows = {}, desktop.numbers(t.rows)
    local next_column = ui.Column { x = pad, y = header_h + pad, gap = gap }
    for _, row in ipairs(rows) do
      local node = row < 0 and head(-row) or card(row)
      keep[node] = true
      ui.reparent(node, next_column)
    end
    for _, kept in ipairs { cards, heads } do
      for k, node in pairs(kept) do
        if not keep[node] then ui.destroy(node, true) kept[k] = nil end
      end
    end
    if column then ui.destroy(column, true) end
    column = next_column
    ui.reparent(column, holder)
  end
  full.on_dismissed = function(n, reason)
    local note = notes[n]
    notes[n] = nil
    if note and note.on_dismissed then note.on_dismissed(reason) end
    if spec.on_dismissed then spec.on_dismissed(n, reason) end
  end
  root, t, ctl, holder = desktop.make("NotificationList", widget, full, { children = { clear_box },
    props = { width = W } })
  clear_box.visible = function() return t.count > 0 end
  morf.effect("kit.notification_list.rows." .. ctl.id, function()
    local _ = t.serial
    require("lib.kit.props").untracked(lay_out)
  end, { owner = holder })
  if spec.height == nil then
    root.height = function()
      local _ = t.serial
      return header_h + 2 * pad + (t.count > 0 and (column and column.layout_height or 0) or 64)
    end
  end
  local center = { node = root, t = t, ctl = ctl }
  --- Adds a note; its number.
  function center.add(note)
    last_note = last_note + 1
    local app = tostring(note.app or "")
    if not groups[app] then
      groups[app] = #apps + 1
      apps[#apps + 1] = app ~= "" and app or "Other"
    end
    notes[last_note], group_of[last_note], arriving[last_note] = note, groups[app], true
    ctl.send("add", last_note, groups[app])
    return last_note
  end
  function center.remove(n) notes[n] = nil ctl.send("remove", n) end
  function center.dismiss(n) ctl.send("dismiss", n) end
  function center.clear() ctl.send("clear") end
  function center.count() return t.count end
  function center.expand(group, on) ctl.send("expand", group, on) end
  function center.group(n) return group_of[n] end
  return root, center
end

return M
