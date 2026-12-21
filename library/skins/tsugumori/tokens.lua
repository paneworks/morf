-- The tsugumori skin's tokens (halo's Tsugumori): Victor Mono at 14, 13
-- and 12 px, captions in IBM Plex Sans JP; square everywhere; controls 34
-- px on an 8 px step; an easing out and a snap that overshoots.
local base = require("skins.base.tokens")

local M = setmetatable({}, { __index = base })

M.font = "Victor Mono, IBM Plex Mono, monospace"
M.mono = M.font
M.caption_font = "IBM Plex Sans JP, Noto Sans CJK JP, sans-serif"
M.icon_font = "Material Symbols Sharp"

local function face(size, weight, family) return { size = size, weight = weight, family = family or M.font } end

M.size = { small = 12, smaller = 13, normal = 14, larger = 16, large = 20, extra = 28 }
M.type = {
  title_1 = face(28, 500), title_2 = face(20, 500), title_3 = face(17, 500), title_4 = face(16, 500),
  heading = face(14, 600), body = face(14, 400), caption_heading = face(12, 600), caption = face(12, 400),
  monospace = face(14, 400), numeric = { size = 14, weight = 400, family = M.font, features = { "tnum" } },
}

M.radius = { small = 0, medium = 0, large = 0, window = 0, popover = 0, tooltip = 0, group = 0, toggle = 0, alert = 0 }
M.PAD = 12
M.GAP = 8
M.control_height = 34
M.heights = { control = 34, row = 44, header_bar = 51, toolbar = 42 }
M.space = { xxs = 2, xs = 4, s = 8, m = 12, l = 16, xl = 24, control_height = 34, row_height = 44, header_height = 51 }
-- Chamfered corners, hard edges joined by chamfers, a hairline, a deep
-- soft shade under what floats and the accent's glow.
M.shape = {
  window_radius = 0, dialog_radius = 0, card_radius = 0, button_radius = 0, popover_radius = 0,
  border_opacity = 0.14, dim_opacity = 0.6, disabled_opacity = 0.5, focus_ring_width = 2,
  corner = base.corners("chamfer", { small = 3, medium = 5, large = 8 }), edge = "hard", edge_grid = 1,
  seam = { profile = "chamfer", blend = 4 }, stroke = { width = 1 },
  depth = { shadow = base.depth(8, 26, 0, 0.35), glow = base.depth(0, 6, 0, 0.6), inner = base.depth(0, 0, 0, 0) },
}
M.ease = {
  standard = { x1 = 0.33, y1 = 1, x2 = 0.68, y2 = 1 },
  decelerate = { x1 = 0.33, y1 = 1, x2 = 0.68, y2 = 1 },
  accelerate = { x1 = 0.76, y1 = 0, x2 = 0.24, y2 = 1 },
  snap = { x1 = 0.25, y1 = 1.4, x2 = 0.45, y2 = 1 },
}

-- halo's switches for the shared drawings (skins.halo).
M.extra = {
  halo = { ticks = true, header = "ruler", lines = true, bar = true, square = true, weight = 400, section = "caption",
    numbered = true, decode = true },
  group = { inset = 0, trough = "lines", plate = "accent_soft", ink = "accent_text", radius = 0, bar = true,
    hairlines = "always", weight = 400 },
  scale = { track = 8, radius = 0, thumb = { 3, 22 }, thumb_radius = 0, hatch = 5 },
  meter = { block = 4, gap = 2 },
  label = { title_4 = { caps = true, role = "accent_text" }, caption_heading = { caps = true, role = "accent_text" } },
  icon_mode = "field",
  icon_shape = { corner = "chamfer", radius = 1 },
}

return M
