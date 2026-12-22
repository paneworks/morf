-- What the charts share (lib.kit.composites.bar_chart, donut_chart,
-- progress_ring and sparkline): a series' colour, and an arc.
local ui = require("morf.ui")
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

--- A ring's arc `stroke` thick in a `size` px box, from `a0` to `a1`
--- degrees clockwise from twelve o'clock (values or bindings) in `color`: a
--- stroked path with `cap` ends, or in a skin whose edges are drawn on a
--- grid a field on that grid.
function M.ring(size, stroke, a0, a1, color, cap)
  local function get(v) if type(v) == "function" then return v() end return v end
  local edge = tokens.shape("edge")
  if edge == "pixel" or edge == "grid" then
    local cell = tokens.shape("edge_grid") or 1
    local function sweep() return math.max(0, math.min(360, get(a1) - get(a0))) end
    return ui.Sdf { width = size, height = size, edge = edge, edge_grid = cell, fill_color = color,
      visible = function() return sweep() >= 0.4 end,
      ui.SdfShape { shape = "ring", anchors = { fill = true }, thickness = math.floor(stroke / cell + 0.5) * cell },
      ui.SdfShape { shape = "pie", operation = "intersect", anchors = { fill = true, margins = -size / 2 },
        angle = sweep, rotation = function() return (get(a0) + get(a1)) / 2 end,
        visible = function() return sweep() < 360 end } }
  end
  return ui.Path { width = size, height = size, fill_color = "transparent", stroke_width = stroke,
    stroke_cap = cap or "butt", stroke_color = color,
    d = function() return M.arc(size / 2, size / 2, (size - stroke) / 2 - 1, get(a0), math.min(get(a0) + 359.9, get(a1))) end }
end

return M
