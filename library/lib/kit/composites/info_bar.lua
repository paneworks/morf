-- Contextual inline callout / info bar with semantic tones (info, success,
-- warning, error, neutral), optional action button, and optional dismiss control.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

local TONE_META = {
  info = { bg = "accent_bg", text = "accent", icon = "info" },
  success = { bg = "success_bg", text = "success", icon = "check_circle" },
  warning = { bg = "warning_bg", text = "warning", icon = "warning" },
  error = { bg = "error_bg", text = "error", icon = "error" },
  neutral = { bg = "window_fg", text = "window_fg", icon = "lightbulb" },
}

return function(spec)
  spec = spec or {}
  local meta = TONE_META[spec.tone or "info"] or TONE_META.info
  local shown = morf.signal("kit.info_bar.shown." .. tostring(spec), spec.visible ~= false)
  local W = spec.width or 400
  local has_action = spec.button_label ~= nil and spec.button_label ~= ""
  local closable = spec.closable == true

  local function tone_color() return tokens.color(meta.bg)() end
  local function tone_ink() return tokens.color(meta.text)() end

  local action_btn = has_action and widgets.button { id = spec.id and (spec.id .. "-action") or nil,
    label = spec.button_label, height = 30, on_clicked = spec.on_button_clicked } or nil
  local close_btn = closable and widgets.button { id = spec.id and (spec.id .. "-close") or nil,
    icon = "close", variant = "flat circular", width = 28, height = 28, accessible_name = "Dismiss",
    on_clicked = function()
      shown:set(false)
      if spec.on_dismissed then spec.on_dismissed() end
    end } or nil

  local tail_w = (has_action and 96 or 0) + (closable and 34 or 0)
  local function text_w() return math.max(80, get(W) - 56 - tail_w) end

  local words = ui.Column { x = 44, anchors = { vertical_center = true }, gap = 2, width = text_w,
    widgets.label { text = spec.title or "", variant = "heading", wrap = true, width = text_w },
    spec.description and widgets.label { text = spec.description, variant = "caption dim", wrap = true, width = text_w } or nil }

  local trail_items = { anchors = { right = true, right_margin = 10, vertical_center = true }, gap = 6, align = "center" }
  if action_btn then trail_items[#trail_items + 1] = action_btn end
  if close_btn then trail_items[#trail_items + 1] = close_btn end

  local node = ui.Rect { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W,
    height = function() return math.max(50, (words.layout_height or 24) + 22) end,
    visible = function() return shown:get() and (spec.visible == nil or get(spec.visible) ~= false) end,
    radius = function() return tokens.shape("card_radius") or 12 end,
    color = function()
      local c = tone_color()
      if spec.tone == "neutral" then return c:alpha(style.dark() and 0.08 or 0.06) end
      return c:alpha(style.dark() and 0.16 or 0.12)
    end,
    border_width = 1,
    border_color = function()
      local c = tone_color()
      if style.high_contrast() then return c end
      return c:alpha(style.dark() and 0.35 or 0.28)
    end,
    accessible_role = "status", accessible_name = spec.title or "Notice",
    widgets.image { icon = spec.icon or meta.icon, pixel_size = 20, color = tone_ink,
      x = 14, anchors = { vertical_center = true } },
    words,
    (#trail_items > 0) and ui.Row(trail_items) or nil }

  local handle = { node = node, show = function() shown:set(true) end, hide = function() shown:set(false) end,
    is_visible = function() return shown:get() end }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end
