-- Motion verbs (docs/UI.md, "Motion verbs"): a kit's drawings call them
-- through `draw.motion`; each comes from the first skin along the current
-- one's chain that brings it (lib.kit.skin, `motion`), given the verb it
-- replaces first, else from the kit's own. Reduced, `travel` lands at once.
local M = {}

M.VERBS = { "travel", "body", "hover", "press", "focus", "appear", "pour", "reveal", "edge", "swap", "morph",
  "busy", "busy_bar", "stretch" }

-- Verbs that land at once with motion reduced.
local LAND = {}
function LAND.travel(node, _, to)
  node.x, node.y, node.width, node.height = to[1], to[2], to[3], to[4]
  return { stop = function() end }
end

--- The verbs a kit's drawings call: `own` (the kit's), under the current
--- skin's; `reduced()` says whether motion is reduced.
function M.bind(own, reduced)
  local skin = require("lib.kit.skin")
  local out = {}
  for _, name in ipairs(M.VERBS) do
    local base, land = own[name], LAND[name]
    out[name] = function(...)
      if land and reduced() then return land(...) end
      local verb = skin.verb(name)
      if verb then return verb(base, ...) end
      return base(...)
    end
  end
  return out
end

--- The base skin's verbs for a kit's `theme` and drawing helpers, bound
--- as `draw.motion` unless the kit has them already; returns them.
function M.attach(theme, draw)
  if draw.motion == nil then
    draw.motion = M.bind(require("skins.base.motion")(theme, draw), function() return theme.reduced end)
  end
  return draw.motion
end

local fallback
--- The installed kit's verbs (`require("kit").motion`), else the default
--- kit's, for what is built the same in every kit.
function M.current()
  local ok, kit = pcall(require, "kit")
  if ok and type(kit) == "table" and type(kit.motion) == "table" then return kit.motion end
  fallback = fallback or require("lib.kit.skins.default").make { use = false }
  return fallback.motion
end

return M
