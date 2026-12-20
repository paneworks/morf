-- Motion verbs (docs/UI.md, "Motion verbs"), called as `draw.motion`: the
-- current skin chain's, given the one it replaces, else the kit's own.
local M = {}

M.VERBS = { "travel", "body", "hover", "press", "feedback", "focus", "appear", "pour", "reveal", "edge", "swap",
  "morph", "busy", "busy_bar", "stretch", "change_skin", "dismiss", "overscroll", "arrive", "text_morph" }
M.FLAGS = { needs_pointer = true, has_feedback = true }

-- Verbs that land at once with motion reduced, each given the verb it
-- stands in for.
local LAND = {}
function LAND.travel(_, node, _, to)
  node.x, node.y, node.width, node.height = to[1], to[2], to[3], to[4]
  return { stop = function() end }
end
function LAND.change_skin(_, _, o)
  if o and o.on_done then o.on_done() end
  return { stop = function() end, go = function() end }
end
-- A gesture verb's release (lib.kit.gesture), put where it goes at once by
-- whichever skin's verb.
local function landing(verb, target, o, ...)
  if o and o.release then
    local landed = {}
    for key, value in pairs(o) do landed[key] = value end
    landed.release = { land = true, on_done = o.release.on_done }
    o = landed
  end
  return verb(target, o, ...)
end
LAND.dismiss, LAND.overscroll, LAND.arrive = landing, landing, landing

--- `own` (the kit's verbs) under the current skin's; `reduced()` lands some.
function M.bind(own, reduced)
  local skin = require("lib.kit.skin")
  local out = {}
  for _, name in ipairs(M.VERBS) do
    local base, land = own[name], LAND[name]
    local function chosen(...)
      local verb = skin.verb(name)
      if verb then return verb(base, ...) end
      return base(...)
    end
    out[name] = function(...)
      if land and reduced() then return land(chosen, ...) end
      return chosen(...)
    end
  end
  return out
end

--- The base verbs bound as `draw.motion`, once per kit; returns them.
function M.attach(theme, draw)
  if draw.motion == nil then
    draw.motion = M.bind(require("skins.base.motion")(theme, draw), function() return theme.reduced end)
  end
  return draw.motion
end

local fallback
--- The installed kit's verbs, else the default kit's.
function M.current()
  local ok, kit = pcall(require, "kit")
  if ok and type(kit) == "table" and type(kit.motion) == "table" then return kit.motion end
  fallback = fallback or require("lib.kit.skins.default").make { use = false }
  return fallback.motion
end

--- Whether the active skin tracks live pointer coordinates on hover.
function M.needs_pointer() return require("lib.kit.skin").verb("needs_pointer") == true end

--- Whether the active skin draws a pointer/press feedback overlay.
function M.has_feedback()
  local skin = require("lib.kit.skin")
  local flag = skin.verb("has_feedback")
  if flag ~= nil then return flag == true end
  return skin.verb("feedback") ~= nil
end

return M
