-- Gestures that hold what they move and hand its release to a motion verb
-- (lib.kit.motion; docs/UI.md, "Gesture motion"): elastic resistance, a
-- surface swiped away, a view pulled past its end and a drawer's travel,
-- let go on the engine's spring at the finger's speed.
local morf = require("morf")
local ui = require("morf.ui")
local motion = require("lib.kit.motion")

local M = { REACH = 90, FLING = 450, TRAVEL = 16, DISTANCE = 72, REST = 64 }

-- The fastest release carried (px/s); how far a swipe moves a way it may
-- not leave, flies past its extent, and a pointer moves before it swipes.
local CARRY, STIFF, PAST, SLOP = 2400, 24, 32, 8
-- How long a drawer let go coasts at the finger's speed, in ms.
local COAST = 200

local AXIS = { left = "x", right = "x", up = "y", down = "y" }
local SIGN = { left = -1, right = 1, up = -1, down = 1 }
local WAYS = { x = { "left", "right" }, y = { "up", "down" } }

local function get(value, ...) if type(value) == "function" then return value(...) end return value end

--- What `extra` px past a limit moves: never `reach` (`M.REACH`).
function M.band(extra, reach)
  reach = reach or M.REACH
  return extra / (1 + math.abs(extra) / reach)
end

--- `value` held in `low`..`high`, running on elastically past either.
function M.between(value, low, high, reach)
  local bound = math.max(low, math.min(high, value))
  return bound + M.band(value - bound, reach)
end

--- Whether a release `travel` px from its start at `velocity` px/s is a fling.
function M.fling(travel, velocity)
  return math.abs(travel) >= M.TRAVEL and math.abs(velocity or 0) >= M.FLING
end

--- A release from `from` to `to` at `velocity` px/s: its speed in distances
--- a second, as a spring easing takes it, and `on_done()`, called once.
function M.release(from, to, velocity, on_done)
  local speed = math.max(-CARRY, math.min(CARRY, velocity or 0))
  local done = false
  return { velocity = to ~= from and speed / (to - from) or 0, on_done = function()
    if done then return end
    done = true
    if on_done then on_done() end
  end }
end

-- The engine's easing for `motion` at `velocity`: a spring's path or a tween's curve.
local function curve(motion_, velocity)
  if motion_.kind == "spring" or motion_.stiffness then
    return { spring = { mass = motion_.mass, stiffness = motion_.stiffness, damping = motion_.damping,
      damping_ratio = motion_.damping_ratio, epsilon = motion_.epsilon, velocity = velocity } }
  end
  return motion_.easing or "out_cubic"
end

-- The pose that last moved each property of a node.
local owner = setmetatable({}, { __mode = "k" })

--- Sets `props` on `node` at once, or with `release` plays them there on
--- `motion` (a spring at the release's speed, or a tween), `release.delay`
--- ms late; a release that lands, or a tween of no duration, sets them at
--- once. Returns the animation's handle, if one runs.
function M.pose(node, props, release, motion_)
  local mine = {}
  owner[node] = owner[node] or {}
  for property in pairs(props) do owner[node][property] = mine end
  local timed = motion_ and motion_.kind ~= "spring" and not motion_.stiffness
  if not release or release.land or not motion_ or (timed and (motion_.duration or 0) <= 0) then
    for property, value in pairs(props) do node[property] = value end
    if release and release.on_done then release.on_done() end
    return nil
  end
  local easing, steps = curve(motion_, release.velocity or 0), {}
  for property, value in pairs(props) do
    steps[#steps + 1] = { node = node, property = property, to = value, easing = easing,
      duration = timed and motion_.duration or nil, delay = release.delay }
  end
  return morf.animation.play { { parallel = steps }, on_finished = function(reason)
    if reason ~= "completed" or not release.on_done then return end
    for property in pairs(props) do
      if owner[node][property] == mine then return release.on_done() end
    end
  end }
end

--- Swipe to dismiss on `node` (sets its `on_panned`): it follows a finger
--- the `spec.ways` it may leave and resists the others; let go past
--- `spec.distance` or flung it flies off and calls `spec.on_dismiss(way)`,
--- short of both it springs back, `spec.reveal` latching it open. Each move
--- and release goes through the `dismiss` verb of `spec.motion`, else of
--- the kit; a pointer drives it through `press`, `drag` and `release`.
function M.swipe(node, spec)
  local s = {}
  local rest = { x = 0, y = 0 }
  local held, opened, pressed
  local function can(axis)
    if type(spec.ways) == "function" then return spec.axes == nil or spec.axes[axis] == true end
    for _, way in ipairs(WAYS[axis]) do if spec.ways[way] then return true end end
    return false
  end
  local function extent(axis)
    return (spec.extent and spec.extent(axis)) or (axis == "x" and node.layout_width or node.layout_height) or 0
  end
  local function way_of(axis, travel) return WAYS[axis][travel < 0 and 1 or 2] end
  local function flown(way) return SIGN[way] * (extent(AXIS[way]) + PAST) end
  local function show(axis, offset, release)
    local verbs = spec.motion or motion.current()
    verbs.dismiss(node, { axis = axis, offset = offset, progress = math.abs(offset) / math.max(1, extent(axis)),
      release = release })
  end
  local function settle(axis, from, to, velocity)
    rest[axis] = to
    show(axis, to, M.release(from, to, velocity))
  end
  local function latch(way)
    if opened == way then return end
    opened = way
    if spec.on_revealed then spec.on_revealed(way) end
  end
  local function gone(axis, from, way, velocity)
    settle(axis, from, spec.stays and 0 or flown(way), velocity)
    opened = nil
    if spec.on_dismiss then spec.on_dismiss(way) end
  end

  local function pan(phase, dx, dy, vx, vy, x, y)
    if phase == "begin" then
      if spec.enabled and not spec.enabled() then return false end
      local axis = math.abs(dx) > math.abs(dy) and "x" or "y"
      local ways = get(spec.ways, x, y)
      -- Latched open, a pull back shuts it whichever way it goes.
      if not can(axis) or not ways or not (ways[way_of(axis, axis == "x" and dx or dy)] or rest[axis] ~= 0) then
        return false
      end
      held = { axis = axis, ways = ways, start = rest[axis] }
    end
    if not held then return false end
    local axis = held.axis
    local travel = axis == "x" and dx or dy
    if phase == "begin" or phase == "update" then
      local at = held.start + travel
      if at ~= 0 and not held.ways[way_of(axis, at)] then at = M.band(at, STIFF) end
      held.at, held.travel = at, travel
      show(axis, at)
      return true
    end
    local grip, velocity = held, (axis == "x" and vx or vy) or 0
    held = nil
    local at = grip.at
    if phase == "cancel" then settle(axis, at, grip.start, 0) return true end
    local way = at ~= 0 and way_of(axis, at) or nil
    local free = way and grip.ways[way]
    local reveal = way and spec.reveal and spec.reveal[way]
    local flung = free and M.fling(grip.travel, velocity) and velocity * SIGN[way] > 0
    if free and (math.abs(at) >= (get(spec.distance, way) or M.DISTANCE) or flung and math.abs(at) >= (reveal or 0)) then
      gone(axis, at, way, velocity)
    elseif reveal and math.abs(at) >= reveal / 2 and velocity * SIGN[way] >= 0 then
      settle(axis, at, SIGN[way] * reveal, velocity)
      latch(way)
    else
      settle(axis, at, 0, velocity)
      latch(nil)
    end
    return true
  end

  function s.on_panned(phase, ...)
    if phase == "begin" then pressed = nil end
    return pan(phase, ...)
  end
  --- A pointer's press, drag and release; `release` says whether it moved.
  function s.press(x, y) pressed = { x = x, y = y } end
  function s.drag(x, y)
    if not pressed then return end
    local dx, dy = x - pressed.x, y - pressed.y
    if not pressed.live then
      if math.max(math.abs(dx), math.abs(dy)) < SLOP then return end
      pressed.live = true
      if pan("begin", dx, dy, 0, 0, pressed.x, pressed.y) == false then pressed = nil return end
    end
    pressed.dx, pressed.dy = dx, dy
    pan("update", dx, dy, 0, 0)
  end
  function s.release(vx, vy)
    local was = pressed
    pressed = nil
    if not (was and was.live) then return false end
    pan("end", was.dx or 0, was.dy or 0, vx or 0, vy or 0)
    return true
  end
  --- Flies it off `way` on its spring, as a swipe past its distance does.
  function s.dismiss(way) gone(AXIS[way], rest[AXIS[way]], way, 0) end
  --- Brings it in from past `way`'s side to rest, on its spring.
  function s.arrive(way)
    local axis = AXIS[way]
    show(axis, -flown(way))
    settle(axis, -flown(way), 0, 0)
  end
  --- Puts it at rest at once, as a thing shown again.
  function s.reset()
    held, pressed, opened = nil, nil, nil
    for axis in pairs(WAYS) do
      rest[axis] = 0
      if can(axis) then show(axis, 0) end
    end
  end
  --- Shuts a latch, on its spring.
  function s.shut()
    for axis in pairs(WAYS) do
      if rest[axis] ~= 0 then settle(axis, rest[axis], 0, 0) end
    end
    latch(nil)
  end
  --- Which way it stands latched open, if any.
  function s.opened() return opened end
  node.on_panned = s.on_panned
  return s
end

-- Every view an overscroll holds, to find a larger one round a pull.
local pulled = setmetatable({}, { __mode = "k" })
-- What may have a pull past a view's end first (`M.yield_to`).
local takers = {}

--- Gives `taker(way, x, y)` the pulls past a view's end it returns true
--- for (`way` "up", "down", "left" or "right", from where the pull
--- starts): an overscroll leaves those to what holds the view, a sheet
--- such a pull shuts. Returns a function that takes it back.
function M.yield_to(taker)
  takers[#takers + 1] = taker
  return function()
    for i = #takers, 1, -1 do if takers[i] == taker then table.remove(takers, i) end end
  end
end

local function covers(flick, x, y)
  local left, top = flick.layout_x or 0, flick.layout_y or 0
  return x >= left and x < left + (flick.layout_width or 0) and y >= top and y < top + (flick.layout_height or 0)
end

local function area(flick) return (flick.layout_width or 0) * (flick.layout_height or 0) end

-- Whether a larger view under the point still has room the way `along` pulls.
local function enclosed(own, along, x, y)
  for other in pairs(pulled) do
    if other ~= own and other.sideways == own.sideways and covers(other.flick, x, y)
      and area(other.flick) >= area(own.flick) then
      local at = other.flick[other.property] or 0
      if along > 0 and at > 0.5 then return true end
      if along < 0 and at < other.room() - 0.5 then return true end
    end
  end
  return false
end

-- Whether a pull from `x`, `y` along `along` is another's: a taker's, or a larger view's.
local function yields(own, along, across, x, y)
  if not x or not y or math.abs(along) <= math.abs(across) then return false end
  local way
  if own.sideways then way = along < 0 and "left" or "right" else way = along < 0 and "up" or "down" end
  for _, taker in ipairs(takers) do if taker(way, x, y) then return true end end
  return enclosed(own, along, x, y)
end

--- A view (`spec.flick`) pulled past its end, on `holder`, the node holding
--- it (sets its `on_panned`): a pull runs it on elastically and let go it
--- settles back, each through the `overscroll` verb of `spec.motion`, else
--- of the kit; with `spec.on_refresh(done)`, a pull past the start let go
--- past `M.REST` holds it there until `done()`. A pull a taker
--- (`M.yield_to`) has, or one a larger view round it can still scroll, is
--- left to them. Returns `{ on_panned }`.
function M.overscroll(holder, spec)
  local flick, sideways = spec.flick, spec.sideways == true
  local property = sideways and "content_x" or "content_y"
  local reach = spec.reach or 120
  local held, refreshing, rest, shown = false, false, 0, 0
  local own = { flick = flick, room = spec.room, sideways = sideways, property = property }
  pulled[own] = true
  local function along(dx, dy) if sideways then return dx, dy end return dy, dx end
  local function pulled(fraction) if spec.on_pull then spec.on_pull(fraction, refreshing) end end
  local function show(offset, release)
    local verbs = spec.motion or motion.current()
    verbs.overscroll(flick, { property = property, rest = rest, offset = offset,
      progress = math.abs(offset) / reach, release = release })
  end
  local function glide(to, velocity)
    local from = shown
    shown = to
    show(to, M.release(from, to, velocity))
  end
  local function refresh(velocity)
    refreshing = true
    pulled(1)
    glide(M.REST, velocity)
    spec.on_refresh(function()
      refreshing = false
      pulled(0)
      if not held then glide(0, 0) end
    end)
  end
  local function pan(phase, dx, dy, vx, vy, x, y)
    local pull, across = along(dx, dy)
    if phase == "begin" then
      if math.abs(pull) <= math.abs(across) or yields(own, pull, across, x, y) then return false end
      rest, held = pull > 0 and 0 or math.max(0, spec.room()), true
    end
    if not held then return false end
    if phase == "begin" or phase == "update" then
      shown = M.band(pull, reach)
      show(shown)
      if rest == 0 and not refreshing then pulled(math.max(0, shown) / M.REST) end
      return true
    end
    held = false
    -- The view moves as fast as the band lets the finger move it.
    local velocity = (sideways and vx or vy) or 0
    velocity = phase == "cancel" and 0 or velocity / (1 + math.abs(pull) / reach) ^ 2
    if phase == "end" and rest == 0 and spec.on_refresh and not refreshing and shown >= M.REST then
      refresh(velocity)
      return true
    end
    if not refreshing then pulled(0) end
    glide((refreshing and rest == 0) and M.REST or 0, velocity)
    return true
  end
  holder.on_panned = pan
  return { on_panned = pan }
end

--- A node carried by a finger (sets its `on_panned`) or a pointer
--- (`press`, `drag`, `release`), each move through the `drag` verb of
--- `spec.motion`, else of the kit: held, it is lifted and follows; let go,
--- `spec.on_drop(x, y, vx, vy)` says where it rests, as an offset from its
--- place (`0, 0`, its place, when it says nothing), and it is set down
--- there at the finger's speed. `spec.enabled()` says whether it may move.
function M.drag(node, spec)
  spec = spec or {}
  local d, held, pressed = { x = 0, y = 0 }, nil, nil
  local function show(x, y, progress, release)
    local verbs = spec.motion or motion.current()
    verbs.drag(node, { x = x, y = y, progress = progress, release = release })
  end
  local function pan(phase, dx, dy, vx, vy)
    if phase == "begin" then
      if spec.enabled and not spec.enabled() then return false end
      held = { x = d.x, y = d.y }
    end
    if not held then return false end
    local x, y = held.x + dx, held.y + dy
    if phase == "begin" or phase == "update" then show(x, y, 1) return true end
    held = nil
    local to_x, to_y
    if phase == "end" and spec.on_drop then to_x, to_y = spec.on_drop(x, y, vx or 0, vy or 0) end
    d.x, d.y = to_x or 0, to_y or 0
    local far = math.sqrt((d.x - x) ^ 2 + (d.y - y) ^ 2)
    local speed = phase == "end" and math.sqrt((vx or 0) ^ 2 + (vy or 0) ^ 2) or 0
    show(d.x, d.y, 0, M.release(far, 0, -speed))
    return true
  end
  node.on_panned = pan
  local h = { on_panned = pan }
  function h.press(x, y) pressed = { x = x, y = y } end
  function h.drag(x, y)
    if not pressed then return end
    local dx, dy = x - pressed.x, y - pressed.y
    if not pressed.live then
      if math.max(math.abs(dx), math.abs(dy)) < SLOP then return end
      pressed.live = true
      if pan("begin", dx, dy) == false then pressed = nil return end
    end
    pressed.dx, pressed.dy = dx, dy
    pan("update", dx, dy)
  end
  function h.release(vx, vy)
    local was = pressed
    pressed = nil
    if not (was and was.live) then return false end
    pan("end", was.dx or 0, was.dy or 0, vx or 0, vy or 0)
    return true
  end
  --- Where it rests now, as an offset from its place.
  function h.at() return d.x, d.y end
  return h
end

local axes = 0
--- A drawer's travel, held by claims: the `drawer` verb's spring (of
--- `spec.motion`, else of the kit) aims `spec.node`'s `spec.property` at 0
--- while `spec.out()`, else at `spec.away()`, and a hand takes it over and
--- gives it back at the finger's speed. Returns `away` (a presence),
--- `grab`, `drag`, `release`, `stop` and `arrived`.
function M.axis(spec)
  axes = axes + 1
  local node, property, name = spec.node, spec.property, "kit.gesture.axis." .. axes
  local still = motion.style().reduced
  local hand = morf.signal(name .. ".hand", 0)
  local flight = morf.signal(name .. ".flight", 0)
  local held = morf.signal(name .. ".held", false)
  local thrown = morf.signal(name .. ".thrown", false)
  local set = {
    motion = motion.styled((spec.motion or motion.current()).drawer { node = node, property = property }),
    hand = { class = "state", when = held, motion = { duration = 0 }, set = { [property] = hand } },
    throw = { class = "state", when = thrown, set = { [property] = flight },
      motion = { duration = still and 0 or COAST, easing = "linear" } },
    out = { class = "posture", when = spec.out, set = { [property] = 0 } },
    away = { set = { [property] = spec.away } },
  }
  if spec.instant then
    set.jump = { class = "reflex", when = spec.instant, motion = { duration = 0 }, set = { [property] = spec.away } }
  end
  local claims = ui.claims(node, set)
  local after
  local A = { away = claims.away.presence }

  -- The spring takes over on the first frame that saw the coast begin.
  morf.effect(name .. ".thrown", function()
    if claims.throw.presence:get() > 0 then thrown:set(false) end
  end, { owner = node })

  local function current() return spec.out() and claims.out or claims.away end
  function A.arrived()
    return not held:get() and not thrown:get() and current().presence:get() >= 1
  end
  morf.effect(name .. ".landed", function()
    if not A.arrived() then return end
    local done = after
    after = nil
    if spec.landed then spec.landed() end
    if done then done() end
  end, { owner = node })

  function A.grab(from)
    after = nil
    hand:set(from or node[property])
    thrown:set(false)
    held:set(true)
    return hand:get()
  end
  function A.drag(position) hand:set(position) end
  --- Gives it back at `velocity` px/s; `done` runs once it lands.
  function A.release(velocity, done)
    after = done
    held:set(false)
    velocity = math.max(-CARRY, math.min(CARRY, velocity or 0))
    if velocity ~= 0 and not still then
      flight:set(hand:get() + velocity * COAST / 1000)
      thrown:set(true)
    end
  end
  function A.stop()
    after = nil
    held:set(false)
    thrown:set(false)
  end
  return A
end

return M
