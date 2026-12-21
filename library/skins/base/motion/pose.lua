-- What the field verbs pose with (skins.base.motion.field and each skin's
-- own): the node a verb's target moves, the surface handle it was drawn
-- as, where a property rests, and several parts carried together on one
-- timing (lib.kit.gesture.pose).
local gesture = require("lib.kit.gesture")

local M = {}

function M.clamp(p) return math.max(0, math.min(1, p or 0)) end
function M.mix(a, b, p) return a + (b - a) * p end

--- `p` held to the nearest of `n` steps.
function M.steps(p, n)
  n = math.max(1, math.floor(n or 1))
  return math.floor(p * n + 0.5) / n
end

--- The surface handle `target` is, or the one the installed kit drew it as.
function M.handle(target)
  if type(target) == "table" and target.layers then return target end
  local ok, kit = pcall(require, "kit")
  local of = ok and type(kit) == "table" and type(kit.draw) == "table" and kit.draw.surface_of
  return of and of(target) or nil
end

--- The node `target` moves: itself, or a handle's own (none for a
--- region's member, whose field is shared).
function M.node(target)
  if type(target) == "table" and target.layers then return not target.region and target.node or nil end
  return target
end

local rests = setmetatable({}, { __mode = "k" })
--- Where `node`'s `property` rests: as it stood when a verb first moved it.
function M.rest(node, property)
  local own = rests[node]
  if not own then own = {} rests[node] = own end
  if own[property] == nil then own[property] = tonumber(node[property]) or 0 end
  return own[property]
end

--- `release` with `fn` run before its own `on_done`; nil without one.
function M.after(release, fn)
  if not release then return nil end
  local done = release.on_done
  return { velocity = release.velocity, delay = release.delay, land = release.land, on_done = function()
    fn()
    if done then done() end
  end }
end

--- Poses each part `{ node, props, delay = ms }` at once, or with
--- `release` on `timing`, each `delay` later than the release's own;
--- `release.on_done` runs once, after the last lands.
function M.all(parts, release, timing)
  local live = {}
  for _, part in ipairs(parts) do
    if part[1] and next(part[2]) then live[#live + 1] = part end
  end
  if not release then
    for _, part in ipairs(live) do gesture.pose(part[1], part[2]) end
    return
  end
  local left = #live
  local function landed()
    left = left - 1
    if left == 0 and release.on_done then release.on_done() end
  end
  if left == 0 then left = 1 return landed() end
  for _, part in ipairs(live) do
    local late = (release.delay or 0) + (part.delay or 0)
    gesture.pose(part[1], part[2], { velocity = release.velocity, delay = late > 0 and late or nil, land = release.land,
      on_done = landed }, timing)
  end
end

return M
