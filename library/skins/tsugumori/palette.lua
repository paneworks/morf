-- The tsugumori skin's palette (halo's Tsugumori): a primary at the
-- accent's hue, grounds tinted by the accent (light 3.4%, dark 5.4%), lines
-- and marks as the primary's tints.
local morf = require("morf")
local oklch = require("lib.kit.oklch")

local M = {}

local mix, fade, at = oklch.mix, oklch.fade, oklch.at

function M.make(inputs)
  inputs = inputs or {}
  local dark, strong = inputs.dark == true, inputs.strong == true
  local accent = oklch.accent(inputs)
  local h = oklch.hue(accent)
  local function pick(l, d) return morf.color(dark and d or l) end
  local tint = dark and 0.08 or 0.05
  local soft = tint * 0.68
  local primary = dark and at(h, 0.81, 0.093) or at(h, 0.46, 0.11)
  local on_primary = dark and at(h, 0.16, 0.045) or morf.color("#ffffff")
  local fg, mute = pick("#1a1b1f", "#e2e2e6"), pick("#484a52", "#bfc3cc")
  local page = mix(pick("#eff1f4", "#101114"), accent, soft)
  local raised = mix(pick("#ffffff", "#26272a"), accent, soft)
  local panel = mix(pick("#edeff2", "#2d2e31"), accent, tint)
  local dialog = dark and mix(morf.color("#1a1b1f"), accent, soft) or panel
  local r = {
    surface = page, surface_content = raised, surface_side = panel, surface_raised = raised, surface_float = panel,
    surface_top = dialog, surface_inverse = fg,
    ink = fg, ink_dim = mute, ink_faint = fg:alpha(0.38), ink_inverse = page,
    line = fade(primary, 0.14), line_strong = fade(primary, 0.28),
    track = fade(primary, 0.14), knob = dark and fg or raised, focus = primary,
    accent_fill = primary, accent_ink = on_primary, accent_text = primary,
    accent_soft = dark and at(h, 0.39, 0.09) or at(h, 0.9, 0.055),
    accent_soft_ink = dark and at(h, 0.92, 0.05) or at(h, 0.28, 0.075), osd_accent = at(h, 0.81, 0.093),
    shade = dark and morf.color("#000000"):alpha(0.44) or morf.color("rgb(15 20 30)"):alpha(0.16),
    scrim = morf.color("#000000"):alpha(0.45),
    tertiary = at(h + 62, dark and 0.81 or 0.445, 0.1),
    field = panel, header = mix(pick("#f8f9fb", "#202123"), accent, tint), band = page,
    hover = fade(primary, 0.10), mark = fade(primary, 0.5), secondary_soft = mix(panel, primary, 0.18),
    seed = accent, hue = h, dark = dark, strong = strong,
  }
  r.headerbar_bg = r.header
  oklch.statuses(r, dark, page, primary, on_primary)
  if strong then oklch.harden(r, dark) end
  return r
end

setmetatable(M, { __call = function(_, inputs) return M.make(inputs) end })

return M
