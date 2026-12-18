-- Vertical activity / event timeline with semantic status dots, rail lines,
-- timestamps, titles, and descriptions.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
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

return function(spec)
  spec = spec or {}
  local W = spec.width or 420
  local items = spec.items or {}
  local col = { gap = 0, width = W }

  for i, ev in ipairs(items) do
    local tone_key = ev.tone and TONES[ev.tone] or nil
    local is_last = i == #items
    local row_h = ev.description and 60 or 40
    local row_props = { width = W, height = row_h }
    if not is_last then
      row_props[#row_props + 1] = ui.Rect { x = 15, y = 20, width = 2, height = row_h - 14,
        color = tokens.color("border") }
    end
    row_props[#row_props + 1] = ui.Rect { x = 10, y = 10, width = 12, height = 12,
      radius = function()
        local br = tokens.shape("button_radius") or 9
        return br <= 2 and br or 6
      end,
      color = function()
        if tone_key then return tokens.color(tone_key)() end
        return tokens.color("window_fg")():alpha(style.dark() and 0.45 or 0.35)
      end,
      border_width = 2, border_color = tokens.color("card_bg") }
    local top_row = { width = function() return math.max(80, get(W) - 48) end, height = 20,
      widgets.label { x = 0, anchors = { vertical_center = true }, text = tostring(ev.title or ""),
        variant = "heading", width = function() return math.max(60, get(W) - 134) end, elide = "right" } }
    if ev.time then
      top_row[#top_row + 1] = widgets.label { anchors = { right = true, vertical_center = true },
        text = tostring(ev.time), variant = "caption dim" }
    end
    local body_col = { x = 34, y = 6, gap = 2, width = function() return math.max(80, get(W) - 48) end,
      ui.Item(top_row) }
    if ev.description then
      body_col[#body_col + 1] = widgets.label { text = tostring(ev.description), variant = "caption dim",
        width = function() return math.max(80, get(W) - 48) end, elide = "right" }
    end
    row_props[#row_props + 1] = ui.Column(body_col)
    col[#col + 1] = ui.Item(row_props)
  end

  local list = ui.Column { x = 12, y = 10, gap = 0, width = function() return math.max(80, get(W) - 24) end,
    table.unpack(col) }
  return ui.Rect {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W, height = function() return math.max(56, (list.layout_height or 40) + 20) end,
    radius = function() return tokens.shape("card_radius") or 12 end,
    color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
    list,
  }
end
