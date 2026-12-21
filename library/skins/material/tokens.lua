-- The material skin's tokens (halo's Material You): Roboto at 14, 13 and
-- 12 px; pills for buttons and groups, fields 10, cards 18; controls 34 px
-- on an 8 px step; Material 3's standard, emphasised and spatial curves.
local base = require("skins.base.tokens")

local M = setmetatable({}, { __index = base })

M.font = "Roboto, IBM Plex Sans, sans-serif"
M.mono = "IBM Plex Mono, monospace"
M.icon_font = "Material Symbols Rounded"

local function face(size, weight, family) return { size = size, weight = weight, family = family or M.font } end

M.size = { small = 12, smaller = 13, normal = 14, larger = 16, large = 22, extra = 28 }
M.type = {
  title_1 = face(28, 400), title_2 = face(22, 500), title_3 = face(18, 500), title_4 = face(16, 500),
  heading = face(14, 600), body = face(14, 400), caption_heading = face(12, 600), caption = face(12, 400),
  monospace = face(14, 400, M.mono), numeric = { size = 14, weight = 400, family = M.font, features = { "tnum" } },
}

M.radius = { small = 10, medium = 10, large = 18, window = 18, popover = 14, tooltip = 6, group = 17, toggle = 17,
  alert = 28 }
M.PAD = 12
M.GAP = 8
M.control_height = 34
M.heights = { control = 34, row = 48, header_bar = 51, toolbar = 42 }
M.space = { xxs = 2, xs = 4, s = 8, m = 12, l = 16, xl = 24, control_height = 34, row_height = 48, header_height = 51 }
-- Round corners (a field 10, a popover 14, a card 18), smooth edges joined
-- by wide liquid seams, a hairline, an elevation shade and a soft bloom.
M.shape = {
  window_radius = 18, dialog_radius = 28, card_radius = 18, button_radius = 17, popover_radius = 14,
  border_opacity = 0.10, dim_opacity = 0.6, disabled_opacity = 0.38, focus_ring_width = 2,
  corner = base.corners("round", { small = M.radius.small, medium = M.radius.popover, large = M.radius.large }),
  edge = "smooth", edge_grid = 1, seam = { profile = "quadratic", blend = 16 }, stroke = { width = 1 },
  depth = { shadow = base.depth(1, 3, 1, 0.15), glow = base.depth(0, 12, 0, 0.12), inner = base.depth(0, 0, 0, 0) },
}
M.ease = {
  standard = { x1 = 0.2, y1 = 0, x2 = 0, y2 = 1 },
  decelerate = { x1 = 0.05, y1 = 0.7, x2 = 0.1, y2 = 1 },
  accelerate = { x1 = 0.3, y1 = 0, x2 = 0.8, y2 = 0.15 },
  spatial = { x1 = 0.38, y1 = 1.21, x2 = 0.22, y2 = 1 },
}

-- halo's switches for the shared drawings (lib.kit.draw).
M.extra = {
  halo = { motion = "ripple", header = "wave", round = true, weight = 600, bloom = true },
  group = { inset = 3, trough = "soft", plate = "accent_fill", ink = "accent_ink", round = true, weight = 600 },
  scale = { track = 6, thumb = { 4, 26 }, thumb_radius = 2 },
}

return M
