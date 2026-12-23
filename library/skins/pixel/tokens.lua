-- The pixel skin's tokens: corners cut in 3 px steps, whole 1 px lines and
-- no shades, type in Geist with what is large in Geist Pixel, and the
-- times its fronts of pixels run for.
local base = require("skins.base.tokens")
local type_ = require("skins.pixel.type")

local M = setmetatable({}, { __index = base })

M.font, M.mono = type_.ui, type_.mono
M.icon_font = "Material Symbols Sharp"

M.size = { small = 12, smaller = 13, normal = 14, larger = 16, large = 18, extra = type_.PIXEL }

local function face(size, weight, family) return { size = size, weight = weight, family = family or M.font } end
M.type = {
  title_1 = face(type_.PIXEL, 400, type_.display), title_2 = face(18, 600), title_3 = face(18, 500),
  title_4 = face(16, 600), heading = face(14, 600), body = face(14, 400),
  caption_heading = face(12, 600), caption = face(12, 400), monospace = face(13, 400, M.mono),
  numeric = { size = 14, weight = 400, family = M.font, features = { "tnum" } },
}

M.radius = { small = 3, medium = 6, large = 6, window = 9 }
M.control_height = 34

local FLAT = base.depth(0, 0, 0, 0)
local corner = base.corners("steps", M.radius)
corner.full = { kind = "steps", radius = 6 }
M.shape = setmetatable({
  window_radius = M.radius.window, dialog_radius = M.radius.window, card_radius = M.radius.large,
  button_radius = M.radius.small, popover_radius = M.radius.large,
  border_opacity = 1, dim_opacity = 0.62, disabled_opacity = 0.4, focus_ring_width = 2,
  corner = corner, edge_grid = 3, pill = "cut", lift = "outline",
  depth = { shadow = FLAT, glow = FLAT, inner = FLAT },
}, { __index = base.shape })

local DURATION = { small = 140, normal = 240, large = 380, page = 420 }

--- The durations, every one 0 when motion is reduced.
function M.duration(reduced)
  local out = {}
  for name, ms in pairs(DURATION) do out[name] = reduced and 0 or ms end
  return out
end

function M.motion(reduced)
  local out, d = base.motion(reduced), M.duration(reduced)
  out.duration_short, out.duration_normal, out.duration_long, out.duration_page = d.small, d.normal, d.large, d.page
  return out
end

M.extra = {
  destructive_tint = false, icon_weight = 400, spinner_ink = "ink", dot_ink = "ink", label_weight = 500,
  undershoot_line = "only", fit_text = type_.fit, button = "outline",
  scale = { track = 4, dots = true }, progress = { height = 4, dots = true }, meter = { block = 4, gap = 2 },
  group = { inset = 2, plate = "accent_fill", ink = "accent_ink", radius = 4, size = "normal", weight = 500, solid = true },
}

return M
