-- Floating elevated or OSD toolbar pill/bar for hovering over canvases, media,
-- and documents. Supports icon buttons, toggle buttons, labels, and dividers.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local popup = require("lib.kit.archetypes.popup")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

return function(spec)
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
          if osd then return morf.color("#ffffff"):alpha(0.22) end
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

  local function radius()
    local br = tokens.shape("button_radius") or 9
    if br == 0 then return 0 end
    local halo = tokens.extra("halo")
    if type(halo) == "table" and halo.lines then return br end
    if spec.pill then
      local minor = vertical and ((strip.layout_width or btn_size) + pad * 2) or ((strip.layout_height or btn_size) + pad * 2)
      return math.floor(minor / 2)
    end
    return math.min(14, br + 4)
  end

  local node = ui.Rect { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, z = spec.z or 15,
    visible = spec.visible,
    width = function() return (strip.layout_width or 0) + pad * 2 end,
    height = function() return (strip.layout_height or 0) + pad * 2 end,
    radius = radius,
    color = function()
      if osd then return morf.color("#000000"):alpha(0.76) end
      return tokens.color("popover_bg")()
    end,
    border_width = function()
      if style.high_contrast() then return 2 end
      return osd and 1 or 1
    end,
    border_color = function()
      if osd then return morf.color("#ffffff"):alpha(0.14) end
      return tokens.color("border")()
    end,
    shadow_color = function()
      if style.high_contrast() then return morf.color("#000000"):alpha(0) end
      return morf.color("#000000"):alpha(style.dark() and 0.38 or 0.14)
    end,
    shadow_blur = 10, shadow_offset_y = 3,
    accessible_role = "toolbar", accessible_name = spec.accessible_name or "Floating Toolbar",
    strip }

  return node
end
