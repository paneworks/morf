-- AdwSwipeTracker on a node (morf-kit's swipe.rs): a touch pan, a
-- touchpad's scroll or, when allowed, a mouse drag along one axis moves a
-- progress between snap points, and its end picks the snap point to rest on.
--
--     local swipe = require("lib.kit.swipe")
--     local tracker = swipe.track(node, {
--       snap_points = { 0, 1 }, progress = function() return shown end,
--       distance = function() return node.layout_width end,
--       orientation = "horizontal", allow_mouse_drag = false, allow_long_swipes = false,
--       on_prepare = function(direction) end,          -- "back", "forward"
--       on_begin_swipe = function() end,
--       on_update_swipe = function(progress) end,
--       on_end_swipe = function(velocity, to, duration) end,
--     })
--     tracker.t.progress, tracker.t.swiping
--     tracker.scroll(dx, dy) tracker.scroll_end()   -- a touchpad's scroll, fed by the caller
--     tracker.shift_position(delta)                 -- the snap points moved under a swipe
--     tracker.set_enabled(false) tracker.get_reversed() tracker.get_swipeable().get_cancel_progress()
--
-- Also `reversed`, `enabled`, `lower_overshoot`, `upper_overshoot`,
-- `cancel_progress`, `allow_window_handle` and `swipe_area(direction,
-- is_drag)` (AdwSwipeable's: `{ x, y, width, height }`, the node by default).
--
-- The node's `on_panned` is the tracker's; with `allow_mouse_drag` so are
-- its `on_pressed`, `on_dragged` and `on_released`, which call the spec's
-- handlers of the same names after.
local control = require("lib.kit.control")

local M = {}
M.navigation_directions = { "back", "forward" }

function M.track(node, spec)
  spec = spec or {}
  local clock = morf.time.elapsed()
  local function now() return clock:elapsed_ms() end
  local tracker = control.headless("SwipeTracker", setmetatable({ owner = node }, { __index = spec }))
  node.on_panned = function(phase, dx, dy, vx, vy)
    if phase == "begin" then return tracker.send("begin", dx, dy, "touch").handled end
    if phase == "update" then tracker.send("update", dx, dy)
    elseif phase == "end" then tracker.send("end", vx or 0, vy or 0)
    else tracker.send("cancel") end
    return true
  end
  if spec.allow_mouse_drag then
    node.on_pressed = function(sx, sy, ...)
      tracker.send("pressed", sx, sy, now())
      if spec.on_pressed then spec.on_pressed(sx, sy, ...) end
    end
    node.on_dragged = function(sx, sy, ...)
      tracker.send("dragged", sx, sy, now())
      if spec.on_dragged then spec.on_dragged(sx, sy, ...) end
    end
    node.on_released = function(...)
      tracker.send("released", now())
      if spec.on_released then spec.on_released(...) end
    end
  end
  function tracker.scroll(dx, dy) return tracker.send("scroll", dx, dy, now()).handled end
  function tracker.scroll_end() tracker.send("scroll_end", now()) end
  function tracker.shift_position(delta) tracker.send("shift", delta) end
  -- AdwSwipeTracker's properties: read, and set on the running tracker.
  for _, name in ipairs { "enabled", "reversed", "allow_mouse_drag", "allow_long_swipes", "lower_overshoot",
    "upper_overshoot", "orientation", "allow_window_handle" } do
    tracker["get_" .. name] = function()
      if name == "enabled" then return spec.enabled ~= false end
      return spec[name] == true or (name == "orientation" and (spec.orientation or "horizontal")) or false
    end
    tracker["set_" .. name] = function(v)
      spec[name] = v
      if name ~= "allow_window_handle" then pcall(tracker.configure, name, v) end
    end
  end
  --- AdwSwipeable: what is swiped -- its distance, progress, snap points,
  --- where a cancelled swipe goes back to, and the area a swipe starts in.
  local function get(v) if type(v) == "function" then return v() end return v end
  tracker.swipeable = {
    get_distance = function() return get(spec.distance) end,
    get_progress = function() return tracker.t.progress end,
    get_snap_points = function() return get(spec.snap_points) end,
    get_cancel_progress = function()
      if spec.cancel_progress ~= nil then return get(spec.cancel_progress) end
      return (get(spec.snap_points) or { 0 })[1]
    end,
    get_swipe_area = function(direction, is_drag)
      if spec.swipe_area then return spec.swipe_area(direction, is_drag) end
      return { x = 0, y = 0, width = node.layout_width or 0, height = node.layout_height or 0 }
    end,
  }
  function tracker.get_swipeable() return tracker.swipeable end
  return tracker
end

return M
