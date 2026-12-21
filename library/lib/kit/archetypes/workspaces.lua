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
-- (`on_activated`); `current` is what the compositor answers, and a press
-- on it says `on_reactivated`. The skin draws `background`, `item(i, s)`
-- for each (`s.current()`, `s.occupied()`, `s.urgent()`, `s.target()`)
-- and `indicator`, which the `workspace` verb takes to the current one's
-- box (`t.current_x`, `_y`, `_width`, `_height`). An item is `item_width`
-- by `item_height` (24, values or bindings), `spacing` (4) apart,
-- `padding` (4) inside; `place(i)` instead gives workspace `i`'s box
-- (`x, y, width, height`, numbers or bindings), and `item_content(i, s)`
-- a node of the configuration's over the skin's item. `names` (a list or
-- `names(i)`) name them. Given their handlers, a secondary press says
-- `on_secondary_pressed(i, x, y)`, a double press `on_rename_requested(i)`
-- and a drag from one onto another `on_reorder_requested(from, to)`;
-- `target` marks the one something else dragged is over, as a drag of
-- its own marks the one under it (`s.target()`).
local control = require("lib.kit.control")
local desktop = require("lib.kit.archetypes.desktop")
local gesture = require("lib.kit.gesture")
local motion = require("lib.kit.motion")

local M = {}
local value = desktop.value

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
  -- Item `i`'s box in the strip, and the item under a point of item `from`.
  local function box(i)
    if spec.place then
      local x, y, w, h = spec.place(i)
      return value(x) or 0, value(y) or 0, value(w) or iw(), value(h) or ih()
    end
    local x = vertical() and 0 or (i - 1) * (iw() + gap)
    local y = vertical() and (i - 1) * (ih() + gap) or 0
    return x, y, iw(), ih()
  end
  local function under(from, x, y)
    local fx, fy = box(from)
    x, y = fx + (x or 0), fy + (y or 0)
    for i = 1, t.count do
      local bx, by, bw, bh = box(i)
      if x >= bx and x < bx + bw and y >= by and y < by + bh then return i end
    end
    return 0
  end
  local function length(n, each) return n * each + math.max(0, n - 1) * gap + 2 * pad end
  -- Placed, it reaches the far edge of the farthest box.
  local function extent(across)
    local far = 0
    for i = 1, t.count do
      local x, y, w, h = box(i)
      far = math.max(far, across and x + w or y + h)
    end
    return far
  end
  if spec.width == nil then
    root.width = function()
      if spec.place then return extent(true) end
      return vertical() and iw() + 2 * pad or length(t.count, iw())
    end
  end
  if spec.height == nil then
    root.height = function()
      if spec.place then return extent(false) end
      return vertical() and length(t.count, ih()) or ih() + 2 * pad
    end
  end
  local was = t.current
  morf.effect("kit.workspaces.current." .. ctl.id, function()
    local now, w, h = t.current, iw(), ih()
    local before = math.max(0, now - 1)
    if spec.place then
      local x, y, pw, ph = spec.place(before + 1)
      t.current_x, t.current_y = value(x) or 0, value(y) or 0
      t.current_width, t.current_height = value(pw) or w, value(ph) or h
    else
      t.current_x = pad + (vertical() and 0 or before * (w + gap))
      t.current_y = pad + (vertical() and before * (h + gap) or 0)
      t.current_width, t.current_height = w, h
    end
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
  local function more(i)
    local extra = {}
    if spec.on_rename_requested then extra.on_double_clicked = function() ctl.send("rename", i) end end
    if spec.on_reorder_requested then
      local function over(_, _, _, _, x, y) ctl.send("drag", i, under(i, x, y)) end
      extra.drag_axis, extra.on_drag_started, extra.on_dragged = "both", over, over
      extra.on_released = function() if t.dragged > 0 then ctl.send("drop") end end
    end
    return extra
  end
  local item_role = select(2, control.roles("Workspaces", widget))
  desktop.strip { parent = holder, count = function() return t.count end, vertical = vertical, gap = gap,
    place = spec.place and { anchors = { fill = true } } or { x = pad, y = pad }, role = item_role,
    again = function() again:get() end,
    at = spec.place and function(i) local x, y = spec.place(i) return x, y end or nil,
    size = function(i)
      if not spec.place then return iw, ih end
      local _, _, w, h = spec.place(i)
      return w, h
    end,
    name = function(i)
      local names = spec.names
      if type(names) == "function" then return function() return tostring(names(i) or i) end end
      return tostring(names and names[i] or i)
    end,
    id = spec.id and function(i) return spec.id .. "-" .. i end or nil,
    state = { current = function(i) return t.current == i end,
      occupied = function(i) return control.has(t.occupied, i) end,
      urgent = function(i) return control.has(t.urgent, i) end,
      target = function(i) return t.target == i or (t.dragged > 0 and t.over == i) end },
    build = function(i, s) return builders_now.item and builders_now.item(i, s) end,
    fill = spec.item_content,
    props = more,
    buttons = spec.on_secondary_pressed and { "left", "right" } or nil,
    on_press = function(i, button, x, y) if button == "right" then ctl.send("secondary", i, x, y) end end,
    on_hover = function(i) ctl.send("hover", i) end,
    on_activate = function(i, button) if button ~= "right" then ctl.send("activate", i) end end }
  return root, t, ctl
end

return M
