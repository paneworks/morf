-- The pixel skin's tokens. One rule: everything is drawn in 2 px cells.
-- Outlines, separators, icons' strokes and letters' stems are one cell
-- thick, corners are cut in cells, a raised thing has a foot one cell deep,
-- and every motion is a few held steps.
local base = require("skins.base.tokens")
local type_ = require("skins.pixel.type")

local M = setmetatable({}, { __index = base })

M.font = type_.ui
M.mono = type_.mono
M.icon_font = "Material Symbols Sharp"

local FACES = type_.faces
local function face(f, weight, features)
  return { size = f.size, weight = weight or 400, family = f.family, features = features }
end

M.size = { small = FACES.caption.size, smaller = FACES.caption.size, normal = FACES.body.size,
  larger = FACES.body.size, large = FACES.title.size, extra = FACES.display.size }
M.type = {
  title_1 = face(FACES.display), title_2 = face(FACES.title), title_3 = face(FACES.title), title_4 = face(FACES.body),
  heading = face(FACES.body), body = face(FACES.body),
  caption_heading = face(FACES.caption, 700), caption = face(FACES.caption),
  monospace = { size = 16, weight = 400, family = M.mono }, numeric = face(FACES.caption, 700),
}

-- The cell everything is drawn in, in px.
M.GRID = 2
local G = M.GRID

M.radius = { small = G, medium = 2 * G, large = 2 * G, window = 2 * G, popover = 2 * G, tooltip = G, group = G,
  toggle = 0, alert = 2 * G }
M.PAD = 12
M.GAP = 8
M.control_height = 36
M.heights = { control = 36, row = 48, header_bar = 52, toolbar = 44 }
M.space = { xxs = 2, xs = 4, s = 8, m = 12, l = 16, xl = 24, control_height = 36, row_height = 48, header_height = 52 }

-- A control's corners lose one cell, a card's, popup's and window's a step
-- of two, what others draw round three.
local corner = base.corners("steps", { small = G, medium = 2 * G, large = 2 * G })
corner.full = { kind = "steps", radius = 3 * G }
M.shape = {
  window_radius = 2 * G, dialog_radius = 2 * G, card_radius = 2 * G, button_radius = G, popover_radius = 2 * G,
  border_opacity = 0.3, dim_opacity = 0.7, disabled_opacity = 0.45, focus_ring_width = G,
  corner = corner, edge = "pixel", edge_grid = G, pill = "cut", lift = "outline",
  seam = { profile = "stairs", blend = 2 * G }, stroke = { width = G },
  depth = {
    shadow = { offset_x = 2 * G, offset_y = 2 * G, blur = 0, spread = 0, opacity = 1 },
    glow = base.depth(0, 0, 0, 0),
    inner = { offset_y = -2 * G, blur = 0, spread = 0, opacity = 1 },
  },
}

-- Every curve a held count of steps.
M.ease = { standard = "steps(3)", decelerate = "steps(3)", accelerate = "steps(2)" }

local DURATION = { small = 100, normal = 160, large = 240, page = 200 }

--- The durations, every one 0 when motion is reduced.
function M.duration(reduced)
  local out = {}
  for k, v in pairs(DURATION) do out[k] = reduced and 0 or v end
  return out
end

-- Each motion's held steps and its length in ms.
local HELD = { tone = { 2, 80 }, press = { 2, 60 }, release = { 2, 80 }, hover = { 2, 80 }, travel = { 4, 140 },
  sink = { 1, 40 }, tap = { 5, 250 }, form = { 5, 160 }, leave = { 3, 100 }, dissolve = { 4, 180 },
  reveal = { 4, 140 }, wipe = { 12, 400 }, flip = { 3, 120 }, spin = { 8, 800 }, march = { 24, 1600 },
  gesture = { 4, 140 }, arrive = { 4, 160 }, drag = { 2, 80 }, page = { 5, 180 }, notify = { 4, 160 },
  unlock = { 6, 260 }, workspace = { 2, 100 } }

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

-- The base drawings' switches: a chosen toggle filled in the accent, a
-- scale's track and thumb, meters in blocks, type set in the skin's faces.
M.extra = {
  halo = { lines = true },
  group = { inset = G, trough = "lines", plate = "accent_fill", ink = "accent_ink", radius = 0, size = "normal",
    weight = 400, solid = true },
  scale = { track = 4 * G, radius = 0, thumb = { 12, 24 }, key = true },
  undershoot_line = "only",
  progress = { height = 5 * G, line = true },
  meter = { block = 3 * G, gap = G },
  icon_mode = "field",
  icon_field = { edge = "pixel", edge_grid = 1 },
  fit_text = type_.fit,
}

return M
