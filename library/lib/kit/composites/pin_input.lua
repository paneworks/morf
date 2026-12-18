-- Segmented N-digit OTP / PIN verification code input with keyboard navigation.
local morf = require("morf")
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

return function(spec)
  spec = spec or {}
  local length = math.max(3, math.min(8, tonumber(spec.length) or 6))
  local box_w = spec.box_width or 42
  local box_h = spec.box_height or 48
  local gap = spec.gap or 8
  local masked = spec.masked == true
  local init = tostring(spec.value or ""):sub(1, length)
  local val_sig = morf.signal("kit.pin.val." .. tostring(spec), init)
  local focused = morf.signal("kit.pin.foc." .. tostring(spec), false)

  local function set_val(next_s)
    local cleaned = tostring(next_s or ""):gsub("%s+", ""):sub(1, length)
    if spec.numeric ~= false then cleaned = cleaned:gsub("[^0-9]", "") end
    val_sig:set(cleaned)
    if spec.on_changed then spec.on_changed(cleaned) end
    if #cleaned == length and spec.on_completed then spec.on_completed(cleaned) end
  end

  local total_w = length * box_w + (length - 1) * gap
  local hidden_input = ui.TextInput {
    id = spec.id and (spec.id .. "-input") or nil,
    anchors = { fill = true },
    text = init, opacity = 0.001, color = "transparent",
    on_text_changed = function(t) set_val(t) end,
    on_focus_changed = function(on) focused:set(on == true) end,
  }

  local cells = { gap = gap, align = "center" }
  for i = 1, length do
    cells[#cells + 1] = ui.Rect {
      id = spec.id and (spec.id .. "-cell-" .. i) or nil,
      width = box_w, height = box_h,
      radius = function() return tokens.shape("button_radius") or 9 end,
      color = tokens.color("card_bg"),
      border_width = function()
        local cur = val_sig:get()
        local active = focused:get() and math.min(length, #cur + 1) == i
        return active and 2 or 1
      end,
      border_color = function()
        local cur = val_sig:get()
        local active = focused:get() and math.min(length, #cur + 1) == i
        if active then return tokens.color("accent_bg")() end
        if i <= #cur then return tokens.color("window_fg")():alpha(style.dark() and 0.35 or 0.30) end
        return tokens.color("border")()
      end,
      ui.Text { anchors = { fill = true },
        text = function()
          local cur = val_sig:get()
          local ch = cur:sub(i, i)
          if ch == "" then return "" end
          return masked and "•" or ch
        end,
        font_size = 20, font_weight = 700, color = tokens.color("window_fg"),
        horizontal_alignment = "center", vertical_alignment = "center" },
    }
  end

  local node = ui.MouseArea {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = total_w, height = box_h, cursor = "text",
    on_clicked = function() morf.focus.set(hidden_input, true) end,
    ui.Row(cells),
    hidden_input,
  }

  local handle = {
    node = node,
    value = function() return val_sig:get() end,
    set_value = function(v) hidden_input.text = tostring(v or "") set_val(v) end,
    clear = function() hidden_input.text = "" set_val("") end,
  }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end
