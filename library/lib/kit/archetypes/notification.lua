-- Notification cards (the Notification archetype): one desktop
-- notification -- its app, summary, body and actions, its urgency, and a
-- timeout held while the pointer or the focus is on it.
--
--     widgets.notification_card {
--       app = "Mail", icon = "mail", summary = "New mail", body = "Three new messages",
--       urgency = "normal", timeout = 6000,
--       actions = { { key = "open", label = "Open" } },
--       on_action_invoked = function(key) end,
--       on_dismissed = function(reason) end,
--     }
--
-- A press activates it (`on_activated`), its close button dismisses it
-- (reason `"closed"`), an action's button invokes its key (and dismisses
-- it, `"action"`, unless `resident`); Delete, BackSpace and Escape dismiss
-- it, space and its chevron expand its whole body. `width` (360),
-- `padding` (12), `icon_size` (32), `close_size` (24), `app` and `time`
-- over the summary. The skin draws `background`, `urgency` (its mark),
-- `icon`, `close` (top right; `t.close_hovered`), `progress` (its
-- timeout running out: `t.remaining` ms from when `t.serial` last moved)
-- and `content`, where its text and buttons go. `ctl.dismiss(reason)`,
-- `ctl.expand(on)` and `ctl.show()` (replaced: its timeout starts again)
-- drive it. The body shows `lines` (2) lines until it is expanded. Ids:
-- `<id>-app`, `<id>-summary`, `<id>-body`, `<id>-close`, `<id>-expand`,
-- `<id>-action-<n>`; `names(part)`, given, names each part instead.
-- `content` (a node), given, stands in the card in place of its text,
-- buttons, close and chevron, the card as tall as it is; a long press is
-- `on_long_pressed`, and `accepted_buttons` the buttons it hears.
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")

local M = {}
local value = desktop.value

--- The keys and labels of a note's actions: `{ key, label }` records or
--- labels alone.
function M.actions(list)
  local keys, labels = {}, {}
  for i, a in ipairs(list or {}) do
    if type(a) == "table" then
      keys[i] = tostring(a.key or a.id or a.label or i)
      labels[i] = tostring(a.label or keys[i])
    else
      keys[i], labels[i] = tostring(a), tostring(a)
    end
  end
  return keys, labels
end

function M.make(widget, spec)
  spec = spec or {}
  local widgets = require("lib.kit.widgets")
  local W, pad = spec.width or 360, spec.padding or 12
  local icon_size, close_size = spec.icon_size or 32, spec.close_size or 24
  local full = desktop.full(widget, spec)
  full.padding, full.icon_size, full.close_size = pad, icon_size, close_size
  local keys, labels = M.actions(value(spec.actions))
  full.actions = keys
  if value(spec.urgency) == "critical" and spec.accessible_role == nil then full.accessible_role = "alert" end
  if full.accessible_name == nil then full.accessible_name = function() return tostring(value(spec.summary) or "") end end
  local id = spec.id
  local function named(part)
    if spec.names then return spec.names(part) end
    return id and (id .. "-" .. part) or nil
  end
  local root, t, ctl
  local column, body, expand

  -- The card's own parts: its text and buttons, the close and the chevron.
  local function parts()
    local left = pad + icon_size + 12
    local width = W - left - pad
    local caption = widgets.label { id = named("app"), width = width - 2 * close_size, elide = "right",
      variant = "caption dim", text = function()
        local bits = {}
        for _, v in ipairs { value(spec.app), value(spec.time) } do
          if v ~= nil and v ~= "" then bits[#bits + 1] = tostring(v) end
        end
        return table.concat(bits, " · ")
      end }
    local summary = widgets.label { id = named("summary"), width = width, elide = "right", variant = "heading",
      text = function() return tostring(value(spec.summary) or "") end }
    body = widgets.label { id = named("body"), width = width, wrap = true, max_lines = 2, variant = "dim",
      text = function() return tostring(value(spec.body) or "") end }
    column = ui.Column { x = left, y = pad, gap = 2, caption, summary, body }
    if #labels > 0 then
      local buttons = ui.Row { gap = 6 }
      for n, label in ipairs(labels) do
        ui.reparent(widgets.button { id = named("action-" .. n), label = label, height = 32,
          on_clicked = function() ctl.send("action", keys[n]) end }, buttons)
      end
      ui.reparent(ui.Item { width = 1, height = 6 }, column)
      ui.reparent(buttons, column)
    end
    local close = ui.MouseArea { id = named("close"), width = close_size, height = close_size, cursor = "pointer",
      anchors = { top = true, right = true, top_margin = pad - 4, right_margin = pad - 4 }, z = 2,
      accessible_role = "button", accessible_name = "Close",
      on_entered = function() t.close_hovered = true end,
      on_exited = function() t.close_hovered = false end,
      on_clicked = function() ctl.send("dismiss", "closed") end }
    local chevron = widgets.button { id = named("expand"), icon = "expand_more", variant = "flat circular",
      width = close_size, height = close_size, accessible_name = "Expand",
      on_clicked = function() ctl.send("expand") end }
    expand = ui.Item { width = close_size, height = close_size, z = 2,
      anchors = { top = true, right = true, top_margin = pad - 4, right_margin = pad - 4 + close_size + 2 }, chevron }
    return { column, expand, close }
  end

  local content = spec.content
  root, t, ctl = desktop.make("Notification", widget, full, { clock = "remaining",
    state = { close_hovered = false }, children = content and { content } or parts(),
    props = { width = W, cursor = "pointer", accepted_buttons = spec.accepted_buttons } })
  if not content then
    body.max_lines = function() return t.expanded and 64 or (spec.lines or 2) end
    expand.visible = function() return tostring(value(spec.body) or "") ~= "" end
    expand.rotation = function() return t.expanded and 180 or 0 end
  end
  if spec.height == nil then
    root.height = content and function() return content.layout_height or 0 end
      or function() return math.max(icon_size, column.layout_height or 0) + 2 * pad end
  end
  ctl.dismiss = function(reason) ctl.send("dismiss", reason) end
  ctl.expand = function(on) ctl.send("expand", on) end
  ctl.show = function() ctl.send("show") end
  return root, t, ctl
end

return M
