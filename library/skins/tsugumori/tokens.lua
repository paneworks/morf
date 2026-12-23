-- The tsugumori skin's tokens (halo's Tsugumori): Victor Mono, captions in
-- IBM Plex Sans JP; hard chamfers on every size class joined by chamfer
-- seams; controls 34 px on an 8 px step; quick motion in held steps.
local base = require("skins.base.tokens")

local M = setmetatable({}, { __index = base })

-- Faces on the Nix package's font path (MORF_FONT_PATH), both OFL.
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

-- Chamfers on every size class but none, hard edges, a deep shade under
-- what floats, pills and marks cut square, cards outlined.
local corner = base.corners("chamfer", { small = 3, medium = 5, large = 8 })
corner.none = { kind = "square", radius = 0 }
corner.full = { kind = "chamfer", radius = 6 }
M.shape = {
  window_radius = 0, dialog_radius = 0, card_radius = 0, button_radius = 0, popover_radius = 0,
  border_opacity = 0.14, dim_opacity = 0.6, disabled_opacity = 0.5, focus_ring_width = 2,
  corner = corner, edge = "hard", edge_grid = 1, pill = "square", lift = "outline", flat = true,
  seam = { profile = "chamfer", blend = 4 }, stroke = { width = 1 },
  depth = { shadow = base.depth(8, 26, 0, 1), glow = base.depth(0, 6, 0, 0.6), inner = base.depth(2, 0, 0, 1) },
}
M.ease = {
  standard = { x1 = 0.33, y1 = 1, x2 = 0.68, y2 = 1 },
  decelerate = { x1 = 0.33, y1 = 1, x2 = 0.68, y2 = 1 },
  accelerate = { x1 = 0.76, y1 = 0, x2 = 0.24, y2 = 1 },
  snap = { x1 = 0.25, y1 = 1.4, x2 = 0.45, y2 = 1 },
}

local DURATION = { small = 140, normal = 220, large = 320, page = 360 }

--- The durations, every one 0 when motion is reduced.
function M.duration(reduced)
  local out = {}
  for k, v in pairs(DURATION) do out[k] = reduced and 0 or v end
  return out
end

--- base's springs with these durations, easings and held `steps`.
function M.motion(reduced)
  local out = base.motion(reduced)
  local d = M.duration(reduced)
  out.duration_short, out.duration_normal, out.duration_long, out.duration_page = d.small, d.normal, d.large, d.page
  out.easing, out.snap = M.ease.standard, M.ease.snap
  out.steps = 4
  out.stepped = "steps(4)"
  -- The battery's level, marks and colours.
  local function spring(stiffness, ratio)
    if reduced then return { duration = 0 } end
    return { kind = "spring", mass = 1, stiffness = stiffness, damping = 2 * ratio * math.sqrt(stiffness) }
  end
  out.charge, out.mark, out.tint = spring(560, 0.84), spring(900, 0.78), spring(1600, 1)
  return out
end

-- Switches base's drawings read.
M.extra = {
  halo = { lines = true, square = true },
  label_weight = 400, button = "outline",
  group = { inset = 0, trough = "lines", plate = "accent_soft", ink = "accent_text", radius = 0, bar = true,
    hairlines = "always", weight = 400 },
  scale = { track = 8, radius = 0, thumb = { 3, 22 }, thumb_radius = 0, hatch = 5 },
  meter = { block = 4, gap = 2 },
  label = { title_4 = { caps = true, role = "accent_text" }, caption_heading = { caps = true, role = "accent_text" } },
  icon_mode = "field",
  icon_shape = { corner = "chamfer", radius = 1 },
}

return M
