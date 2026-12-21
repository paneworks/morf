-- The pixel skin's tokens (halo's Pixel): Goku, a pixel face, at 14, 13
-- and 12 px; corners cut in grid steps; controls 34 px on an 8 px step;
-- every motion held in steps, never eased.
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

M.radius = { small = 4, medium = 4, large = 6, window = 6, popover = 4, tooltip = 2, group = 4, toggle = 2, alert = 6 }
M.PAD = 12
M.GAP = 8
M.control_height = 34
M.heights = { control = 34, row = 44, header_bar = 51, toolbar = 42 }
M.space = { xxs = 2, xs = 4, s = 8, m = 12, l = 16, xl = 24, control_height = 34, row_height = 44, header_height = 51 }

-- The grid every field snaps to, in px.
M.GRID = 2
-- Corners cut in one to three steps of the grid, a pill's and a disc's in
-- three, hard grid edges joined by stairs, a 1 px outline, a hard shadow a
-- grid step down and right, a bevel shade along the foot, pills cut as
-- their size class is and cards outlined rather than shaded.
local corner = base.corners("steps", { small = 2, medium = 4, large = 6 })
corner.full = corner.large
M.shape = {
  window_radius = 6, dialog_radius = 6, card_radius = 6, button_radius = 4, popover_radius = 4,
  border_opacity = 0.21, dim_opacity = 0.6, disabled_opacity = 0.5, focus_ring_width = 2,
  corner = corner, edge = "grid", edge_grid = M.GRID, pill = "cut", lift = "outline",
  seam = { profile = "stairs", blend = 4 }, stroke = { width = 1 },
  depth = {
    shadow = { offset_x = 2, offset_y = 2, blur = 0, spread = 0, opacity = 1 },
    glow = base.depth(0, 0, 0, 0),
    inner = { offset_y = -2, blur = 0, spread = 0, opacity = 0.9 },
  },
}

-- Every curve a held count of steps.
M.ease = { standard = "steps(3)", decelerate = "steps(4)", accelerate = "steps(2)" }

local DURATION = { small = 140, normal = 240, large = 360, page = 300 }

--- The durations, every one 0 when motion is reduced.
function M.duration(reduced)
  local out = {}
  for k, v in pairs(DURATION) do out[k] = reduced and 0 or v end
  return out
end

-- Each motion's held steps and its length in ms.
local HELD = { tone = { 3, 140 }, press = { 12, 240 }, release = { 4, 100 }, hover = { 8, 160 },
  shimmer = { 4, 1800 }, travel = { 4, 180 }, sink = { 2, 100 }, tap = { 3, 280 }, form = { 15, 300 },
  leave = { 12, 230 }, reveal = { 6, 240 }, wipe = { 15, 480 }, flip = { 5, 200 }, spin = { 8, 800 },
  march = { 24, 1600 }, drop = { 7, 350 }, gesture = { 4, 160 }, arrive = { 5, 200 }, drag = { 2, 120 },
  page = { 6, 240 }, notify = { 4, 200 }, unlock = { 8, 320 }, workspace = { 2, 150 } }

--- The springs as held tweens, the durations and `held`: each motion's
--- `{ steps, duration, easing }`; every length 0 when motion is reduced.
function M.motion(reduced)
  local d = M.duration(reduced)
  local held = {}
  for name, h in pairs(HELD) do
    held[name] = { steps = h[1], duration = reduced and 0 or h[2], easing = ("steps(%d)"):format(h[1]) }
  end
  return {
    spring = held.travel, spring_snappy = held.tone, spring_gentle = held.gesture,
    charge = held.travel, mark = held.tone, tint = held.tone,
    duration_short = d.small, duration_normal = d.normal, duration_long = d.large,
    easing = M.ease.standard, held = held,
  }
end

-- The base drawings' switches: line-drawn marks, a flat preferences group,
-- a scale's track and thumb, block meters and field icons on the grid.
M.extra = {
  halo = { lines = true },
  group = { inset = 0, trough = "lines", plate = "accent_soft", ink = "accent_text", radius = 2, hairlines = "always",
    weight = 500 },
  scale = { track = 6, radius = 0, thumb = { 4, 22 } },
  meter = { block = 6, gap = 2 },
  icon_mode = "field",
  icon_field = { edge = "grid", edge_grid = 1 },
}

return M
