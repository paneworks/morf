-- A chip: a filter, a choice or a tag -- a press (the Press archetype),
-- checkable while `selectable`, with an optional leading `icon` and, when
-- `closable`, a remove button.
--
--     local node, chip = composites.chip { label = "Wayland", selected = true,
--       on_selected_changed = function(on) end, closable = true, on_removed = drop }
--
-- Space and Return toggle a selectable chip (or click it); Delete and
-- BackSpace remove a closable one. `selected` (`checked`) may be a
-- binding; `on_selected_changed(on)` (`on_toggled`) hears each change;
-- `tone` ("accent", "success", "warning", "error", "destructive") tints
-- it. The handle: `get_selected()`, `set_selected(on)`. Ids: `<id>`,
-- `<id>-remove`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local draw = require("lib.kit.draw")
local style = require("lib.kit.style")
local control = require("lib.kit.control")
local props = require("lib.kit.props")
local read = props.read

local TONES = {
  accent = { bg = "accent_bg", fg = "accent" },
  success = { bg = "success_bg", fg = "success" },
  warning = { bg = "warning_bg", fg = "warning" },
  error = { bg = "error_bg", fg = "error" },
  destructive = { bg = "destructive_bg", fg = "destructive" },
}

local M = {}

function M.make(spec)
  spec = spec or {}
  local H = spec.height or 30
  local toggled = props.handler(spec, "on_selected_changed", "on_toggled")
  local chosen = spec.selected
  if chosen == nil then chosen = spec.checked end
  local selectable = spec.selectable ~= false and (chosen ~= nil or toggled ~= nil)
  local closable = spec.closable == true
  local node, t, ctl

  local function is_selected() return selectable and t.checked == true end
  local function hovered() return t.hovered == true end
  local function label_text() return tostring(read(spec.label) or "") end
  local function has_icon() return read(spec.icon) ~= nil and read(spec.icon) ~= "" end
  local function leads() return has_icon() or is_selected() end
  local function chip_w()
    if spec.width then return read(spec.width) end
    local s = label_text()
    local len = (utf8 and utf8.len(s)) or #s
    local w = math.ceil(len * 7.8) + 22
    if leads() then w = w + 20 end
    if closable then w = w + 22 end
    return math.max(54, w)
  end
  local function chip_radius()
    local br = tokens.shape("button_radius") or 9
    if br <= 2 then return br end
    return spec.pill == false and math.min(br, 8) or (H / 2)
  end
  local function rtl() return node.effective_direction == "rtl" end
  -- A box `w` wide `x` from the start, from the left.
  local function at(x, w) return rtl() and (chip_w() - x - w) or x end

  local function remove() if spec.on_removed then spec.on_removed() end end
  node, t, ctl = control.make("Press", "chip", {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = 54, height = H, cursor = "pointer", enabled = spec.enabled,
    label = spec.label, accessible_name = spec.accessible_name,
    checkable = selectable, checked = selectable and chosen or nil,
    ring_radius = chip_radius,
    on_toggled = toggled,
    on_clicked = spec.on_clicked,
    on_key_pressed = function(_, _, _, _, name)
      if closable and (name == "Delete" or name == "BackSpace") then remove() return true end
      return false
    end,
  })
  node.width = chip_w

  local tone_meta = spec.tone and TONES[spec.tone] or nil
  local function fill_color()
    local fg = tokens.color("window_fg")()
    if tone_meta then
      local c = tokens.color(tone_meta.bg)()
      if is_selected() then return c end
      return c:alpha(hovered() and 0.24 or 0.16)
    end
    if is_selected() then
      local acc = tokens.color("accent_bg")()
      return acc:alpha(hovered() and 0.26 or 0.20)
    end
    if hovered() then return fg:alpha(style.dark() and 0.14 or 0.10) end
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

  local function lead() return leads() and 30 or 11 end
  local function trail() return closable and 26 or 10 end
  local function text_w() return math.max(16, chip_w() - lead() - trail()) end
  for _, child in ipairs {
    draw.surface { anchors = { fill = true }, size = spec.pill == false and "small" or draw.pill(),
      fill = fill_color, border = { width = 1, color = border_color } },
    ui.Item { x = function() return at(10, 16) end, anchors = { vertical_center = true }, width = 16, height = 16,
      visible = leads,
      widgets.image {
        icon = function()
          if is_selected() and not has_icon() then return "check" end
          return read(spec.icon) or "check"
        end,
        pixel_size = 15, anchors = { center_in = true }, color = ink_color,
      } },
    tokens.text {
      x = function() return at(lead(), text_w()) end, anchors = { vertical_center = true }, width = text_w,
      text = label_text, font_size = 13, font_weight = 500, color = ink_color, elide = "right",
    },
    closable and ui.MouseArea {
      id = spec.id and (spec.id .. "-remove") or nil,
      x = function() return at(chip_w() - 25, 20) end, anchors = { vertical_center = true },
      width = 20, height = 20, cursor = "pointer", z = 3,
      accessible_role = "button", accessible_name = function() return "Remove " .. label_text() end,
      on_clicked = remove,
      widgets.image { icon = "close", pixel_size = 13, anchors = { center_in = true }, color = ink_color },
    } or nil,
  } do ui.reparent(child, node) end

  local handle = { node = node }
  function handle.get_selected() return is_selected() end
  function handle.set_selected(on) ctl.configure("checked", on == true) end
  props.keep(node, handle)
  return node, handle
end

return M
