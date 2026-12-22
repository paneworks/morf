-- ChillPill's tokens: the pixel skin's, its interface and titles in
-- Monocraft, whose pixels at 18 px are the skin's own 2 px cells.
local type_ = require("skins.pixel.type")

local M = {}

local CAPTION = type_.faces.caption
local BODY = { family = "Monocraft, Pixel Operator, monospace", size = 18, line = 22, upto = 26 }
local TITLE = { family = BODY.family, size = 36, line = 42, upto = 45 }

M.font = BODY.family
M.size = { small = CAPTION.size, smaller = CAPTION.size, normal = BODY.size, larger = BODY.size, large = BODY.size,
  extra = TITLE.size }

local function face(f, weight) return { size = f.size, weight = weight or 400, family = f.family } end
M.type = {
  title_1 = face(TITLE), title_2 = face(BODY), title_3 = face(BODY), title_4 = face(BODY),
  heading = face(BODY), body = face(BODY),
}
M.extra = { fit_text = type_.fitter({ CAPTION, BODY, TITLE }, BODY) }

return M
