-- What the charts share (lib.kit.composites.bar_chart, donut_chart and
-- sparkline): a series' colour, and an arc's path.
local tokens = require("lib.kit.tokens")

local M = {}

local PALETTE_KEYS = { "accent_bg", "success_bg", "warning_bg", "error_bg" }

--- The colour of series `i`, or of its `tone` ("accent", or a status's name).
function M.series_color(i, tone)
  if tone == "accent" or tone == "success" or tone == "warning" or tone == "error" or tone == "destructive" then
    return tokens.color(tone .. "_bg")()
  end
  if tone == "info" then return tokens.role("info")() end
  local k = PALETTE_KEYS[((i - 1) % #PALETTE_KEYS) + 1]
  return tokens.color(k)()
end

--- An arc's path round (cx, cy) at radius `r`, from `a0` to `a1` degrees
--- clockwise from twelve o'clock; "" for one too short to draw.
function M.arc(cx, cy, r, a0, a1)
  local sweep = a1 - a0
  if sweep < 0.4 then return "" end
  local function pt(deg)
    local a = math.rad(deg)
    return cx + r * math.sin(a), cy - r * math.cos(a)
  end
  local x0, y0 = pt(a0)
  local parts = { ("M%.2f %.2f"):format(x0, y0) }
  local steps = math.max(1, math.ceil(sweep / 85))
  for k = 1, steps do
    local ex, ey = pt(a0 + sweep * k / steps)
    parts[#parts + 1] = ("A%.2f %.2f 0 0 1 %.2f %.2f"):format(r, r, ex, ey)
  end
  return table.concat(parts, " ")
end

return M
