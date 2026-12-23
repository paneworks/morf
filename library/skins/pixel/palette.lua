-- The pixel skin's palette: greys with no tint, near white or near black,
-- hairlines a step off them, and the seed's hue for what is chosen.
local morf = require("morf")
local oklch = require("lib.kit.oklch")

local M = {}

local mix, at = oklch.mix, oklch.at

local LIGHT = {
  surface = "#fafafa", surface_content = "#ffffff", surface_side = "#f2f2f2", surface_raised = "#ffffff",
  surface_float = "#ffffff", surface_top = "#ffffff", surface_inverse = "#171717",
  ink = "#171717", ink_dim = "#666666", ink_inverse = "#fafafa",
  line = "#e6e6e6", line_strong = "#cfcfcf", track = "#e4e4e4", knob = "#ffffff",
  field = "#ffffff", header = "#fafafa", band = "#f4f4f4",
  good = "#17753c", warn = "#985b00", bad = "#c8323c",
}
local DARK = {
  surface = "#0c0c0c", surface_content = "#141414", surface_side = "#171717", surface_raised = "#191919",
  surface_float = "#1c1c1c", surface_top = "#212121", surface_inverse = "#ededed",
  ink = "#ededed", ink_dim = "#a0a0a0", ink_inverse = "#0e0e0e",
  line = "#292929", line_strong = "#3d3d3d", track = "#303030", knob = "#ededed",
  field = "#1c1c1c", header = "#0c0c0c", band = "#161616",
  good = "#58c27d", warn = "#e6ac47", bad = "#f47078",
}

function M.make(inputs)
  inputs = inputs or {}
  local dark, strong = inputs.dark == true, inputs.strong == true
  local seed = oklch.accent(inputs)
  local h = oklch.hue(seed)
  local r = {}
  for name, hex in pairs(dark and DARK or LIGHT) do r[name] = morf.color(hex) end
  local paper = morf.color(dark and "#0e0e0e" or "#ffffff")
  local accent = dark and at(h, 0.74, 0.14) or at(h, 0.52, 0.14)
  local text = dark and at(h, 0.8, 0.12) or at(h, 0.46, 0.13)
  r.ink_faint, r.hover = r.ink:alpha(0.4), r.ink:alpha(0.06)
  r.focus, r.accent_fill, r.accent_ink, r.accent_text = accent, accent, paper, text
  r.accent_soft, r.accent_soft_ink = mix(r.surface_raised, accent, dark and 0.2 or 0.1), text
  r.shade = morf.color("#000000"):alpha(dark and 0.5 or 0.08)
  r.scrim = morf.color("#000000"):alpha(dark and 0.6 or 0.35)
  r.tertiary = at(h + 62, dark and 0.78 or 0.52, 0.13)
  r.headerbar_bg = r.header
  r.seed, r.hue, r.dark, r.strong = seed, h, dark, strong
  local good, warn, bad = r.good, r.warn, r.bad
  oklch.statuses(r, dark, paper, accent, paper)
  for name, color in pairs { good = good, warn = warn, bad = bad } do
    r[name], r[name .. "_ink"], r[name .. "_text"] = color, paper, color
  end
  if not dark then r.warn, r.warn_ink = morf.color("#eeb02f"), morf.color("#241800") end
  r.info_text = text
  if strong then oklch.harden(r, dark) end
  return r
end

setmetatable(M, { __call = function(_, inputs) return M.make(inputs) end })

return M
