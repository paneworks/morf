-- Interactive filter, choice, or removable chip with optional icon and close button.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

local TONES = {
  accent = { bg = "accent_bg", fg = "accent" },
  success = { bg = "success_bg", fg = "success" },
  warning = { bg = "warning_bg", fg = "warning" },
  error = { bg = "error_bg", fg = "error" },
  destructive = { bg = "destructive_bg", fg = "destructive" },
}

return function(spec)
  spec = spec or {}
  local internal = morf.signal("kit.chip.sel." .. tostring(spec), spec.selected == true or spec.checked == true)
  local hovered = morf.signal("kit.chip.hov." .. tostring(spec), false)
  local H = spec.height or 30
  local selectable = spec.selectable ~= false and (spec.selected ~= nil or spec.checked ~= nil or spec.on_toggled ~= nil)
  local closable = spec.closable == true

  local function is_selected()
    if type(spec.selected) == "function" then return spec.selected() == true end
    if type(spec.checked) == "function" then return spec.checked() == true end
    return internal:get() == true
  end

  local function label_text() return tostring(get(spec.label) or "") end
  local function has_icon() return get(spec.icon) ~= nil and get(spec.icon) ~= "" end
  local function chip_w()
    if spec.width then return get(spec.width) end
    local s = label_text()
    local len = (utf8 and utf8.len(s)) or #s
    local w = math.ceil(len * 7.8) + 22
    if has_icon() or (selectable and is_selected()) then w = w + 20 end
    if closable then w = w + 22 end
    return math.max(54, w)
  end

  local function chip_radius()
    local br = tokens.shape("button_radius") or 9
    if br <= 2 then return br end
    return spec.pill == false and math.min(br, 8) or (H / 2)
  end

  local tone_meta = spec.tone and TONES[spec.tone] or nil
  local function fill_color()
    local fg = tokens.color("window_fg")()
    if tone_meta then
      local c = tokens.color(tone_meta.bg)()
      if is_selected() then return c end
      return c:alpha(hovered:get() and 0.24 or 0.16)
    end
    if is_selected() then
      local acc = tokens.color("accent_bg")()
      return acc:alpha(hovered:get() and 0.26 or 0.20)
    end
    if hovered:get() then return fg:alpha(style.dark() and 0.14 or 0.10) end
    return fg:alpha(style.dark() and 0.08 or 0.06)
  end

  local function border_color()
    if tone_meta then
      local c = tokens.color(tone_meta.bg)()
      return c:alpha(is_selected() and 0.9 or 0.4)
    end
    if is_selected() then return tokens.color("accent_bg")():alpha(0.65) end
    return tokens.color("border")()
  end

  local function ink_color()
    if tone_meta then
      if is_selected() then return tokens.color("accent_fg")() end
      return tokens.color(tone_meta.fg)()
    end
    if is_selected() then return tokens.color("accent")() end
    return tokens.color("window_fg")()
  end

  local close_btn = closable and ui.MouseArea {
    id = spec.id and (spec.id .. "-remove") or nil,
    anchors = { right = true, right_margin = 5, vertical_center = true },
    width = 20, height = 20, cursor = "pointer", z = 3,
    accessible_role = "button", accessible_name = "Remove " .. label_text(),
    on_clicked = function() if spec.on_removed then spec.on_removed() end end,
    widgets.image { icon = "close", pixel_size = 13, anchors = { center_in = true }, color = ink_color },
  } or nil

  local leading = ui.Item { x = 10, anchors = { vertical_center = true }, width = 16, height = 16,
    visible = function() return has_icon() or (selectable and is_selected()) end,
    widgets.image {
      icon = function()
        if selectable and is_selected() and not has_icon() then return "check" end
        return get(spec.icon) or "check"
      end,
      pixel_size = 15, anchors = { center_in = true }, color = ink_color,
    } }

  local node = ui.MouseArea {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = chip_w, height = H, cursor = "pointer",
    accessible_role = selectable and "toggle_button" or "button",
    accessible_name = label_text,
    on_entered = function() hovered:set(true) end,
    on_exited = function() hovered:set(false) end,
    on_clicked = function()
      if selectable then
        local next_v = not is_selected()
        internal:set(next_v)
        if spec.on_toggled then spec.on_toggled(next_v) end
      end
      if spec.on_clicked then spec.on_clicked() end
    end,
    ui.Rect { anchors = { fill = true }, radius = chip_radius, color = fill_color,
      border_width = 1, border_color = border_color },
    leading,
    ui.Text {
      x = function() return (has_icon() or (selectable and is_selected())) and 30 or 11 end,
      anchors = { vertical_center = true },
      width = function()
        local lead = (has_icon() or (selectable and is_selected())) and 30 or 11
        local trail = closable and 26 or 10
        return math.max(16, chip_w() - lead - trail)
      end,
      text = label_text, font_size = 13, font_weight = 500, color = ink_color, elide = "right",
    },
    close_btn,
  }

  local handle = { node = node, selected = is_selected, set_selected = function(v) internal:set(v == true) end }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end
