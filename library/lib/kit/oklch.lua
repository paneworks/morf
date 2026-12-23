-- Palettes around one hue, as CSS's `oklch(from ...)` and `color-mix` build them.
local morf = require("morf")

local M = {}

--- The OKLCH hue of `colour`, in degrees.
function M.hue(colour)
  local t = morf.color(colour):oklch()
  return t.h or t[3] or 0
end

--- The colour at hue `h` with lightness `l` (0..1) and chroma `c`.
function M.at(h, l, c, alpha)
  local colour = morf.color.oklch(l, c, h % 360)
  return alpha and colour:alpha(alpha) or colour
end

--- `over` mixed into `ground` by `amount` in sRGB: `color-mix(in srgb, over amount, ground)`.
function M.mix(ground, over, amount)
  return morf.color(ground):mix(morf.color(over), amount, "srgb")
end

function M.fade(colour, amount) return morf.color(colour):alpha(amount) end

--- High contrast over `roles`.
function M.harden(roles, dark)
  local ink, ground = morf.color(dark and "#ffffff" or "#000000"), morf.color(dark and "#000000" or "#ffffff")
  roles.ink, roles.ink_dim, roles.line, roles.line_strong, roles.focus = ink, ink, ink, ink, ink
  roles.ink_faint = ink:alpha(0.6)
  for _, name in ipairs { "surface", "surface_content", "surface_side", "surface_raised", "surface_float", "surface_top" } do
    roles[name] = ground
  end
  roles.strong = true
  return roles
end

-- Each status on light and on dark; a third is its fill on light, under a
-- dark ink.
local STATUS = { good = { "#176530", "#83d89a" }, warn = { "#815300", "#f1c268", "#eeb02f" }, bad = { "#ac2933", "#ff9298" } }

--- The status roles (`good`, `warn`, `bad`, `info`) on `paper`, `info` the accent's.
function M.statuses(roles, dark, paper, accent, accent_ink)
  for name, pair in pairs(STATUS) do
    local c = morf.color(dark and pair[2] or pair[1])
    local fill = not dark and pair[3] and morf.color(pair[3]) or c
    roles[name], roles[name .. "_text"] = fill, c
    roles[name .. "_ink"] = dark and morf.color(paper) or morf.color(pair[3] and "#241800" or "#ffffff")
  end
  roles.info, roles.info_ink, roles.info_text = accent, accent_ink, accent
  return roles
end

--- The appearance's accent for a halo palette: `inputs.accent`, `inputs.seed`, else hue 210.
function M.accent(inputs)
  return morf.color((inputs and (inputs.accent or inputs.seed)) or "hsl(210 65% 50%)")
end

return M
