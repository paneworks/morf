-- A PIN or one-time code: `length` (6, 3 to 8) cells, a character in each
-- -- a text field (the TextField archetype) drawn as cells.
--
--     local node, pin = composites.pin_input { length = 6, on_completed = verify,
--       on_value_changed = function(code) end }
--
-- It takes focus as a text field does (a press, Tab) and the keys as one:
-- typing fills the next cell, BackSpace empties the last. Digits only
-- unless `numeric = false`; `masked` shows dots and is read as a
-- password. `on_value_changed(code)` (`on_changed`) hears each change,
-- `on_completed(code)` a full one. The handle: `get_value()`,
-- `set_value(code)`, `clear()`. Ids: `<id>`, `<id>-input`,
-- `<id>-cell-<i>`.
local morf = require("morf")
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local text_field = require("lib.kit.archetypes.text_field")
local props = require("lib.kit.props")

local M = {}

function M.make(spec)
  spec = spec or {}
  local length = math.max(3, math.min(8, tonumber(spec.length) or 6))
  local box_w = spec.box_width or 42
  local box_h = spec.box_height or 48
  local gap = spec.gap or 8
  local masked = spec.masked == true
  local changed = props.handler(spec, "on_value_changed", "on_changed")
  local init = tostring(spec.value or ""):sub(1, length)
  local val_sig = morf.signal("kit.pin.val." .. tostring(spec), init)
  local focused = morf.signal("kit.pin.foc." .. tostring(spec), false)
  local input

  local function clean(s)
    local cleaned = tostring(s or ""):gsub("%s+", ""):sub(1, length)
    if spec.numeric ~= false then cleaned = cleaned:gsub("[^0-9]", "") end
    return cleaned
  end
  local function set_val(next_s)
    local cleaned = clean(next_s)
    if input and input.text ~= cleaned then input.text = cleaned end
    if cleaned == val_sig:get() then return end
    val_sig:set(cleaned)
    if changed then changed(cleaned) end
    if #cleaned == length and spec.on_completed then spec.on_completed(cleaned) end
  end

  local total_w = length * box_w + (length - 1) * gap
  local node
  node, input = text_field.make("pin_input", {
    id = spec.id and (spec.id .. "-input") or nil,
    x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = total_w, height = box_h, inset = 0, cursor = "text",
    text = init, max_length = length, echo = masked and "password" or nil,
    accessible_role = masked and "password_text" or "text_field",
    accessible_name = spec.accessible_name or "Code",
    color = "transparent", selection_color = "transparent", placeholder_color = "transparent",
    on_text_changed = set_val,
    on_focus_changed = function(on) focused:set(on == true) end,
  })
  if spec.id then node.id = spec.id end
  input.opacity = 0.001

  local cells = { gap = gap, align = "center", z = -1 }
  for i = 1, length do
    local function active()
      return focused:get() and math.min(length, #val_sig:get() + 1) == i
    end
    cells[#cells + 1] = ui.Rect {
      id = spec.id and (spec.id .. "-cell-" .. i) or nil,
      width = box_w, height = box_h,
      radius = function() return tokens.shape("button_radius") or 9 end,
      color = tokens.color("card_bg"),
      border_width = function() return active() and 2 or 1 end,
      border_color = function()
        if active() then return tokens.color("accent_bg")() end
        if i <= #val_sig:get() then return tokens.color("window_fg")():alpha(style.dark() and 0.35 or 0.30) end
        return tokens.color("border")()
      end,
      ui.Text { anchors = { fill = true },
        text = function()
          local ch = val_sig:get():sub(i, i)
          if ch == "" then return "" end
          return masked and "•" or ch
        end,
        font_size = 20, font_weight = 700, color = tokens.color("window_fg"),
        horizontal_alignment = "center", vertical_alignment = "center" },
    }
  end
  ui.reparent(ui.Row(cells), node)

  local handle = { node = node }
  function handle.get_value() return val_sig:get() end
  function handle.set_value(v) set_val(v) end
  function handle.clear() set_val("") end
  props.keep(node, handle)
  return node, handle
end

return M
