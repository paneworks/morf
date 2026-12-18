-- Badge indicator: pill counter, text tag, or status dot, standalone or
-- anchored over a child node (icon, button, avatar).
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

local TONES = {
  accent = { bg = "accent_bg", fg = "accent_fg" },
  destructive = { bg = "destructive_bg", fg = "destructive_fg" },
  error = { bg = "error_bg", fg = "error_fg" },
  success = { bg = "success_bg", fg = "success_fg" },
  warning = { bg = "warning_bg", fg = "warning_fg" },
  neutral = { bg = "window_fg", fg = "window_bg" },
}

return function(spec)
  spec = spec or {}
  local tone = TONES[spec.tone or "destructive"] or TONES.destructive
  local is_dot = spec.dot == true
  local max_val = spec.max or 99

  local function label_text()
    if is_dot then return "" end
    local txt = get(spec.text)
    if txt ~= nil then return tostring(txt) end
    local n = get(spec.count)
    if n == nil then return "" end
    if n > max_val then return tostring(max_val) .. "+" end
    return tostring(n)
  end

  local function shown()
    if spec.visible ~= nil and get(spec.visible) == false then return false end
    if is_dot then return true end
    local n = get(spec.count)
    if n ~= nil and spec.show_zero ~= true and n <= 0 then return false end
    return label_text() ~= ""
  end

  local function bg_color()
    if spec.tone == "neutral" then
      local fg = tokens.color("window_fg")()
      return fg:alpha(style.dark() and 0.16 or 0.11)
    end
    return tokens.color(tone.bg)()
  end

  local function fg_color()
    if spec.tone == "neutral" then return tokens.color("window_fg")() end
    return tokens.color(tone.fg)()
  end

  local dot_size = spec.size or 10
  local pill_h = spec.height or 20
  local function pill_w()
    if is_dot then return dot_size end
    local s = label_text()
    local len = (utf8 and utf8.len(s)) or #s
    return math.max(pill_h, math.ceil(len * 7.6) + 12)
  end

  local function radius()
    local br = tokens.shape("button_radius") or 9
    if br <= 2 then return br end
    return is_dot and (dot_size / 2) or (pill_h / 2)
  end

  local pill = ui.Rect {
    id = spec.child and (spec.id and (spec.id .. "-badge") or nil) or spec.id,
    x = not spec.child and spec.x or nil,
    y = not spec.child and spec.y or nil,
    anchors = not spec.child and spec.anchors or nil,
    width = pill_w,
    height = is_dot and dot_size or pill_h,
    radius = radius,
    color = bg_color,
    border_width = spec.child and 2 or (style.high_contrast() and 1 or 0),
    border_color = spec.child and tokens.color("window_bg") or tokens.color("border"),
    visible = shown,
    not is_dot and ui.Text { anchors = { fill = true }, text = label_text, color = fg_color,
      font_size = 11, font_weight = 700, horizontal_alignment = "center", vertical_alignment = "center" } or nil,
  }

  if not spec.child then return pill end

  local align = spec.align or "top_end"
  local offset = spec.offset or (is_dot and -2 or -6)
  if align == "bottom_end" then
    pill.anchors = { right = true, bottom = true, right_margin = offset, bottom_margin = offset }
  elseif align == "top_start" then
    pill.anchors = { left = true, top = true, left_margin = offset, top_margin = offset }
  else
    pill.anchors = { right = true, top = true, right_margin = offset, top_margin = offset }
  end
  pill.z = 5

  return ui.Item {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = spec.width or function() return math.max(1, spec.child.layout_width or spec.child.width or 36) end,
    height = spec.height or function() return math.max(1, spec.child.layout_height or spec.child.height or 36) end,
    spec.child,
    pill,
  }
end
