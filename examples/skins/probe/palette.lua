-- The probe's palette: the same roles whatever the seed, over base's
-- palette for the names it derives.
local morf = require("morf")

local LIGHT = {
  surface = "#f4f1e8", surface_content = "#fbf9f3", surface_side = "#ece8dc", surface_raised = "#fbf9f3",
  surface_float = "#ffffff", surface_top = "#ffffff", surface_inverse = "#1d1b16",
  ink = "#1d1b16", ink_dim = "#5a5548", ink_inverse = "#f4f1e8",
  line = "#c9c3b2", line_strong = "#8a8473", track = "#d8d2c1", knob = "#1d1b16", focus = "#b4530a",
  accent_fill = "#b4530a", accent_ink = "#ffffff", accent_text = "#9a4508", accent_soft = "#f1dcc6",
  accent_soft_ink = "#5a2a05",
  good = "#2f6b2f", good_ink = "#ffffff", good_text = "#2f6b2f", warn = "#8a5a00", warn_ink = "#ffffff",
  warn_text = "#8a5a00", bad = "#a3201b", bad_ink = "#ffffff", bad_text = "#a3201b", info = "#1f5a8a",
  info_ink = "#ffffff", info_text = "#1f5a8a",
}
local DARK = {
  surface = "#14130f", surface_content = "#1b1a15", surface_side = "#1f1d18", surface_raised = "#24221c",
  surface_float = "#2a2721", surface_top = "#2a2721", surface_inverse = "#ece6d6",
  ink = "#ece6d6", ink_dim = "#a39d8c", ink_inverse = "#14130f",
  line = "#3a372f", line_strong = "#5c584c", track = "#3a372f", knob = "#ece6d6", focus = "#ff9a3c",
  accent_fill = "#ff9a3c", accent_ink = "#14130f", accent_text = "#ffb36b", accent_soft = "#3a2a1a",
  accent_soft_ink = "#ffcf9e",
  good = "#7ccf7c", good_ink = "#0d1a0d", good_text = "#7ccf7c", warn = "#e6b450", warn_ink = "#1a1405",
  warn_text = "#e6b450", bad = "#ff7a70", bad_ink = "#1a0605", bad_text = "#ff7a70", info = "#7ab8ff",
  info_ink = "#05101a", info_text = "#7ab8ff",
}
local STRONG = { ink = "#000000", ink_dim = "#33302a", line = "#5c584c", line_strong = "#000000" }

local M = {}

function M.make(inputs)
  inputs = inputs or {}
  local r = require("skins.base.palette")(inputs)
  local fixed = inputs.dark and DARK or LIGHT
  for name, hex in pairs(fixed) do r[name] = morf.color(hex) end
  if inputs.strong then
    for name, hex in pairs(STRONG) do r[name] = morf.color(hex) end
  end
  r.ink_faint = r.ink:alpha(0.4)
  r.shade = morf.color("#000000"):alpha(inputs.dark and 0.4 or 0.15)
  r.scrim = morf.color("#000000"):alpha(0.5)
  return r
end

setmetatable(M, { __call = function(_, inputs) return M.make(inputs) end })

return M
