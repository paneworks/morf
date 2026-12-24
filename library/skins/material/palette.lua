-- The material skin's palette (halo's Material You): one hue, every
-- surface and ink its own OKLCH lightness and chroma, a tertiary 62
-- degrees on.
local morf = require("morf")
local oklch = require("lib.kit.oklch")

local M = {}

local fade, at = oklch.fade, oklch.at

function M.make(inputs)
  inputs = inputs or {}
  local dark, strong = inputs.dark == true, inputs.strong == true
  local accent = oklch.accent(inputs)
  local h = oklch.hue(accent)
  local function tone(light, night) return dark and at(h, night[1], night[2]) or at(h, light[1], light[2]) end
  local primary = tone({ 0.465, 0.132 }, { 0.825, 0.106 })
  local inverse_primary = tone({ 0.825, 0.106 }, { 0.465, 0.132 })
  local on_primary = dark and at(h, 0.238, 0.069) or morf.color("#ffffff")
  local fg, mute = tone({ 0.211, 0.013 }, { 0.937, 0.011 }), tone({ 0.42, 0.028 }, { 0.78, 0.023 })
  local page, raised = tone({ 0.949, 0.014 }, { 0.207, 0.016 }), tone({ 0.991, 0.004 }, { 0.265, 0.021 })
  local panel = tone({ 0.923, 0.022 }, { 0.304, 0.026 })
  local high, highest = tone({ 0.901, 0.024 }, { 0.341, 0.029 }), tone({ 0.866, 0.028 }, { 0.381, 0.035 })
  local dialog = dark and at(h, 0.225, 0.018) or high
  local function tertiary(l, c) return at(h + 62, l, c) end
  local r = {
    surface = page, surface_content = raised, surface_side = panel, surface_raised = raised,
    surface_float = dark and high or raised, surface_top = dialog, surface_inverse = fg,
    ink = fg, ink_dim = mute, ink_faint = fg:alpha(0.38), ink_inverse = page,
    line = fade(mute, 0.10), line_strong = fade(mute, 0.21),
    track = highest, knob = dark and fg or raised, focus = primary,
    accent_fill = primary, accent_ink = on_primary, accent_text = primary, inverse_primary = inverse_primary,
    accent_soft = tone({ 0.893, 0.066 }, { 0.39, 0.089 }), accent_soft_ink = tone({ 0.265, 0.082 }, { 0.931, 0.046 }),
    shade = morf.color("#000000"):alpha(dark and 0.32 or 0.14), scrim = morf.color("#000000"):alpha(0.45),
    tertiary = dark and tertiary(0.825, 0.094) or tertiary(0.445, 0.112),
    tertiary_soft = dark and tertiary(0.32, 0.057) or tertiary(0.918, 0.045),
    secondary_soft = tone({ 0.879, 0.036 }, { 0.387, 0.042 }), secondary_soft_ink = tone({ 0.293, 0.046 }, { 0.938, 0.029 }),
    field = highest, header = panel, band = page, highest = highest, hover = fade(primary, 0.10),
    seed = accent, hue = h, dark = dark, strong = strong,
  }
  r.headerbar_bg = r.header
  oklch.statuses(r, dark, page, primary, on_primary)
  if strong then oklch.harden(r, dark) end
  return r
end

setmetatable(M, { __call = function(_, inputs) return M.make(inputs) end })

return M
