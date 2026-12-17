-- The default kit's tokens -- the base skin's: a palette grown from one
-- seed colour (skins.base.palette) in light, dark and high contrast, and
-- the type, shape and motion the skins read. Nothing here draws.
--
-- A palette holds every colour role, libadwaita's named colours (each the
-- role the windows vocabulary maps it onto) and a few of the look's own:
-- `dim_fg` secondary text, `info_bg`, `extra_bg` (the canvas's tones
-- besides the status ones), `track` an empty trough, `knob` a switch's
-- or slider's knob, `focus` the keyboard's ring, `tooltip_bg` and
-- `toast_bg` the inverse ground, `wash` the alpha of the ink for each
-- state layer, `strong` high contrast, `dark` a dark one.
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
  for name, role in pairs(WINDOWS) do p[name] = r[role] end
  p.dim_fg, p.info_bg, p.extra_bg = r.ink_dim, r.info, r.tertiary
  p.tooltip_bg, p.toast_bg = r.surface_inverse, r.surface_inverse
  p.wash = r.strong and STRONG_WASH or WASH
  return p
end

-- Grown when first asked for, from the appearance's seed and variant.
local function grow(variant, accent_bg)
  local appearance = require("lib.kit.appearance")
  local inputs = { seed = appearance.get("seed") ~= "" and appearance.get("seed") or nil,
    variant = appearance.get("palette_variant"), accent = accent_bg }
  for k, v in pairs(INPUT[variant]) do inputs[k] = v end
  return expand(require("skins.base.palette")(inputs))
end

M.palettes = setmetatable({}, { __index = function(t, variant)
  if not INPUT[variant] then return nil end
  local p = grow(variant)
  rawset(t, variant, p)
  return p
end })

--- With an accent asked for, its roles grown from it; high contrast keeps its own.
function M.finish(p, accent_bg)
  if not accent_bg or p.strong then return end
  local grown = grow(p.dark and "dark" or "light", accent_bg)
  for name, v in pairs(grown) do p[name] = v end
end

-- The palettes hold every role under its own name.
M.palette_has_roles = true

M.VARIANTS = { "dark", "light", "high_contrast" }

-- -------------------------------------------------------------------- type --

-- Adwaita Sans is GNOME's face since 48; Cantarell before it; Inter and the
-- system sans where neither is installed.
M.font = "Adwaita Sans, Cantarell, Inter, sans-serif"
M.mono = "Adwaita Mono, Source Code Pro, DejaVu Sans Mono, monospace"
-- Symbolic icons by name, from the icon face the shared widgets name them in.
M.icon_font = "Material Symbols Rounded"

-- In pixels: libadwaita's 11 pt body lands near 15 px.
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

-- ------------------------------------------------------------------- sizes --

M.radius = { small = 6, medium = 9, large = 12, window = 15 }
M.PAD = 12
M.GAP = 12
M.control_height = 34

-- The look's own choices (`theme.extra`, `tokens.extra`), each left out
-- meaning Adwaita's: a destructive button tinted rather than filled, the
-- icon face's weight, the ink of the spinner and a carousel's current dot,
-- a beak on a drop-down, the view switcher's plate height (false: the
-- row's), hairlines between linked toggles, an entry row's pencil, a
-- hairline along an undershoot.
M.extra = { destructive_tint = false, icon_weight = 400, spinner_ink = "accent_bg", dot_ink = "accent_bg",
  dropdown_beak = false, switcher_plate = false, toggle_hairlines = false, entry_pencil = false,
  undershoot_line = false }

-- Spacing steps and heights (contract.lua, `space`).
M.space = { xxs = 2, xs = 4, s = 6, m = 12, l = 18, xl = 24, control_height = 34, row_height = 50,
  header_height = 47 }

M.shape = {
  window_radius = M.radius.window, dialog_radius = M.radius.window, card_radius = M.radius.large,
  button_radius = M.radius.small, popover_radius = M.radius.large,
  border_opacity = 0.15, dim_opacity = 0.55, focus_ring_width = 2,
}

-- ------------------------------------------------------------------ motion --

-- libadwaita moves on ease-out cubic over short times, never overshooting.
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

--- The motion tokens: libadwaita's springs (critically damped: nothing
--- overshoots), its durations and its easing, all instant when `reduced`.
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
