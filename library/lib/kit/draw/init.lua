-- The drawing helpers (lib.kit.surface) of the kit in use, for what is
-- built the same in every skin -- the composites, the archetypes -- to
-- draw its plates, borders, focus rings and shadows as fields, cut, edged
-- and lifted as the skin's `shape` tokens say.
--
--     local draw = require("lib.kit.draw")
--     draw.surface { anchors = { fill = true }, size = "large", fill = tokens.color("card_bg"),
--       border = { width = 1, color = tokens.color("border") }, depth = "shadow", label }
--
-- Each call draws with the kit in use as it is made, so what is built
-- again after a skin switch is cut as the new skin cuts.
local tokens = require("lib.kit.tokens")

local M = {}

for _, name in ipairs { "surface", "region", "surface_of", "corner", "box", "edged", "flat", "clip" } do
  M[name] = function(...) return tokens.kit().draw[name](...) end
end

--- The size class what is round-ended or round (a pill, a disc, a dot, a
--- bar's end) is cut at, as the skin's `shape.pill` says: `full` when
--- round, `small` when cut, `none` when square.
function M.pill() return ({ cut = "small", square = "none" })[tokens.shape("pill")] or "full" end

return M
