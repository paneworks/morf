-- Workspace indicators (the Workspaces archetype): a mark per workspace,
-- the current one picked out, those with windows and those asking for
-- attention marked.
--
--     widgets.workspace_indicator {
--       count = 5, current = 2, occupied = { 1, 3 }, urgent = { 4 },
--       on_activated = function(i) go_to(i) end,
--     }
--
-- A press, the wheel and the arrow keys ask for a workspace
-- (`on_activated`); `current` is what the compositor answers. The skin
-- draws `background`, `item(i, s)` each (`s.current()`, `s.occupied()`,
-- `s.urgent()`) and `indicator`, which the `workspace` verb takes to the
-- current one's box (`t.current_x`, `_y`, `_width`, `_height`). Items are
-- `item_width` by `item_height` (24, values or bindings), `spacing` (4)
-- apart, `padding` (4) in; `names` (a list or `names(i)`) name them.
local control = require("lib.kit.control")
local desktop = require("lib.kit.archetypes.desktop")
local gesture = require("lib.kit.gesture")
local motion = require("lib.kit.motion")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local function iw() return desktop.value(spec.item_width) or 24 end
  local function ih() return desktop.value(spec.item_height) or 24 end
  local gap, pad = spec.spacing or 4, spec.padding or 4
  local full = desktop.full(widget, spec)
  full.item_width, full.item_height, full.spacing, full.padding = spec.item_width or 24, spec.item_height or 24,
    gap, pad
  local builders_now, again = {}, morf.signal("kit.workspaces.again." .. tostring(full), 0)
  local mark
  local root, t, ctl, holder = desktop.make("Workspaces", widget, full, {
    state = { current_x = pad, current_y = pad, current_width = iw(), current_height = ih() },
    builders = { item = true },
    on_rebuild = function(builders, _, _, slots)
      builders_now, mark = builders, slots and slots.indicator
      again:set(again:get() + 1)
    end })
  local function vertical() return t.orientation == "vertical" end
  local function length(n, each) return n * each + math.max(0, n - 1) * gap + 2 * pad end
  if spec.width == nil then root.width = function() return vertical() and iw() + 2 * pad or length(t.count, iw()) end end
  if spec.height == nil then root.height = function() return vertical() and length(t.count, ih()) or ih() + 2 * pad end end
  local was = t.current
  morf.effect("kit.workspaces.current." .. ctl.id, function()
    local now, w, h = t.current, iw(), ih()
    local before = math.max(0, now - 1)
    t.current_x = pad + (vertical() and 0 or before * (w + gap))
    t.current_y = pad + (vertical() and before * (h + gap) or 0)
    t.current_width, t.current_height = w, h
    if now == was then return end
    local from = was
    was = now
    if not mark then return end
    require("lib.kit.props").untracked(function()
      local verbs, direction = motion.current(), now > from and 1 or -1
      verbs.workspace(mark, { from = from, to = now, direction = direction, progress = 0 })
      verbs.workspace(mark, { from = from, to = now, direction = direction, progress = 1,
        release = gesture.release(0, 1, 0) })
    end)
  end, { owner = holder })
  local item_role = select(2, control.roles("Workspaces", widget))
  desktop.strip { parent = holder, count = function() return t.count end, vertical = vertical, gap = gap,
    place = { x = pad, y = pad }, role = item_role,
    again = function() again:get() end,
    size = function() return iw, ih end,
    name = function(i)
      local names = spec.names
      if type(names) == "function" then return function() return tostring(names(i) or i) end end
      return tostring(names and names[i] or i)
    end,
    id = spec.id and function(i) return spec.id .. "-" .. i end or nil,
    state = { current = function(i) return t.current == i end,
      occupied = function(i) return control.has(t.occupied, i) end,
      urgent = function(i) return control.has(t.urgent, i) end },
    build = function(i, s) return builders_now.item and builders_now.item(i, s) end,
    on_hover = function(i) ctl.send("hover", i) end,
    on_activate = function(i) ctl.send("activate", i) end }
  return root, t, ctl
end

return M
