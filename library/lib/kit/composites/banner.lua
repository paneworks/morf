-- AdwBanner: a strip across the top of a page with a `title` (markup with
-- `use_markup`) and, when given, a button -- `button_style` "default" or
-- "suggested" (AdwBannerButtonStyle) -- that calls `on_button_clicked`; it
-- pours into view while `revealed` (a binding) says so, and drains away
-- again (Disclosure + Press).
--
--     local node = composites.banner { id = "offline", width = 480, title = "You are offline",
--       button_label = "Retry", on_button = retry, revealed = function() return offline:get() end }
--
-- Ids: `<id>`, `<id>-button`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

return function(spec)
  spec = spec or {}
  local W, H = spec.width or 480, spec.height or 48
  local style = spec.button_style or "default"
  if style ~= "default" and style ~= "suggested" then error("no banner button style " .. tostring(style), 2) end
  local clicked = spec.on_button_clicked or spec.on_button
  local button = spec.button_label and widgets.button { id = spec.id and (spec.id .. "-button") or nil,
    label = spec.button_label, variant = style == "suggested" and "suggested" or nil, height = 34,
    anchors = { right = true, right_margin = 6, vertical_center = true },
    on_clicked = function() if clicked then clicked() end end } or nil
  -- The title centred on the whole strip, kept clear of the button on
  -- both sides; a long one wraps and the strip grows to hold it.
  local function room()
    local side = button and ((button.layout_width or 0) + 12) or 12
    return math.max(80, W - 2 * side)
  end
  local title = widgets.label { anchors = { center_in = true }, variant = "heading", wrap = true,
    text = not spec.use_markup and (spec.title or "") or nil, markup = spec.use_markup and spec.title or nil,
    width = room, horizontal_alignment = "center" }
  local strip = ui.Rect { width = W, height = function() return math.max(H, (title.layout_height or 0) + 24) end,
    color = function()
      return tokens.color("window_fg")():alpha(tokens.color("window_bg")():is_light() and 0.15 or 0.12)
    end,
    title, button }
  local revealed = spec.revealed
  if revealed == nil then revealed = true end
  local node = widgets.revealer { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W,
    expanded = revealed, content = strip, transition_type = "slide_down", accessible_role = "alert", accessible_name = spec.title }
  return node, { node = node, button = button, button_style = style }
end
