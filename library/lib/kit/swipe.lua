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
  return tracker
end

return M
