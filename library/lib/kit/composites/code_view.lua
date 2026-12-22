-- Monospace code block viewer with header bar, language badge, line numbers,
-- and a one-click Copy button with temporary copied feedback.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local draw = require("lib.kit.draw")
local style = require("lib.kit.style")

local read = require("lib.kit.props").read

local M = {}

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 480
  local code = tostring(spec.code or "")
  local lines = {}
  for line in (code .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  if #lines > 1 and lines[#lines] == "" then lines[#lines] = nil end
  local copied = morf.signal("kit.code_view.copied." .. tostring(spec), false)

  local LINE_H = 20
  local HEADER_H = 36
  local GUTTER_W = spec.line_numbers == false and 12 or 40
  local BODY_H = math.max(48, #lines * LINE_H + 16)
  local mono = (tokens.type("monospace") or {}).family or "monospace"

  local rows = { x = 0, y = HEADER_H + 8, gap = 0, width = W }
  for i, text in ipairs(lines) do
    local line_props = { width = W, height = LINE_H }
    if spec.line_numbers ~= false then
      line_props[#line_props + 1] = tokens.text { x = 0, width = GUTTER_W - 8, height = LINE_H,
        text = tostring(i), font_family = mono, font_size = 12,
        color = tokens.color("window_fg", 0.42),
        horizontal_alignment = "right", vertical_alignment = "center" }
    end
    line_props[#line_props + 1] = tokens.text { x = GUTTER_W + 4,
      width = function() return math.max(40, read(W) - GUTTER_W - 16) end, height = LINE_H,
      text = text, font_family = mono, font_size = 12,
      color = tokens.color("view_fg"), vertical_alignment = "center", elide = "right" }
    rows[#rows + 1] = ui.Item(line_props)
  end

  local top = draw.corner("large").radius
  local header_props = {
    anchors = { left = true, right = true, top = true }, height = HEADER_H,
    size = "large", radius = { top, top, 0, 0 },
    fill = function() return tokens.color("window_fg")():alpha(style.dark() and 0.05 or 0.04) end,
    tokens.text { x = 14, anchors = { vertical_center = true }, text = spec.title or spec.language or "Code",
      font_size = 12, font_weight = 700, color = tokens.color("window_fg", 0.78) },
  }
  if spec.language and spec.title then
    header_props[#header_props + 1] = draw.surface { x = 110, anchors = { vertical_center = true },
      width = math.max(44, #spec.language * 7 + 14), height = 20,
      size = "small", fill = function() return tokens.color("accent_bg")():alpha(0.16) end,
      tokens.text { anchors = { fill = true }, text = spec.language, font_size = 11, font_weight = 600,
        color = tokens.color("accent"), horizontal_alignment = "center", vertical_alignment = "center" } }
  end
  header_props[#header_props + 1] = widgets.button {
    id = spec.id and (spec.id .. "-copy") or nil,
    anchors = { right = true, right_margin = 6, vertical_center = true },
    variant = "flat", height = 26,
    icon = function() return copied:get() and "check" or "content_copy" end,
    label = function() return copied:get() and "Copied" or "Copy" end,
    on_clicked = function()
      if morf.clipboard and morf.clipboard.set then pcall(morf.clipboard.set, code) end
      copied:set(true)
      if spec.on_copied then spec.on_copied(code) end
      morf.time.timer(1600, function() copied:set(false) end, false)
    end,
  }
  header_props[#header_props + 1] = ui.Rect { anchors = { left = true, right = true, bottom = true }, height = tokens.hairline(),
    color = tokens.color("border") }

  return draw.surface {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W, height = HEADER_H + BODY_H, clip = true,
    size = "large", fill = tokens.color("view_bg"),
    border = { width = 1, color = tokens.color("border") },
    draw.surface(header_props),
    ui.Column(rows),
  }
end

return M
