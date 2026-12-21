-- A sparkline: `values` (a list, or a binding of one) as a line with a
-- soft fill under it and a dot at its end, `tone` its colour; an image
-- to a screen reader, read as where it starts and ends.
--
--     local node = composites.sparkline { width = 140, height = 40, values = { 1, 3, 2, 5 } }
local ui = require("morf.ui")
local style = require("lib.kit.style")
local draw = require("lib.kit.draw")
local charts = require("lib.kit.composites.charts")
local read = require("lib.kit.props").read

local M = {}

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 140
  local H = spec.height or 40
  local values = spec.values or {}
  local tone = spec.tone or "accent"

  local function paths()
    local vals = read(values) or {}
    local n = #vals
    if n < 2 then return "", "", 0, 0 end
    local lo, hi = vals[1], vals[1]
    for i = 2, n do
      if vals[i] < lo then lo = vals[i] end
      if vals[i] > hi then hi = vals[i] end
    end
    local span = math.max(1e-6, hi - lo)
    local w, h = read(W), read(H)
    local pad = 5
    local line, lx, ly = {}, 0, 0
    for i = 1, n do
      local px = pad + (w - pad * 2) * (i - 1) / (n - 1)
      local py = pad + (h - pad * 2) * (1 - (vals[i] - lo) / span)
      line[i] = ("%s%.1f %.1f"):format(i == 1 and "M" or "L", px, py)
      lx, ly = px, py
    end
    local line_d = table.concat(line, " ")
    local area_d = line_d .. (" L%.1f %.1f L%.1f %.1f Z"):format(lx, h - 2, pad, h - 2)
    return line_d, area_d, lx, ly
  end

  return ui.Item {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = W, height = H,
    accessible_role = "image", accessible_name = spec.accessible_name or "Trend",
    accessible_description = function()
      local vals = read(values) or {}
      return #vals > 0 and ("%g to %g"):format(vals[1], vals[#vals]) or ""
    end,
    ui.Path { anchors = { fill = true },
      d = function() local _, a = paths() return a end,
      fill_color = function() return charts.series_color(1, tone):alpha(style.dark() and 0.18 or 0.14) end },
    ui.Path { anchors = { fill = true },
      d = function() local l = paths() return l end,
      fill_color = "transparent", stroke_width = 2, stroke_cap = "round", stroke_join = "round",
      stroke_color = function() return charts.series_color(1, tone) end },
    draw.surface {
      width = 7, height = 7, size = draw.pill(),
      x = function() local _, _, lx = paths() return lx - 3.5 end,
      y = function() local _, _, _, ly = paths() return ly - 3.5 end,
      fill = function() return charts.series_color(1, tone) end,
    },
  }
end

return M
