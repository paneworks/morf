-- ChillPill's palette: its greys, its white accent and its status colours
-- over the pixel skin's roles; light mirrors the greys.
local morf = require("morf")
local oklch = require("lib.kit.oklch")
local pixel = require("skins.pixel.palette")

local DARK = {
  surface = "#161616", surface_content = "#1c1c1c", surface_side = "#1c1c1c", surface_raised = "#232323",
  surface_float = "#1c1c1c", surface_top = "#1c1c1c", surface_inverse = "#ececec",
  ink = "#ececec", ink_dim = "#8c8c8c", ink_inverse = "#161616",
  line = "#2a2a2a", line_strong = "#3a3a3a", track = "#3a3a3a", knob = "#ececec", focus = "#dcdcdc",
  accent_fill = "#dcdcdc", accent_ink = "#161616", accent_text = "#dcdcdc", accent_soft = "#2c2c2c",
  accent_soft_ink = "#ececec", field = "#232323", header = "#1c1c1c", band = "#1c1c1c", tertiary = "#fbbf24",
  good = "#4ade80", warn = "#f5a524", bad = "#e5484d", info = "#4f7be8",
}

local LIGHT = {
  surface = "#f2f2f2", surface_content = "#ffffff", surface_side = "#ebebeb", surface_raised = "#ffffff",
  surface_float = "#ffffff", surface_top = "#ffffff", surface_inverse = "#161616",
  ink = "#161616", ink_dim = "#5a5a5a", ink_inverse = "#ececec",
  line = "#dcdcdc", line_strong = "#b4b4b4", track = "#d0d0d0", knob = "#ffffff", focus = "#232323",
  accent_fill = "#232323", accent_ink = "#ececec", accent_text = "#232323", accent_soft = "#e2e2e2",
  accent_soft_ink = "#161616", field = "#ffffff", header = "#ffffff", band = "#ebebeb", tertiary = "#92400e",
  good = "#166534", warn = "#92400e", bad = "#c62828", info = "#2f5fd0",
}

return function(inputs)
  inputs = inputs or {}
  local dark = inputs.dark == true
  local r = pixel(inputs)
  for name, hex in pairs(dark and DARK or LIGHT) do r[name] = morf.color(hex) end
  local ink = morf.color(dark and "#161616" or "#ffffff")
  for _, status in ipairs { "good", "warn", "bad", "info" } do
    r[status .. "_ink"], r[status .. "_text"] = ink, r[status]
  end
  r.ink_faint, r.hover, r.headerbar_bg = r.ink:alpha(0.38), r.ink:alpha(0.08), r.header
  if inputs.strong then oklch.harden(r, dark) end
  return r
end
