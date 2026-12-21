-- The base skin's tokens: a palette grown from one seed (skins.base.palette)
-- in light, dark and high contrast, and the type, shape and motion the
-- drawings read. A palette holds every role, libadwaita's names for them,
-- and `dim_fg`, `info_bg`, `extra_bg`, `tooltip_bg`, `toast_bg`, `wash`
-- (the ink's alpha per state layer), `strong` and `dark`.
local contract = require("lib.kit.contract")

local M = {}

local WASH = { button = 0.10, hover = 0.07, active = 0.16, selected = 0.10, checked = 0.24, raised_hover = 0.15 }
local STRONG_WASH = { button = 0.12, hover = 0.14, active = 0.28, selected = 0.18, checked = 0.30, raised_hover = 0.22 }
local WINDOWS = contract.vocabularies.windows.colors
local INPUT = { light = {}, dark = { dark = true }, high_contrast = { strong = true } }

-- The base roles in the drawings' names.
local function expand(r)
  local p = {}
  for name, v in pairs(r) do p[name] = v end
  for name, role in pairs(WINDOWS) do p[name] = r[name] or r[role] end
  p.dim_fg, p.info_bg, p.extra_bg = r.ink_dim, r.info, r.tertiary
  p.tooltip_bg, p.toast_bg = r.surface_inverse, r.surface_inverse
  p.wash = r.strong and STRONG_WASH or WASH
  return p
end

--- The palettes (grown per seed), `finish` (regrown from an accent) and
--- `palette_key` of a palette maker, `maker(inputs)` to every role.
function M.grown(maker)
  local function key()
    local appearance = require("lib.kit.appearance")
    return tostring(appearance.get("seed")) .. "/" .. tostring(appearance.get("palette_variant"))
  end
  local function grow(variant, accent_bg)
    local appearance = require("lib.kit.appearance")
    local inputs = { seed = appearance.get("seed") ~= "" and appearance.get("seed") or nil,
      variant = appearance.get("palette_variant"), accent = accent_bg }
    for k, v in pairs(INPUT[variant]) do inputs[k] = v end
    return expand(maker(inputs))
  end
  local grown = {}
  local palettes = setmetatable({}, { __index = function(_, variant)
    if not INPUT[variant] then return nil end
    local k = variant .. "|" .. key()
    grown[k] = grown[k] or grow(variant)
    return grown[k]
  end })
  local function finish(p, accent_bg)
    if not accent_bg or p.strong then return end
    for name, v in pairs(grow(p.dark and "dark" or "light", accent_bg)) do p[name] = v end
  end
  return palettes, finish, key
end

M.palettes, M.finish, M.palette_key = M.grown(require("skins.base.palette"))

M.palette_has_roles = true

M.VARIANTS = { "dark", "light", "high_contrast" }

-- GNOME's faces first, then Inter and the system's.
M.font = "Adwaita Sans, Cantarell, Inter, sans-serif"
M.mono = "Adwaita Mono, Source Code Pro, DejaVu Sans Mono, monospace"
M.icon_font = "Material Symbols Rounded"

M.size = { small = 13, smaller = 14, normal = 15, larger = 17, large = 20, extra = 28 }

--- libadwaita's type classes: `size` in px, `weight`, `family`.
M.type = {
  title_1 = { size = 27, weight = 800, family = M.font },
  title_2 = { size = 20, weight = 800, family = M.font },
  title_3 = { size = 20, weight = 700, family = M.font },
  title_4 = { size = 17, weight = 700, family = M.font },
  heading = { size = 15, weight = 700, family = M.font },
  body = { size = 15, weight = 400, family = M.font },
  caption_heading = { size = 12, weight = 700, family = M.font },
  caption = { size = 12, weight = 400, family = M.font },
  monospace = { size = 15, weight = 400, family = M.mono },
  numeric = { size = 15, weight = 400, family = M.font, features = { "tnum" } },
}

M.radius = { small = 6, medium = 9, large = 12, window = 15 }
M.PAD = 12
M.GAP = 12
M.control_height = 34

-- The look's own switches (`tokens.extra`, listed in docs/UI.md).
M.extra = { destructive_tint = false, icon_weight = 400, spinner_ink = "accent_bg", dot_ink = "accent_bg",
  dropdown_beak = false, switcher_plate = false, toggle_hairlines = false, entry_pencil = false,
  undershoot_line = false }

-- Spacing steps and heights (contract.lua, `space`).
M.space = { xxs = 2, xs = 4, s = 6, m = 12, l = 18, xl = 24, control_height = 34, row_height = 50,
  header_height = 47 }

--- A `corner` token (contract.shape): `kind` at no radius, at `radius`'s
--- small, medium and large, and in full.
function M.corners(kind, radius)
  local function at(r) return { kind = kind, radius = r } end
  return { none = at(0), small = at(radius.small), medium = at(radius.medium), large = at(radius.large),
    full = at(9999) }
end

--- A `depth` layer (contract.shape).
function M.depth(offset_y, blur, spread, opacity)
  return { offset_y = offset_y, blur = blur, spread = spread, opacity = opacity }
end

-- Round corners on the radii above, smooth edges, joins that butt, a
-- hairline, and a card's soft shade.
M.shape = {
  window_radius = M.radius.window, dialog_radius = M.radius.window, card_radius = M.radius.large,
  button_radius = M.radius.small, popover_radius = M.radius.large,
  border_opacity = 0.15, dim_opacity = 0.55, focus_ring_width = 2,
  corner = M.corners("round", M.radius), edge = "smooth", edge_grid = 1,
  seam = { profile = "quadratic", blend = 0 }, stroke = { width = 1 },
  depth = { shadow = M.depth(1, 6, 0, 0.14), glow = M.depth(0, 0, 0, 0), inner = M.depth(0, 0, 0, 0) },
}

-- Ease-out cubic over short times, never overshooting.
M.ease = {
  standard = "out_cubic",
  decelerate = { x1 = 0, y1 = 0, x2 = 0.2, y2 = 1 },
  accelerate = { x1 = 0.4, y1 = 0, x2 = 1, y2 = 1 },
}

local DURATION = { small = 150, normal = 250, large = 400, page = 300 }

--- The durations, every one 0 when motion is reduced.
function M.duration(reduced)
  local out = {}
  for k, v in pairs(DURATION) do out[k] = reduced and 0 or v end
  return out
end

--- Critically damped springs, durations and easing, instant when `reduced`.
function M.motion(reduced)
  local function spring(stiffness)
    if reduced then return { duration = 0 } end
    return { kind = "spring", mass = 1, stiffness = stiffness, damping = 2 * math.sqrt(stiffness) }
  end
  local d = M.duration(reduced)
  return {
    spring = spring(1000), spring_snappy = spring(1500), spring_gentle = spring(320),
    duration_short = d.small, duration_normal = d.normal, duration_long = d.large,
    easing = M.ease.standard,
  }
end

return M
