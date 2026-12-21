-- Floating elevated or OSD toolbar pill/bar for hovering over canvases, media,
-- and documents. Supports icon buttons, toggle buttons, labels, and dividers.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local popup = require("lib.kit.archetypes.popup")
local tokens = require("lib.kit.tokens")
local draw = require("lib.kit.draw")
local style = require("lib.kit.style")

local read = require("lib.kit.props").read

local M = {}

function M.make(spec)
  spec = spec or {}
  local vertical = spec.orientation == "vertical"
  local osd = spec.variant == "osd"
  local pad = spec.padding or 5
  local gap = spec.gap or 4
  local btn_size = spec.button_size or 34

  local children = { gap = gap, align = "center" }
  for i, entry in ipairs(spec.items or {}) do
    if entry == "separator" or entry.kind == "separator" then
      children[#children + 1] = ui.Rect {
        width = vertical and (btn_size - 10) or 1,
        height = vertical and 1 or (btn_size - 12),
        color = function()
          if osd then return tokens.role("ink_inverse")():alpha(0.22) end
          return tokens.color("border")()
        end }
    elseif entry.node then
      children[#children + 1] = entry.node
    elseif entry.toggle or entry.checked ~= nil then
      local b = widgets.toggle_button { id = entry.id or (spec.id and (spec.id .. "-item-" .. i) or nil),
        icon = entry.icon, label = entry.label, width = entry.width or (entry.label and nil or btn_size), height = btn_size,
        variant = osd and "flat osd" or (entry.variant or "flat"),
        checked = entry.checked, enabled = entry.enabled,
        accessible_name = entry.tooltip or entry.label or entry.icon or ("Tool " .. i),
        on_toggled = entry.on_toggled, on_clicked = entry.on_clicked }
      if entry.tooltip then popup.tooltip(b, entry.tooltip) end
      children[#children + 1] = b
    else
      local b = widgets.button { id = entry.id or (spec.id and (spec.id .. "-item-" .. i) or nil),
        icon = entry.icon, label = entry.label, width = entry.width or (entry.label and nil or btn_size), height = btn_size,
        variant = entry.variant or (osd and "flat osd" or "flat"),
        enabled = entry.enabled,
        accessible_name = entry.tooltip or entry.label or entry.icon or ("Action " .. i),
        on_clicked = entry.on_clicked }
      if entry.tooltip then popup.tooltip(b, entry.tooltip) end
      children[#children + 1] = b
    end
  end

  local strip = vertical and ui.Column(children) or ui.Row(children)
  strip.x, strip.y = pad, pad

  local node = draw.surface { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, z = spec.z or 15,
    visible = spec.visible,
    width = function() return (strip.layout_width or 0) + pad * 2 end,
    height = function() return (strip.layout_height or 0) + pad * 2 end,
    size = spec.pill and draw.pill() or "medium",
    fill = function()
      if osd then return tokens.role("surface_inverse")():alpha(0.76) end
      return tokens.color("popover_bg")()
    end,
    border = { width = function() return style.high_contrast() and 2 or 1 end, color = function()
      if osd then return tokens.role("ink_inverse")():alpha(0.14) end
      return tokens.color("border")()
    end },
    depth = "shadow",
    accessible_role = "toolbar", accessible_name = spec.accessible_name or "Floating Toolbar",
    strip }

  return node
end

return M
