-- The base skin's palette: every colour role (lib.kit.contract, `roles`)
-- grown from one seed colour as a Material 3 scheme (lib.theme.material),
-- light or dark, and in high contrast with full-strength ink, solid lines
-- and plain grounds.
--
--     local palette = require("skins.base.palette")
--     local roles = palette { dark = true, seed = "#8a5cf6" }
--     roles.surface  roles.ink  roles.accent_fill   -- morf colours
--
-- Inputs: `dark`, `strong` (high contrast), `seed` (a colour; left out,
-- `DEFAULT_SEED`), `variant` (how the scheme grows, "tonal_spot"),
-- `accent` (a colour the accent roles take in place of the seed's).
local morf = require("morf")
local material = require("lib.theme.material")

local M = {}

M.DEFAULT_SEED = "#4a7fb5"

-- The status hues, in HCT degrees, and their chroma.
local STATUS = { good = 145, warn = 80, info = 250 }
local STATUS_CHROMA = 48

local function scheme(seed, variant, dark)
  return material.scheme(seed, { variant = variant or "tonal_spot", mode = dark and "dark" or "light" })
end

-- A status as a fill, the ink on it, and as text on the window's ground.
local function status(roles, name, dark)
  local hue = STATUS[name]
  roles[name] = morf.color.hct(hue, STATUS_CHROMA, dark and 80 or 40)
  roles[name .. "_ink"] = morf.color.hct(hue, STATUS_CHROMA * 0.25, dark and 20 or 100)
  roles[name .. "_text"] = morf.color.hct(hue, STATUS_CHROMA, dark and 80 or 35)
end

function M.make(inputs)
  inputs = inputs or {}
  local dark, strong = inputs.dark == true, inputs.strong == true
  local s = scheme(inputs.seed or M.DEFAULT_SEED, inputs.variant, dark)
  local a = inputs.accent and scheme(inputs.accent, inputs.variant, dark) or s
  local r = {
    surface = s.surface, surface_content = s.surfaceContainerLowest, surface_side = s.surfaceContainer,
    surface_raised = s.surfaceContainerLow, surface_float = s.surfaceContainer, surface_top = s.surfaceContainerHigh,
    surface_inverse = s.inverseSurface,
    ink = s.onSurface, ink_dim = s.onSurfaceVariant, ink_faint = s.onSurface:alpha(0.38),
    ink_inverse = s.inverseOnSurface,
    line = s.outlineVariant, line_strong = s.outline,
    track = s.surfaceContainerHighest, knob = dark and s.onSurface or s.surfaceContainerLowest, focus = a.primary,
    accent_fill = a.primary, accent_ink = a.onPrimary, accent_text = a.primary,
    accent_soft = a.primaryContainer, accent_soft_ink = a.onPrimaryContainer,
    bad = s.error, bad_ink = s.onError, bad_text = s.error,
    shade = s.shadow:alpha(dark and 0.4 or 0.12), scrim = s.scrim:alpha(0.32),
    tertiary = s.tertiary, dark = dark, strong = strong,
  }
  for name in pairs(STATUS) do status(r, name, dark) end
  if strong then
    -- High contrast: ink at full strength, lines as strong as ink, plain grounds.
    local ink, ground = morf.color(dark and "#ffffff" or "#000000"), morf.color(dark and "#000000" or "#ffffff")
    r.ink, r.ink_dim, r.line, r.line_strong, r.focus = ink, ink, ink, ink, ink
    r.ink_faint = ink:alpha(0.6)
    for _, name in ipairs { "surface", "surface_content", "surface_side", "surface_raised", "surface_float" } do
      r[name] = ground
    end
  end
  return r
end

setmetatable(M, { __call = function(_, inputs) return M.make(inputs) end })

return M
