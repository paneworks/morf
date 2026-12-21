-- ChillPill's tokens: the pixel skin's type classes, set in Monocraft.
local M = {}

M.font = "Monocraft, Goku, monospace"
M.mono = M.font

local function face(size, weight) return { size = size, weight = weight, family = M.font } end

M.type = {
  title_1 = face(28, 700), title_2 = face(20, 700), title_3 = face(17, 700), title_4 = face(16, 700),
  heading = face(14, 700), body = face(14, 400), caption_heading = face(12, 700), caption = face(12, 400),
  monospace = face(14, 400), numeric = { size = 14, weight = 400, family = M.font, features = { "tnum" } },
}

return M
