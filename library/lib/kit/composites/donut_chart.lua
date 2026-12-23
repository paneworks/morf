-- A donut chart: `data` (`{ label, value, tone }`) as a ring's arcs, a
-- summary in its middle (`center_value`, `center_label`) and a legend
-- beside it; a figure to a screen reader, each entry's share read out.
--
--     local node = composites.donut_chart { width = 360, height = 176,
--       data = { { label = "Used", value = 60 }, { label = "Free", value = 40 } } }
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local draw = require("lib.kit.draw")
local charts = require("lib.kit.composites.charts")

local M = {}

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 360
  local H = spec.height or 176
  local data = spec.data or {}
  local size = math.min(spec.ring_size or 132, H - 28)
  -- What a legend's name has: the width less the ring, its dot and share.
  local function named() local w = type(W) == "function" and W() or W return math.max(72, w - size - 122) end
  local stroke = spec.thickness or 20

  local total = 0
  for _, d in ipairs(data) do total = total + math.max(0, tonumber(d.value) or 0) end
  total = math.max(1e-6, total)

  local ring_children = { x = 18, y = (H - size) / 2, width = size, height = size }
  local angle = 0
  local legend_rows, summary = { gap = 8 }, {}
  for i, d in ipairs(data) do
    local v = math.max(0, tonumber(d.value) or 0)
    local sweep = (v / total) * 360
    local gap_deg = #data > 1 and 2 or 0
    local a0 = angle + gap_deg / 2
    local a1 = angle + sweep - gap_deg / 2
    angle = angle + sweep
    ring_children[#ring_children + 1] = charts.ring(size, stroke, a0, a1,
      function() return charts.series_color(i, d.tone) end)
    local pct = math.floor((v / total) * 100 + 0.5)
    summary[#summary + 1] = ("%s %d%%"):format(tostring(d.label or ("Item " .. i)), pct)
    legend_rows[#legend_rows + 1] = ui.Row { gap = 8, align = "center",
      draw.surface { width = 10, height = 10,
        size = draw.pill(), fill = function() return charts.series_color(i, d.tone) end },
      tokens.text { text = tostring(d.label or ("Item " .. i)), font_size = 12, font_weight = 500,
        color = tokens.color("window_fg"), width = named, elide = "right" },
      tokens.text { text = ("%d%%"):format(pct), font_size = 12, font_weight = 700,
        color = tokens.color("window_fg", 0.65), width = 38, horizontal_alignment = "right" } }
  end

  ring_children[#ring_children + 1] = ui.Column { anchors = { center_in = true }, gap = 1, align = "center",
    tokens.text { text = spec.center_value or tostring(math.floor(total + 0.5)), font_size = 20, font_weight = 700,
      color = tokens.color("window_fg"), horizontal_alignment = "center" },
    spec.center_label and tokens.text { text = spec.center_label, font_size = 11,
      color = tokens.color("window_fg", 0.6), horizontal_alignment = "center" } or nil }

  return draw.surface {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = W, height = H,
    accessible_role = "figure", accessible_name = spec.accessible_name or spec.center_label or "Chart",
    accessible_description = table.concat(summary, ", "),
    size = "large", fill = tokens.color("card_bg"), border = { width = 1, color = tokens.color("border") },
    ui.Item(ring_children),
    ui.Column { x = size + 34, anchors = { vertical_center = true }, gap = 8,
      table.unpack(legend_rows) },
  }
end

return M
