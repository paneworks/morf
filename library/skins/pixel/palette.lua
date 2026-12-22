-- The pixel skin's palette: clean greys with no tint to speak of, lines close
-- to the ink, and one vivid accent, the seed's hue at full strength.
local morf = require("morf")
local oklch = require("lib.kit.oklch")

local M = {}

local mix, at = oklch.mix, oklch.at

local STATUS = { good = { "#137030", "#4cc764" }, warn = { "#9a5b00", "#eab038" }, bad = { "#cf2338", "#ff6b70" } }

function M.make(inputs)
  inputs = inputs or {}
  local dark, strong = inputs.dark == true, inputs.strong == true
  local seed = oklch.accent(inputs)
  local h = oklch.hue(seed)
  local function pick(l, d) return morf.color(dark and d or l) end
  local accent = dark and at(h, 0.74, 0.15) or at(h, 0.52, 0.21)
  local paper = pick("#ffffff", "#0c0c10")
  local fg, mute = pick("#17171c", "#f4f4f7"), pick("#5a5a66", "#a9a9b8")
  local page, raised, side = pick("#ececf0", "#19191f"), pick("#ffffff", "#2a2a33"), pick("#dfdfe5", "#212128")
  local text = dark and at(h, 0.82, 0.12) or at(h, 0.47, 0.2)
  local r = {
    surface = page, surface_content = pick("#ffffff", "#121217"), surface_side = side, surface_raised = raised,
    surface_float = raised, surface_top = pick("#f6f6f8", "#23232b"), surface_inverse = fg,
    ink = fg, ink_dim = mute, ink_faint = fg:alpha(0.4), ink_inverse = page,
    line = pick("#b7b7c2", "#454553"), line_strong = pick("#17171c", "#7b7b8d"),
    track = pick("#cfcfd8", "#3a3a46"), knob = pick("#ffffff", "#f4f4f7"), focus = accent,
    accent_fill = accent, accent_ink = paper, accent_text = text,
    accent_soft = mix(raised, accent, dark and 0.26 or 0.14), accent_soft_ink = text,
    shade = morf.color("#000000"):alpha(dark and 0.5 or 0.2), scrim = morf.color("#000000"):alpha(0.5),
    tertiary = at(h + 62, dark and 0.8 or 0.5, 0.14),
    field = pick("#ffffff", "#121217"), header = pick("#ffffff", "#23232b"),
    band = mix(page, raised, 0.7), hover = fg:alpha(0.08), seed = seed, hue = h, dark = dark, strong = strong,
  }
  r.headerbar_bg = r.header
  oklch.statuses(r, dark, paper, accent, paper)
  for name, pair in pairs(STATUS) do
    local c = morf.color(dark and pair[2] or pair[1])
    r[name], r[name .. "_ink"], r[name .. "_text"] = c, paper, c
  end
  r.info_text = text
  if strong then oklch.harden(r, dark) end
  return r
end

setmetatable(M, { __call = function(_, inputs) return M.make(inputs) end })

return M
