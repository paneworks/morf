-- Determinate circular progress ring / gauge (0..1) with crisp vector arc and center label.
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

local TONES = {
  accent = "accent_bg",
  success = "success_bg",
  warning = "warning_bg",
  error = "error_bg",
  destructive = "destructive_bg",
}

local function arc_d(cx, cy, r, sweep_deg)
  local deg = math.max(0, math.min(359.9, sweep_deg))
  if deg < 0.5 then return "" end
  local function at(a_deg)
    local a = math.rad(a_deg)
    return cx + r * math.sin(a), cy - r * math.cos(a)
  end
  local x0, y0 = at(0)
  local parts = { ("M%.2f %.2f"):format(x0, y0) }
  local segs = math.max(1, math.ceil(deg / 90))
  for i = 1, segs do
    local ex, ey = at(deg * i / segs)
    parts[#parts + 1] = ("A%.2f %.2f 0 0 1 %.2f %.2f"):format(r, r, ex, ey)
  end
  return table.concat(parts, " ")
end

return function(spec)
  spec = spec or {}
  local S = spec.size or 68
  local stroke = spec.thickness or math.max(4, math.floor(S * 0.11 + 0.5))
  local cx, cy = S / 2, S / 2
  local r = (S - stroke) / 2 - 1
  local tone_key = TONES[spec.tone or "accent"] or "accent_bg"

  local function frac()
    return math.max(0, math.min(1, tonumber(get(spec.value) or 0) or 0))
  end

  local function center_text()
    if spec.show_value == false then return "" end
    if spec.label ~= nil then return tostring(get(spec.label)) end
    return ("%d%%"):format(math.floor(frac() * 100 + 0.5))
  end

  local full_ring = arc_d(cx, cy, r, 359.9)
  return ui.Item {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = S, height = S,
    accessible_role = "progress", accessible_name = spec.accessible_name or "Progress",
    ui.Path { width = S, height = S, fill_color = "transparent",
      stroke_width = stroke, stroke_cap = "round",
      stroke_color = function()
        return tokens.color("window_fg")():alpha(style.dark() and 0.14 or 0.12)
      end,
      d = full_ring },
    ui.Path { width = S, height = S, fill_color = "transparent",
      stroke_width = stroke, stroke_cap = "round",
      stroke_color = tokens.color(tone_key),
      d = function() return arc_d(cx, cy, r, frac() * 359.9) end },
    spec.show_value ~= false and ui.Text { anchors = { fill = true },
      text = center_text, color = tokens.color("window_fg"),
      font_size = spec.font_size or math.max(10, math.floor(S * 0.23)),
      font_weight = 700, horizontal_alignment = "center", vertical_alignment = "center" } or nil,
  }
end
