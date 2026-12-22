-- Docks of applications (the AppDock archetype): launchers and running
-- apps along an edge, the ones near the pointer magnified; a taskbar is the
-- same drawn as a bar.
--
--     widgets.app_dock {
--       items = { { name = "Files", icon = "folder", running = true } },
--       focused = 1, edge = "bottom", magnify = 1.5,
--       on_activated = function(i) end, on_launched = function(i) end,
--       on_context = function(i) end,
--     }
--
-- `items` (a list, or a binding of one) are the apps: `name`, `icon`
-- (symbolic) or `picture` (a file, or an icon theme's name), `running`,
-- `attention`. The skin draws `background`, `item(i, entry,
-- s)` for an app and `indicator(i, entry, s)` for its running mark, with
-- `s.focused()`, `s.running()`, `s.attention()`, `s.cursor()` (the keys
-- are on it) and `s.scale()` (its magnification, 1 at rest). Each app is
-- `item_size` (48) square at rest -- `item_width` wide when given (a value
-- or a binding: a taskbar's button with its title) -- `spacing` (6) apart,
-- `padding` (8) inside the ground; `item_id(i, entry)` names each (else
-- `<id>-item-<i>`), and `item_tooltip(i, entry)` gives each its tooltip
-- (a text, a binding or a spec as `popup.tooltip` takes; nil for none),
-- opening away from the edge after `tooltip_delay` ms (600). A primary
-- press activates an app, a middle one opens another window
-- (`on_launched`), a secondary one or a long press asks for its menu
-- (`on_context`); `ctl.hold(on)` keeps a hiding dock shown meanwhile.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local desktop = require("lib.kit.archetypes.desktop")

local M = {}
local value = desktop.value
-- The side a tooltip opens on, away from the dock's edge.
local AWAY = { top = "bottom", bottom = "top", left = "right", right = "left" }

function M.make(widget, spec)
  spec = spec or {}
  local size, gap, pad = spec.item_size or 48, spec.spacing or 6, spec.padding or 8
  local function wide() return value(spec.item_width) or size end
  local full = desktop.full(widget, spec)
  full.item_size, full.spacing, full.padding = size, gap, pad
  local function list() return value(spec.items) or {} end
  full.items = function()
    local out = {}
    for i, entry in ipairs(list()) do
      out[i] = { running = value(entry.running) == true, attention = value(entry.attention) == true }
    end
    return out
  end
  local t, ctl
  local function vertical() return t.orientation == "vertical" end
  local function step() return vertical() and size or wide() end
  local function scale(i)
    local at = t.pointer
    if at < 0 or t.magnify <= 1 then return 1 end
    return 1 + (t.magnify - 1) * math.max(0, 1 - math.abs(at - (i - 0.5)) / math.max(0.5, t.reach))
  end
  local builders_now, again = {}, morf.signal("kit.app_dock.again." .. tostring(full), 0)
  local root, holder
  root, t, ctl, holder = desktop.make("AppDock", widget, full, { clock = "hide_in",
    builders = { item = true, indicator = true },
    props = { on_position_changed = function(_, _, _, _, x, y)
      if ctl then ctl.send("pointer", math.max(0, ((vertical() and y or x) - pad) / (step() + gap))) end
    end },
    on_rebuild = function(builders)
      builders_now = builders
      again:set(again:get() + 1)
    end })
  local function length()
    local total = 0
    for i = 1, t.count do total = total + step() * scale(i) end
    return total + math.max(0, t.count - 1) * gap + 2 * pad
  end
  local function thick() return (vertical() and wide() or size) * math.max(1, t.magnify) + 2 * pad end
  if spec.width == nil then root.width = function() return vertical() and thick() or length() end end
  if spec.height == nil then root.height = function() return vertical() and length() or thick() end end
  local edge = value(spec.edge) or "bottom"
  local place = { [edge == "top" and "top" or edge == "left" and "left" or edge == "right" and "right" or "bottom"] = true }
  place[(edge == "left" or edge == "right") and "vertical_center" or "horizontal_center"] = true
  place[edge .. "_margin"] = pad
  local item_role = select(2, control.roles("AppDock", widget))
  desktop.strip { parent = holder, count = function() return t.count end, vertical = vertical, gap = gap,
    place = { anchors = place }, role = item_role,
    again = function() again:get() list() end,
    size = function(i) return function() return wide() * scale(i) end, function() return size * scale(i) end end,
    name = function(i) local e = list()[i] or {} return tostring(e.name or e.title or "") end,
    id = spec.item_id and function(i) return spec.item_id(i, list()[i] or {}) end
      or spec.id and function(i) return spec.id .. "-item-" .. i end or nil,
    state = { focused = function(i) return t.focused == i end,
      running = function(i) return control.has(t.running, i) end,
      attention = function(i) return control.has(t.attention, i) end,
      cursor = function(i) return t.cursor == i and t.visual_focus end, scale = scale },
    build = function(i, s)
      local entry = list()[i] or {}
      local face = ui.Item { anchors = { fill = true } }
      for _, name in ipairs { "item", "indicator" } do
        local node = builders_now[name] and builders_now[name](i, entry, s)
        if node then ui.reparent(node, face) end
      end
      local tip = spec.item_tooltip and spec.item_tooltip(i, entry)
      if tip ~= nil then
        local own = { placement = function() return AWAY[t.edge] or "top" end }
        for k, v in pairs(type(tip) == "table" and tip or { text = tip }) do own[k] = v end
        require("lib.kit.archetypes.popup").tooltip(s.area, own, spec.tooltip_delay)
      end
      return face
    end,
    on_hover = function(i) ctl.send("hover", i) end,
    buttons = { "left", "middle", "right" },
    on_press = function(i, button) if button == "right" then ctl.send("context", i) end end,
    on_long_press = function(i) ctl.send("context", i) end,
    on_activate = function(i, button) if button ~= "right" then ctl.send("activate", i, button) end end }
  ctl.hold = function(on) ctl.send("hold", on ~= false) end
  return root, t, ctl
end

return M
