-- The material skin's tokens, Material 3 Expressive after halo's Material
-- You: Roboto Flex (Roboto where it is not installed) at 14, 13 and 12 px;
-- Material Symbols Rounded; M3's shape scale (8, 16, 28 and a pill) cut
-- round and joined by wide liquid seams; controls 34 px on an 8 px step;
-- the expressive spatial springs and the effects springs.
local base = require("skins.base.tokens")

local M = setmetatable({}, { __index = base })

M.font = "Roboto Flex, Roboto, sans-serif"
M.mono = "Roboto Mono, IBM Plex Mono, monospace"
M.icon_font = "Material Symbols Rounded"

local function face(size, weight, family) return { size = size, weight = weight, family = family or M.font } end

M.size = { small = 12, smaller = 13, normal = 14, larger = 16, large = 22, extra = 28 }
M.type = {
  title_1 = face(28, 400), title_2 = face(22, 500), title_3 = face(18, 500), title_4 = face(16, 500),
  heading = face(14, 600), body = face(14, 400), caption_heading = face(12, 600), caption = face(12, 400),
  monospace = face(14, 400, M.mono), numeric = { size = 14, weight = 400, family = M.font, features = { "tnum" } },
}

M.radius = { small = 8, medium = 12, large = 16, window = 20, popover = 16, tooltip = 8, group = 17, toggle = 17,
  alert = 28 }
M.PAD = 12
M.GAP = 8
M.control_height = 34
M.heights = { control = 34, row = 48, header_bar = 51, toolbar = 42 }
M.space = { xxs = 2, xs = 4, s = 8, m = 12, l = 16, xl = 24, control_height = 34, row_height = 48, header_height = 51 }
-- M3's corner scale for each size class, smooth edges melted by a wide
-- quadratic seam, a hairline, a soft elevation, a bloom and an inner shade.
M.shape = {
  window_radius = 20, dialog_radius = 28, card_radius = 16, button_radius = 17, popover_radius = 16,
  border_opacity = 0.12, dim_opacity = 0.32, disabled_opacity = 0.38, focus_ring_width = 3,
  corner = base.corners("round", { small = 8, medium = 16, large = 28 }),
  edge = "smooth", edge_grid = 1, seam = { profile = "quadratic", blend = 18 }, stroke = { width = 1 },
  depth = { shadow = base.depth(1, 3, 1, 0.15), glow = base.depth(0, 16, 0, 0.14), inner = base.depth(0, 2, 0, 0.08) },
}
M.ease = {
  standard = { x1 = 0.2, y1 = 0, x2 = 0, y2 = 1 },
  decelerate = { x1 = 0.05, y1 = 0.7, x2 = 0.1, y2 = 1 },
  accelerate = { x1 = 0.3, y1 = 0, x2 = 0.8, y2 = 0.15 },
  spatial = { x1 = 0.38, y1 = 1.21, x2 = 0.22, y2 = 1 },
}

local DURATION = { small = 200, normal = 300, large = 450, page = 400 }

--- The durations, every one 0 when motion is reduced.
function M.duration(reduced)
  local out = {}
  for k, v in pairs(DURATION) do out[k] = reduced and 0 or v end
  return out
end

--- M3 Expressive's springs as morf's (a damping ratio over a stiffness):
--- spatial ones that overshoot for what moves and changes shape, effects
--- ones that do not for colour and opacity; durations and the easings.
--- Every one instant when `reduced`.
function M.motion(reduced)
  local function spring(stiffness, ratio)
    if reduced then return { duration = 0 } end
    return { kind = "spring", mass = 1, stiffness = stiffness, damping = 2 * ratio * math.sqrt(stiffness) }
  end
  local d = M.duration(reduced)
  return {
    spring = spring(380, 0.8), spring_snappy = spring(800, 0.6), spring_gentle = spring(200, 0.8),
    effects = spring(1600, 1), effects_fast = spring(3800, 1),
    duration_short = d.small, duration_normal = d.normal, duration_long = d.large, duration_page = d.page,
    easing = M.ease.standard, easing_out = M.ease.decelerate, easing_in = M.ease.accelerate,
    easing_spatial = M.ease.spatial,
  }
end

-- The kit's switches: icons at M3's weight 400, pill spin buttons and
-- 600 initials in the base drawings, linked choices on the accent, a
-- scale's thumb a bar.
M.extra = {
  icon_weight = 400,
  halo = { round = true, weight = 600 },
  group = { inset = 3, trough = "soft", plate = "accent_fill", ink = "accent_ink", round = true, weight = 600 },
  scale = { track = 16, thumb = { 4, 44 }, thumb_radius = 2 },
}

return M
