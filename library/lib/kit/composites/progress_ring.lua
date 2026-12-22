-- Determinate circular progress ring / gauge (0..1) with crisp vector arc and center label.
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local charts = require("lib.kit.composites.charts")

local read = require("lib.kit.props").read

local TONES = {
  accent = "accent_bg",
  success = "success_bg",
  warning = "warning_bg",
  error = "error_bg",
  destructive = "destructive_bg",
}

local M = {}

function M.make(spec)
  spec = spec or {}
  local S = spec.size or 68
  local stroke = spec.thickness or math.max(4, math.floor(S * 0.11 + 0.5))
  local tone_key = TONES[spec.tone or "accent"] or "accent_bg"

  local function frac()
    return math.max(0, math.min(1, tonumber(read(spec.value) or 0) or 0))
  end

  local function center_text()
    if spec.show_value == false then return "" end
    if spec.label ~= nil then return tostring(read(spec.label)) end
    return ("%d%%"):format(math.floor(frac() * 100 + 0.5))
  end

  return ui.Item {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = S, height = S,
    accessible_role = "progress", accessible_name = spec.accessible_name or "Progress",
    charts.ring(S, stroke, 0, 360,
      function() return tokens.color("window_fg")():alpha(style.dark() and 0.14 or 0.12) end, "round"),
    charts.ring(S, stroke, 0, function() return frac() * 360 end, tokens.color(tone_key), "round"),
    spec.show_value ~= false and tokens.text { anchors = { fill = true },
      text = center_text, color = tokens.color("window_fg"),
      font_size = spec.font_size or math.max(10, math.floor(S * 0.23)),
      font_weight = 700, horizontal_alignment = "center", vertical_alignment = "center" } or nil,
  }
end

return M
