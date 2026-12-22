-- The live skin: the appearance's skin as `require("kit")`,
-- followed. A new skin is built first (a refused one leaves the current);
-- each registered surface is held under its `change_skin` while controls
-- rebuild a batch a timer apart, then the old look drains away. The shell's
-- own surface and every open window blend in the active skin's `blend`.
local morf = require("morf")
local appearance = require("lib.kit.appearance")
local packages = require("lib.kit.skin_package")

local M = {}

local LOOK = { scheme = true, contrast = true, palette_variant = true }
-- What a slider drags: changes nearer together than DRAG are one, covered once.
local TINT, DRAG = { seed = true, accent = true }, 600
-- Controls per batch, and the longest the old look is held.
local BATCH, HOLD = 16, 3000

local active, held, following, refused
local surfaces, before_listeners, listeners, serial, switch_gen = {}, {}, {}, 0, 0
local dragging = 0

local function copy(t, more)
  local out = {}
  for k, v in pairs(t or {}) do out[k] = v end
  for k, v in pairs(more or {}) do out[k] = v end
  return out
end

local function remove(list, item)
  for i, each in ipairs(list) do
    if each == item then table.remove(list, i) return end
  end
end

--- The installed kit: whichever skin is active.
M.kit = setmetatable({}, {
  __index = function(_, key) return active and active[key] end,
  __newindex = function(_, key, value) if active then active[key] = value end end,
})

--- Sets the shell's own surface and every open window to `kit`'s blend space.
function M.blend(kit)
  local space = kit.blend or "linear"
  morf.surface.blend = space
  for _, win in ipairs(morf.window.list()) do win.blend = space end
end

--- Installs and follows the appearance's skin; `options` go to skins.base.kit.
function M.start(options)
  if active then return M.kit end
  held = copy(options)
  active = packages.make(appearance.get("skin"), copy(held))
  refused = packages.refused(appearance.get("skin"))
  M.blend(active)
  package.loaded.kit = M.kit
  following = appearance.on_change(M.changed)
  return M.kit
end

--- Stops following; the kit stays.
function M.stop()
  if following then following() following = nil end
end

--- The kit in use, or nil before `start`.
function M.active() return active end

--- Why the last skin asked for was refused, or nil.
function M.refused() return refused end

--- Covers `root` on each change (`window`, nil for the own surface); returns a stop.
function M.surface(root, window)
  serial = serial + 1
  local entry = { root = root, window = window, name = "morf.skin." .. serial }
  surfaces[#surfaces + 1] = entry
  return function() remove(surfaces, entry) end
end

--- Calls `fn(kit, old)` before each skin switch installs; returns a stop.
function M.before_switch(fn)
  before_listeners[#before_listeners + 1] = fn
  return function() remove(before_listeners, fn) end
end

--- Calls `fn(kit, old)` after each skin switch; returns a stop.
function M.on_switch(fn)
  listeners[#listeners + 1] = fn
  return function() remove(listeners, fn) end
end

local function hold(entry, on)
  if entry.window then return entry.window:snapshot(entry.name, on) end
  return morf.window.snapshot(entry.name, on)
end

--- The active skin's `change_skin` over every surface from its held frame
--- (`how.x`, `how.y`, `how.held`); returns the handles.
function M.cover(how)
  how = how or {}
  local motion = require("lib.kit.motion").current()
  local handles = {}
  for _, entry in ipairs(copy(surfaces)) do
    local ok_held, took = pcall(hold, entry, true)
    took = ok_held and took
    local ok, handle = pcall(motion.change_skin, entry.root, {
      picture = took and ("gpu:" .. entry.name) or nil, x = how.x, y = how.y, held = how.held,
      on_done = function() if took then pcall(hold, entry, false) end end,
    })
    if ok and type(handle) == "table" then
      handles[#handles + 1] = handle
    elseif not ok then
      morf.log("warn", "kit.live: change_skin failed: " .. tostring(handle))
    end
  end
  return handles
end

--- Switches to package `id`, covered (`how` as for `cover`); nil and why if refused.
function M.switch(id, how)
  local kit, why = packages.try(id, copy(held, { use = false }))
  if not kit then
    refused = why
    local now = active and active.package and active.package.id or "the current skin"
    morf.log("warn", ("kit.live: skin %s is refused, %s stays: %s"):format(id, now, why))
    return nil, why
  end
  refused = nil
  local old = active
  active = kit
  local handles = M.cover(copy(how, { held = true }))
  M.blend(kit)
  for _, fn in ipairs(copy(before_listeners)) do
    local ok, problem = pcall(fn, kit, old)
    if not ok then morf.log("warn", "kit.live: a before_switch listener failed: " .. tostring(problem)) end
  end
  switch_gen = switch_gen + 1
  local gen = switch_gen
  local ready, released
  local function release()
    if released or not handles or not ready then return end
    released = true
    for _, handle in ipairs(handles) do if handle.go then handle.go() end end
  end
  kit.use { batch = BATCH, done = function()
    morf.time.timer(1, function()
      if gen ~= switch_gen then ready = true release() return end
      ready = true
      for _, fn in ipairs(copy(listeners)) do
        local ok, problem = pcall(fn, kit, old)
        if not ok then morf.log("warn", "kit.live: a switch listener failed: " .. tostring(problem)) end
      end
      release()
    end, false)
  end }
  morf.time.timer(HOLD, function() ready = true release() end, false)
  return kit
end

--- An appearance change: a new skin switched to, another look change covered.
function M.changed(changed)
  local look, tint = false, false
  for _, name in ipairs(changed) do
    if name == "skin" then return M.switch(appearance.get("skin")) end
    look, tint = look or LOOK[name] == true, tint or TINT[name] == true
  end
  if tint then
    look = look or dragging == 0
    dragging = dragging + 1
    morf.time.timer(DRAG, function() dragging = dragging - 1 end, false)
  end
  if look then M.cover() end
end

return M
