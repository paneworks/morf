-- Lattice's tokens over base's: chamfered corners and seams to match its
-- plates, a heavier stroke, and `extra.slant`, how far a plate's ends
-- reach in as a share of its height.
local base = require("skins.base.tokens")

local M = {}

M.shape = {
  corner = base.corners("chamfer", { small = 8, medium = 10, large = 14 }),
  seam = { profile = "chamfer", blend = 6 },
  stroke = { width = 1.5 },
}
M.extra = { slant = 0.35 }

return M
