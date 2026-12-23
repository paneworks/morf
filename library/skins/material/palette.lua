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
  local page, raised = tone({ 0.978, 0.005 }, { 0.182, 0.008 }), tone({ 0.995, 0.002 }, { 0.222, 0.01 })
  local panel = tone({ 0.957, 0.009 }, { 0.206, 0.009 })
  local high, highest = tone({ 0.941, 0.011 }, { 0.262, 0.013 }), tone({ 0.921, 0.014 }, { 0.3, 0.016 })
  local dialog = dark and high or raised
  local function tertiary(l, c) return at(h + 62, l, c) end
  local r = {
    surface = page, surface_content = raised, surface_side = panel, surface_raised = raised,
    surface_float = dark and high or raised, surface_top = dialog, surface_inverse = fg,
    ink = fg, ink_dim = mute, ink_faint = fg:alpha(0.38), ink_inverse = page,
    line = fade(mute, 0.16), line_strong = fade(mute, 0.32),
    track = highest, knob = dark and fg or raised, focus = primary,
    accent_fill = primary, accent_ink = on_primary, accent_text = primary, inverse_primary = inverse_primary,
    accent_soft = tone({ 0.915, 0.045 }, { 0.36, 0.07 }), accent_soft_ink = tone({ 0.265, 0.082 }, { 0.931, 0.046 }),
    shade = morf.color("#000000"):alpha(dark and 0.32 or 0.14), scrim = morf.color("#000000"):alpha(0.45),
    tertiary = dark and tertiary(0.825, 0.094) or tertiary(0.445, 0.112),
    tertiary_soft = dark and tertiary(0.32, 0.057) or tertiary(0.918, 0.045),
    secondary_soft = tone({ 0.925, 0.02 }, { 0.32, 0.024 }), secondary_soft_ink = tone({ 0.293, 0.046 }, { 0.938, 0.029 }),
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
