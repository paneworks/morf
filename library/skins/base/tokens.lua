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
  undershoot_line = false, label_weight = 700, plain_initials = false }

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
-- hairline round what stands off its ground and no shadow, round pills,
-- boxed fields and floating action buttons as discs.
M.shape = {
  window_radius = M.radius.window, dialog_radius = M.radius.window, card_radius = M.radius.large,
  button_radius = M.radius.small, popover_radius = M.radius.large,
  border_opacity = 0.15, dim_opacity = 0.55, focus_ring_width = 2,
  corner = M.corners("round", M.radius), edge = "smooth", edge_grid = 1, pill = "round", lift = "outline", field = "box",
  fab = "disc", flat = true,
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

-- The base drawings' own motions by name (`draw.timing`): springs by
-- stiffness and least damping (never under 0.95 of critical), tweens by
-- duration and curve (a countdown's length is its own).
local SPRINGS = { pop = { 520, 26 }, grip = { 520, 24 }, port = { 520, 30 }, drop = { 520, 40 }, knob = { 500, 26 },
  outline = { 420, 22 }, glide = { 420, 30 }, lift = { 380, 22 }, underline = { 380, 30 }, slide = { 380, 40 },
  disclose = { 320, 36 }, sort = { 300, 26 }, charge = { 380, 30 }, mark = { 800, 30 } }
local TWEENS = { row_enter = { 260, "out_cubic" }, row_exit = { 200, "in_cubic" }, turn = { 260, "out_back" },
  flood = { 260, "out_cubic" }, fade = { 260, "in_quad" }, scrollbar = { 260, "out_quad" },
  morph = { 320, "in_out_cubic" }, pour = { 380, "out_cubic" }, neck = { 300, "in_quad" },
  settle = { 400, "in_out_quad" }, drip = { 620, "in_quad" }, merge = { 160 }, key = { 90 }, shake = { 260 },
  page_slide = { 300 }, carousel = { 360 }, carousel_fade = { 260 }, countdown = { 0, "linear" },
  tint = { 150, "out_quad" } }

--- Critically damped springs, durations and easing, and the drawings'
--- named motions; every length 0 when `reduced`, a tween keeping its curve.
function M.motion(reduced)
  local function spring(stiffness)
    if reduced then return { duration = 0 } end
    return { kind = "spring", mass = 1, stiffness = stiffness, damping = 2 * math.sqrt(stiffness) }
  end
  local d = M.duration(reduced)
  local out = {
    spring = spring(1000), spring_snappy = spring(1500), spring_gentle = spring(320),
    duration_short = d.small, duration_normal = d.normal, duration_long = d.large,
    easing = M.ease.standard,
  }
  for name, s in pairs(SPRINGS) do
    out[name] = reduced and { duration = 0 }
      or { kind = "spring", mass = 1, stiffness = s[1], damping = math.max(s[2], 1.9 * math.sqrt(s[1])) }
  end
  for name, t in pairs(TWEENS) do out[name] = { duration = reduced and 0 or t[1], easing = t[2] } end
  return out
end

return M
