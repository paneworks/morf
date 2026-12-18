-- The skin's `feedback` verb over what a control makes and presses on
-- its own -- a sidebar's row, a list's row, a toggle in a group --, as halo
-- lays one overlay over every control. The entry's MouseArea is followed
-- for where the pointer is and where a press went down, and the verb is
-- asked for its layer the first time the pointer reaches the entry.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

--- Wraps `props`, an entry MouseArea's before it is made, to follow the
--- pointer; returns the state it keeps.
function M.track(props)
  local motion = require("lib.kit.motion")
  if not motion.has_feedback() then return nil end
  local need_ptr = motion.needs_pointer()
  local p = need_ptr
    and morf.state { pointer_x = -1, pointer_y = -1, press_x = -1, press_y = -1 }
    or morf.state { press_x = -1, press_y = -1 }
  local pressed = props.on_pressed
  props.on_pressed = function(sx, sy, x, y, ...)
    p.press_x, p.press_y = x or -1, y or -1
    if pressed then return pressed(sx, sy, x, y, ...) end
  end
  if need_ptr then
    local moved, exited = props.on_position_changed, props.on_exited
    props.on_position_changed = function(sx, sy, dx, dy, x, y, ...)
      p.pointer_x, p.pointer_y = x or -1, y or -1
      if moved then return moved(sx, sy, dx, dy, x, y, ...) end
    end
    props.on_exited = function(...)
      p.pointer_x, p.pointer_y = -1, -1
      if exited then return exited(...) end
    end
  end
  return p
end

--- Lays the current skin's feedback over `area` (made from `M.track`'s
--- props, `p` what it keeps) once the pointer first reaches it; `o` goes
--- to the verb.
function M.attach(area, p, o)
  if not p or not require("lib.kit.motion").has_feedback() then return end
  local view = setmetatable({}, { __index = function(_, key)
    if key == "hovered" then return area.hovered end
    if key == "down" then return area.pressed end
    if key == "enabled" then return area.enabled ~= false end
    if key == "visual_focus" then return false end
    if key == "width" then return area.layout_width or 0 end
    if key == "height" then return area.layout_height or 0 end
    return p[key]
  end })
  local made = false
  morf.effect("kit.feedback." .. tostring(area), function()
    if made or not (area.hovered or area.pressed) then return end
    made = true
    local node = require("lib.kit.motion").current().feedback(view, o)
    if node then ui.reparent(node, area) end
  end, { owner = area })
end

--- A press control's `slots` with the feedback `motion` gives for `t` laid
--- over its badge, built when first reached.
function M.badge(t, slots, motion)
  if type(slots) ~= "table" then return slots end
  local own = slots.badge
  if own == nil then
    slots.badge = function() return motion.feedback(t) end
  elseif type(own) == "function" then
    slots.badge = function()
      local parts = { anchors = { fill = true } }
      for _, node in ipairs { own() or false, motion.feedback(t) or false } do
        if node then parts[#parts + 1] = node end
      end
      return ui.Item(parts)
    end
  end
  return slots
end

return M
