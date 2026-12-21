-- The pixel skin's tokens (halo's Pixel): Goku, a pixel face, at 14, 13
-- and 12 px; small radii (3, 5, 7); controls 34 px on an 8 px step; motion
-- in steps, never eased.
local base = require("skins.base.tokens")

local M = setmetatable({}, { __index = base })

M.font = "Goku, Victor Mono, IBM Plex Mono, monospace"
M.mono = M.font
M.icon_font = "Material Symbols Sharp"

local function face(size, weight, family) return { size = size, weight = weight, family = family or M.font } end

M.size = { small = 12, smaller = 13, normal = 14, larger = 16, large = 20, extra = 28 }
M.type = {
  title_1 = face(28, 700), title_2 = face(20, 700), title_3 = face(17, 700), title_4 = face(16, 700),
  heading = face(14, 700), body = face(14, 400), caption_heading = face(12, 700), caption = face(12, 400),
  monospace = face(14, 400), numeric = { size = 14, weight = 400, family = M.font, features = { "tnum" } },
}

M.radius = { small = 5, medium = 5, large = 7, window = 7, popover = 5, tooltip = 3, group = 5, toggle = 3, alert = 7 }
M.PAD = 12
M.GAP = 8
M.control_height = 34
M.heights = { control = 34, row = 44, header_bar = 51, toolbar = 42 }
M.space = { xxs = 2, xs = 4, s = 8, m = 12, l = 16, xl = 24, control_height = 34, row_height = 44, header_height = 51 }
-- Corners cut in one, two and three steps of 2 px blocks on a 2 px grid,
-- joined by stairs, a 1 px outline, a hard shadow 2 px down and a bevel.
M.shape = {
  window_radius = 7, dialog_radius = 7, card_radius = 7, button_radius = 5, popover_radius = 5,
  border_opacity = 0.21, dim_opacity = 0.6, disabled_opacity = 0.5, focus_ring_width = 2,
  corner = base.corners("steps", { small = 2, medium = 4, large = 6 }), edge = "grid", edge_grid = 2,
  seam = { profile = "stairs", blend = 4 }, stroke = { width = 1 },
  depth = { shadow = base.depth(2, 0, 0, 0.5), glow = base.depth(0, 0, 0, 0), inner = base.depth(2, 0, 0, 0.2) },
}
M.ease = { standard = "linear", decelerate = "linear", accelerate = "linear" }

-- halo's switches for the shared drawings (skins.halo).
M.extra = {
  halo = { motion = "tap", blocks = true, header = "rule", lines = true, weight = 500, section = "grip", sprites = true },
  group = { inset = 0, trough = "lines", plate = "accent_soft", ink = "accent_text", radius = 3, hairlines = "always",
    weight = 500 },
  scale = { track = 6, radius = 0, thumb = { 4, 22 } },
  meter = { block = 6, gap = 2 },
  icon_mode = "field",
  icon_field = { edge = "grid", edge_grid = 1 },
}

return M
