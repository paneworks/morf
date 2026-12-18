-- Data visualization composites: bar_chart, donut_chart, and sparkline.
local morf = require("morf")
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local M = {}
local function get(v) if type(v) == "function" then return v() end return v end

local PALETTE_KEYS = { "accent_bg", "success_bg", "warning_bg", "error_bg" }
local function series_color(i, tone)
  if tone == "accent" or tone == "success" or tone == "warning" or tone == "error" or tone == "destructive" then
    return tokens.color(tone .. "_bg")()
  end
  if tone == "info" then return tokens.role("info")() end
  local k = PALETTE_KEYS[((i - 1) % #PALETTE_KEYS) + 1]
  return tokens.color(k)()
end

local function arc_segment(cx, cy, r, a0, a1)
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

--- Vertical bar chart with grid lines, hover readout, and category labels.
function M.bar_chart(spec)
  spec = spec or {}
  local W = spec.width or 420
  local H = spec.height or 200
  local data = spec.data or {}
  local hovered = morf.signal("kit.barchart.hov." .. tostring(spec), 0)
  local PAD_L, PAD_R, PAD_T, PAD_B = 38, 12, 24, 28

  local max_v = spec.max_value
  if not max_v then
    max_v = 1
    for _, d in ipairs(data) do max_v = math.max(max_v, tonumber(d.value) or 0) end
    max_v = math.ceil(max_v / 10) * 10
  end

  local plot_h = H - PAD_T - PAD_B
  local function plot_w() return math.max(40, get(W) - PAD_L - PAD_R) end
  local n = math.max(1, #data)

  local children = {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W, height = H,
    radius = function() return tokens.shape("card_radius") or 12 end,
    color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
  }

  for g = 0, 3 do
    local frac = g / 3
    local gy = PAD_T + plot_h * (1 - frac)
    children[#children + 1] = ui.Rect { x = PAD_L, y = gy, width = plot_w, height = 1,
      color = function() return tokens.color("window_fg")():alpha(style.dark() and 0.10 or 0.08) end }
    children[#children + 1] = ui.Text { x = 4, y = gy - 8, width = PAD_L - 8, height = 16,
      text = tostring(math.floor(max_v * frac + 0.5)), font_size = 10,
      color = tokens.color("window_fg", 0.5), horizontal_alignment = "right", vertical_alignment = "center" }
  end

  for i, item in ipairs(data) do
    local val = tonumber(item.value) or 0
    local bh = math.max(2, plot_h * math.min(1, val / math.max(1e-6, max_v)))
    local function slot_w() return plot_w() / n end
    local function bw() return math.max(10, math.min(44, slot_w() * 0.56)) end
    local function bx() return PAD_L + (i - 0.5) * slot_w() - bw() / 2 end
    local by = PAD_T + plot_h - bh
    children[#children + 1] = ui.MouseArea {
      x = function() return PAD_L + (i - 1) * slot_w() end, y = PAD_T,
      width = slot_w, height = plot_h + PAD_B, cursor = "pointer",
      on_entered = function() hovered:set(i) end,
      on_exited = function() if hovered:get() == i then hovered:set(0) end end,
      on_clicked = function() if spec.on_selected then spec.on_selected(i, item) end end,
    }
    children[#children + 1] = ui.Rect {
      x = bx, y = by, width = bw, height = bh,
      radius = function() return math.min(tokens.shape("button_radius") or 6, 6) end,
      color = function()
        local c = series_color(i, item.tone or spec.tone)
        return hovered:get() == i and c or c:alpha(0.86)
      end,
    }
    children[#children + 1] = ui.Text {
      x = function() return PAD_L + (i - 1) * slot_w() end, y = PAD_T + plot_h + 6,
      width = slot_w, height = 18, text = tostring(item.label or i),
      font_size = 11, color = tokens.color("window_fg", 0.72),
      horizontal_alignment = "center", vertical_alignment = "center", elide = "right",
    }
    children[#children + 1] = ui.Text {
      x = function() return PAD_L + (i - 1) * slot_w() end, y = math.max(4, by - 18),
      width = slot_w, height = 16,
      text = ("%g%s"):format(val, spec.unit or ""), font_size = 11, font_weight = 700,
      color = tokens.color("window_fg"),
      visible = function() return hovered:get() == i or spec.show_values == true end,
      horizontal_alignment = "center", vertical_alignment = "center",
    }
  end

  return ui.Rect(children)
end

--- Donut / ring chart with center summary and right-hand legend.
function M.donut_chart(spec)
  spec = spec or {}
  local W = spec.width or 360
  local H = spec.height or 176
  local data = spec.data or {}
  local size = math.min(spec.ring_size or 132, H - 28)
  local stroke = spec.thickness or 20
  local cx, cy = size / 2, size / 2
  local r = (size - stroke) / 2 - 2

  local total = 0
  for _, d in ipairs(data) do total = total + math.max(0, tonumber(d.value) or 0) end
  total = math.max(1e-6, total)

  local ring_children = { x = 18, y = (H - size) / 2, width = size, height = size }
  local angle = 0
  local legend_rows = { gap = 8 }
  for i, d in ipairs(data) do
    local v = math.max(0, tonumber(d.value) or 0)
    local sweep = (v / total) * 360
    local gap_deg = #data > 1 and 2 or 0
    local a0 = angle + gap_deg / 2
    local a1 = angle + sweep - gap_deg / 2
    angle = angle + sweep
    local d_path = arc_segment(cx, cy, r, a0, a1)
    ring_children[#ring_children + 1] = ui.Path {
      width = size, height = size, fill_color = "transparent",
      stroke_width = stroke, stroke_cap = "butt",
      stroke_color = function() return series_color(i, d.tone) end,
      d = d_path,
    }
    local pct = math.floor((v / total) * 100 + 0.5)
    legend_rows[#legend_rows + 1] = ui.Row { gap = 8, align = "center",
      ui.Rect { width = 10, height = 10,
        radius = function() return math.min(tokens.shape("button_radius") or 5, 5) end,
        color = function() return series_color(i, d.tone) end },
      ui.Text { text = tostring(d.label or ("Item " .. i)), font_size = 12, font_weight = 500,
        color = tokens.color("window_fg"), width = 104, elide = "right" },
      ui.Text { text = ("%d%%"):format(pct), font_size = 12, font_weight = 700,
        color = tokens.color("window_fg", 0.65), width = 38, horizontal_alignment = "right" } }
  end

  ring_children[#ring_children + 1] = ui.Column { anchors = { center_in = true }, gap = 1, align = "center",
    ui.Text { text = spec.center_value or tostring(math.floor(total + 0.5)), font_size = 20, font_weight = 700,
      color = tokens.color("window_fg"), horizontal_alignment = "center" },
    spec.center_label and ui.Text { text = spec.center_label, font_size = 11,
      color = tokens.color("window_fg", 0.6), horizontal_alignment = "center" } or nil }

  return ui.Rect {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W, height = H,
    radius = function() return tokens.shape("card_radius") or 12 end,
    color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
    ui.Item(ring_children),
    ui.Column { x = size + 34, anchors = { vertical_center = true }, gap = 8,
      table.unpack(legend_rows) },
  }
end

--- Compact inline sparkline with soft area fill and end-point dot.
function M.sparkline(spec)
  spec = spec or {}
  local W = spec.width or 140
  local H = spec.height or 40
  local values = spec.values or {}
  local tone = spec.tone or "accent"

  local function paths()
    local vals = get(values) or {}
    local n = #vals
    if n < 2 then return "", "", 0, 0 end
    local lo, hi = vals[1], vals[1]
    for i = 2, n do
      if vals[i] < lo then lo = vals[i] end
      if vals[i] > hi then hi = vals[i] end
    end
    local span = math.max(1e-6, hi - lo)
    local w, h = get(W), get(H)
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
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W, height = H,
    ui.Path { anchors = { fill = true },
      d = function() local _, a = paths() return a end,
      fill_color = function() return series_color(1, tone):alpha(style.dark() and 0.18 or 0.14) end },
    ui.Path { anchors = { fill = true },
      d = function() local l = paths() return l end,
      fill_color = "transparent", stroke_width = 2, stroke_cap = "round", stroke_join = "round",
      stroke_color = function() return series_color(1, tone) end },
    ui.Rect {
      width = 7, height = 7, radius = 3.5,
      x = function() local _, _, lx = paths() return lx - 3.5 end,
      y = function() local _, _, _, ly = paths() return ly - 3.5 end,
      color = function() return series_color(1, tone) end,
    },
  }
end

return M
