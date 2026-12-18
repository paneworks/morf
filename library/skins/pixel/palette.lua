-- The pixel skin's palette (halo's Pixel): an ink and a paper at the
-- accent's hue, near-neutral grounds tinted 3 to 9% by the accent, lines
-- as the ink mixed into the raised ground.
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
  local ink = dark and at(h, 0.81, 0.113) or at(h, 0.435, 0.133)
  local paper = dark and at(h, 0.19, 0.042) or morf.color("#ffffff")
  local fg, mute = pick("#171c28", "#edf2ff"), pick("#414c60", "#b7c1d4")
  local page = mix(pick("#eef0f6", "#0e1119"), accent, 0.04)
  local raised = mix(pick("#ffffff", "#1a1f2c"), accent, 0.04)
  local panel = mix(pick("#f5f7fc", "#202736"), accent, 0.08)
  local dialog = dark and mix(morf.color("#131722"), accent, 0.05) or panel
  local select = mix(raised, ink, 0.15)
  local r = {
    surface = page, surface_content = raised, surface_side = panel, surface_raised = raised, surface_float = panel,
    surface_top = dialog, surface_inverse = fg,
    ink = fg, ink_dim = mute, ink_faint = fg:alpha(0.38), ink_inverse = page,
    line = mix(raised, ink, 0.21), line_strong = mix(raised, ink, 0.46),
    track = mix(raised, ink, 0.21), knob = dark and fg or raised, focus = ink,
    accent_fill = ink, accent_ink = paper, accent_text = ink, accent_soft = select, accent_soft_ink = ink,
    shade = morf.color("#000000"):alpha(dark and 0.4 or 0.12), scrim = morf.color("#000000"):alpha(0.45),
    tertiary = at(h + 62, dark and 0.81 or 0.445, 0.1),
    field = mix(pick("#ffffff", "#141a25"), accent, 0.03), header = mix(pick("#ffffff", "#181e2e"), accent, 0.09),
    band = mix(page, raised, 0.7), hover = fade(ink, 0.08), seed = accent, hue = h,
    dark = dark, strong = strong,
  }
  r.headerbar_bg = r.header
  oklch.statuses(r, dark, page, ink, paper)
  if strong then oklch.harden(r, dark) end
  return r
end

setmetatable(M, { __call = function(_, inputs) return M.make(inputs) end })

return M
