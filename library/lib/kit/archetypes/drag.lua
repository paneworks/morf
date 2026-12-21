-- Drags (the Drag archetype): GtkPaned, GtkWindowHandle, GtkDragSource,
-- GtkDropTarget, and the swipe a carousel or a toast is let go by.
--
--     drag.make("paned", { start_child = list, end_child = detail, width = 800, height = 500,
--       position = 0.35, minimum = 0.2, maximum = 0.8, on_moved = function(ratio) end })
--     drag.make("window_handle", { width = 400, height = 46, on_dragged = move_by })
--     drag.make("drag_source", { payload = { ["text/plain"] = "hello" }, width = 120, height = 40,
--       on_transferred = function(dropped) end })
--     drag.make("drop_target", { keys = { "text/plain" }, on_dropped = function(drop) end, width = 200, height = 120 })
--     drag.swipe(card, { on_swiped = function(direction) dismiss() end })  -- on a node of the layout's
--
-- The control is the handle; the skin draws `handle`, `ghost` and
-- `drop_indicator`. With `follow = true` a control is carried: it moves
-- with the drag in a holder of its own (see `make`). `drag.swipe` gives a layout's own node the swipe: a
-- headless Drag it feeds the pointer to, which moves the node with the
-- finger, lets it go past its distance or speed, and springs it back
-- otherwise.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local gesture = require("lib.kit.gesture")
local motion = require("lib.kit.motion")
local props = require("lib.kit.props")

local M = {}

local function get(v) if type(v) == "function" then return v() end return v end

-- The control lifted through the kit's `drag` verb while it is held, and
-- set down on its spring once let go.
local function lift(root, t)
  local was = false
  morf.effect("kit.drag.lift." .. tostring(root), function()
    local held = t.active == true
    if held == was then return end
    was = held
    props.untracked(function()
      motion.current().drag(root, { progress = held and 1 or 0, release = gesture.release(0, 1, 0) })
    end)
  end, { owner = root })
end

-- The spring a carried control eases with: stiff and critically damped,
-- so it keeps up with the finger; a layout that moves the holder on the
-- same spring keeps it under the finger as it slots into a new place.
local FOLLOW = { stiffness = 700, damping = 53 }

-- A carried control's holder: it takes the spec's place, `z`, `visible`
-- and `behavior` from the control, which fills it; `armed` has the
-- control there only while it holds.
local function holder_of(spec)
  local holder = { width = spec.width, height = spec.height, visible = spec.visible }
  for _, k in ipairs { "x", "y", "anchors" } do holder[k] = spec[k] spec[k] = nil end
  spec.z, spec.behavior, spec.follow = nil, nil, nil
  spec.anchors = { fill = true }
  if spec.armed ~= nil then spec.visible, spec.armed = spec.armed, nil end
  return holder
end

-- The holder moved with the drag, less how far the layout has moved it
-- since the press (`home`), and set back on its spring once let go.
local function carry(holder, given, t, home)
  local function offset(axis)
    if not t.active then return 0 end
    return t["delta_" .. axis] - ((tonumber(get(given[axis])) or 0) - home[axis])
  end
  holder.translate_x = function() return offset("x") end
  holder.translate_y = function() return offset("y") end
  holder.z = function() return t.active and 10 or (tonumber(get(given.z)) or 0) end
  local behavior = {}
  for k, v in pairs(given.behavior or {}) do behavior[k] = v end
  local spring = (given.behavior or {}).y or (given.behavior or {}).x or ui.spring(FOLLOW)
  behavior.translate_x, behavior.translate_y = spring, spring
  holder.behavior = behavior
  return ui.Item(holder)
end

-- What each widget is unless its spec says otherwise.
local DEFAULTS = {
  window_handle = { mode = "move", axis = "both", cursor = "move" },
  drag_source = { mode = "transfer", axis = "both", cursor = "grab" },
}

--- GtkPaned: two children and the divider between them, which drags the
--- ratio. `start_child`, `end_child` (nodes), `width`, `height`,
--- `orientation` ("horizontal": side by side), `position` (0.5, a ratio),
--- `minimum`, `maximum`, `wide` (a variant: a 6 px divider, 1 px
--- otherwise; it is grabbed 6 px wide either way), `on_moved(ratio)`.
local function paned(spec)
  local horizontal = (spec.orientation or "horizontal") == "horizontal"
  local W, H = spec.width, spec.height
  local D = require("lib.kit.archetypes.press").has(spec, "wide") and 6 or 1
  local grab = math.max(D, 6)
  local length = horizontal and W or H
  local ratio = morf.signal("kit.paned." .. tostring(spec.start_child), spec.position or 0.5)
  local function first_size() return math.floor((length - D) * ratio:get()) end
  local first = ui.Item { width = horizontal and first_size or W, height = horizontal and H or first_size, clip = true,
    spec.start_child }
  local second = ui.Item { clip = true,
    x = horizontal and function() return first_size() + D end or 0,
    y = horizontal and 0 or function() return first_size() + D end,
    width = horizontal and function() return W - first_size() - D end or W,
    height = horizontal and H or function() return H - first_size() - D end,
    spec.end_child }
  local divider, t, ctl = control.make("Drag", "paned", {
    widget = "paned", variant = spec.variant, mode = "split", axis = horizontal and "x" or "y", extent = length - D,
    minimum = spec.minimum or 0.1, maximum = spec.maximum or 0.9, value = function() return ratio:get() end,
    on_moved = function(v) ratio:set(v) if spec.on_moved then spec.on_moved(v) end end,
    x = horizontal and function() return first_size() + D / 2 - grab / 2 end or 0,
    y = horizontal and 0 or function() return first_size() + D / 2 - grab / 2 end,
    width = horizontal and grab or W, height = horizontal and H or grab,
    cursor = horizontal and "col_resize" or "row_resize",
  })
  local node = ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = H,
    first, second, divider }
  lift(divider, t)
  return node, t, ctl, ratio
end

--- GtkDropTarget: where a drag from anywhere lands; `keys` (the payload
--- types it takes), `on_entered(info)`, `on_exited()`, `on_dropped(drop)`.
--- `t.accepting` while a drag it takes is over it.
local function drop_target(spec)
  local own = {}
  for k, v in pairs(spec) do own[k] = v end
  own.mode, own.widget = "transfer", "drop_target"
  own.on_dropped = nil
  local t
  local area = ui.DropArea { anchors = { fill = true }, keys = spec.keys or {},
    on_entered = function(info)
      if t then t.accepting = info == nil or info.accepted ~= nil end
      if spec.on_entered then spec.on_entered(info) end
    end,
    on_exited = function() if t then t.accepting = false end if spec.on_exited then spec.on_exited() end end,
    on_dropped = function(drop) if spec.on_dropped then spec.on_dropped(drop) end end }
  local root, ctl
  root, t, ctl = control.make("Drag", "drop_target", own, { state = { accepting = false }, children = { area } })
  return root, t, ctl
end

--- A drag of `widget` (paned, window_handle, drag_source, drop_target).
--- A drag source starts a transfer of `payload` (a binding or a table of
--- type -> data) as the drag begins: `on_transferred(dropped)` hears how
--- it ended. With `follow = true` (a reorderable row, a tile carried
--- round a grid) the control moves with the drag and springs back once let
--- go, riding in a holder returned in its place, which takes the spec's
--- `x`, `y`, `anchors`, `z`, `visible` and `behavior`: `x` and
--- `y` given as bindings are its place, so one the layout moves while it
--- is carried stays under the finger. `armed` (a binding) has the control
--- in it only while it holds, beside what the layout hangs on the holder.
function M.make(widget, spec)
  spec = spec or {}
  if widget == "paned" then return paned(spec) end
  if widget == "drop_target" then return drop_target(spec) end
  local given = spec
  spec = {}
  for k, v in pairs(DEFAULTS[widget] or {}) do spec[k] = v end
  for k, v in pairs(given) do spec[k] = v end
  local children = {}
  for i, child in ipairs(spec) do children[i] = child spec[i] = nil end
  local holder, home
  if get(spec.follow) == true then
    holder, home = holder_of(spec), { x = 0, y = 0 }
    local started = spec.on_drag_started
    spec.on_drag_started = function(...)
      home.x, home.y = tonumber(get(given.x)) or 0, tonumber(get(given.y)) or 0
      if started then started(...) end
    end
  end
  local root, t, ctl = control.make("Drag", widget, spec, { children = children })
  lift(root, t)
  if holder then
    holder[1] = root
    holder = carry(holder, given, t, home)
  end
  if get(spec.mode) == "transfer" then
    root.on_drag_started = function(...)
      local payload = get(spec.payload)
      if payload then
        morf.drag.start(payload, function(dropped)
          if spec.on_transferred then spec.on_transferred(dropped) end
        end)
      end
      if spec.on_drag_started then spec.on_drag_started(...) end
    end
  end
  return holder or root, t, ctl
end

--- The swipe, on a node of the layout's own: `axis` ("x"), `distance`
--- (80), `speed` (600), `on_swiped(direction)`. The node follows the drag
--- through the kit's `drag` verb, lifted while held, and springs back
--- when let go short. Returns the behaviour.
function M.swipe(node, spec)
  spec = spec or {}
  local axis = spec.axis or "x"
  local behaviour = control.headless("Drag", { mode = "swipe", axis = axis, swipe_distance = spec.distance or 80,
    swipe_speed = spec.speed or 600, owner = node, on_swiped = spec.on_swiped })
  local t = behaviour.t
  -- The node's pointer goes to the behaviour, after whatever the node
  -- already does with it (handlers set on it now chain the ones it had
  -- only through the spec: give `on_pressed` there to keep one).
  node.on_pressed = function(sx, sy, ...) behaviour.send("pressed", sx, sy) if spec.on_pressed then spec.on_pressed(sx, sy, ...) end end
  node.on_dragged = function(sx, sy) behaviour.send("dragged", sx, sy) end
  node.drag_axis = axis
  node.on_released = function(...) behaviour.send("released", 0, 0) if spec.on_released then spec.on_released(...) end end
  node.on_swiped = function(_, vx, vy) behaviour.send("fling", vx, vy) end
  morf.effect("kit.drag.swipe." .. tostring(node), function()
    local x, y, held = t.delta_x or 0, t.delta_y or 0, t.active == true
    props.untracked(function()
      motion.current().drag(node, { progress = held and 1 or 0, x = axis == "x" and x or nil, y = axis == "y" and y or nil })
    end)
  end, { owner = node })
  return behaviour
end

return M
