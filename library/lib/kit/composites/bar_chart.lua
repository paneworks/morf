-- A bar chart: a bar per entry of `data` (`{ label, value, tone }`) over
-- grid lines -- a selection (the Selection archetype) of the bars.
--
--     local node, chart = composites.bar_chart { width = 420, height = 200, unit = " ms",
--       data = { { label = "A", value = 10 } }, on_activated = function(i, item) end }
--
-- The pointer over a bar shows its value; Left and Right move between the
-- bars (their sense following the text direction), Home and End to the
-- ends, each read out as "label: value"; a press, Return or a double
-- press activates one: `on_activated(i, item)` (`on_selected`).
-- `on_current_changed(i)` hears the keys move. `max_value`,
-- `show_values`, `tone`. Ids: `<id>`, `<id>-bar-<i>`.
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local selection = require("lib.kit.archetypes.selection")
local charts = require("lib.kit.composites.charts")
local props = require("lib.kit.props")
local read = props.read

local M = {}

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 420
  local H = spec.height or 200
  local data = spec.data or {}
  local PAD_L, PAD_R, PAD_T, PAD_B = 38, 12, 24, 28
  local activated, ready = props.handler(spec, "on_activated", "on_selected"), false

  local max_v = spec.max_value
  if not max_v then
    max_v = 1
    for _, d in ipairs(data) do max_v = math.max(max_v, tonumber(d.value) or 0) end
    max_v = math.ceil(max_v / 10) * 10
  end

  local plot_h = H - PAD_T - PAD_B
  local function plot_w() return math.max(40, read(W) - PAD_L - PAD_R) end
  local n = math.max(1, #data)
  local function slot_w() return plot_w() / n end

  local children = {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = W, height = H,
    radius = function() return tokens.shape("card_radius") or 12 end,
    color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
  }

  for g = 0, 3 do
    local frac = g / 3
    local gy = PAD_T + plot_h * (1 - frac)
    children[#children + 1] = ui.Rect { x = PAD_L, y = gy, width = plot_w, height = 1,
      color = function() return tokens.color("window_fg")():alpha(style.dark() and 0.10 or 0.08) end }
    children[#children + 1] = ui.Text { x = 4, y = gy - 8, width = PAD_L - 8, height = 16,
      text = tostring(math.floor(max_v * frac + 0.5)), font_size = 10,
      color = tokens.color("window_fg", 0.5), horizontal_alignment = "right", vertical_alignment = "center" }
  end

  local entries = {}
  for i, item in ipairs(data) do
    entries[i] = { label = ("%s: %g%s"):format(tostring(item.label or i), tonumber(item.value) or 0, spec.unit or "") }
  end

  local function bar(i, _, s)
    local item = data[i]
    local val = tonumber(item.value) or 0
    local bh = math.max(2, plot_h * math.min(1, val / math.max(1e-6, max_v)))
    local function bw() return math.max(10, math.min(44, slot_w() * 0.56)) end
    local by = plot_h - bh
    local function lit() return s.hovered() or (s.current() and s.state.visual_focus == true) end
    return ui.Item { anchors = { fill = true },
      ui.Rect {
        x = function() return (slot_w() - bw()) / 2 end, y = by, width = bw, height = bh,
        radius = function() return math.min(tokens.shape("button_radius") or 6, 6) end,
        color = function()
          local c = charts.series_color(i, item.tone or spec.tone)
          return lit() and c or c:alpha(0.86)
        end,
        border_width = function() return s.current() and s.state.visual_focus and 2 or 0 end,
        border_color = tokens.role("focus"),
      },
      ui.Text {
        x = 0, y = plot_h + 6, width = slot_w, height = 18, text = tostring(item.label or i),
        font_size = 11, color = tokens.color("window_fg", 0.72),
        horizontal_alignment = "center", vertical_alignment = "center", elide = "right",
      },
      ui.Text {
        x = 0, y = math.max(4, PAD_T + by - 18) - PAD_T, width = slot_w, height = 16,
        text = ("%g%s"):format(val, spec.unit or ""), font_size = 11, font_weight = 700,
        color = tokens.color("window_fg"),
        visible = function() return lit() or spec.show_values == true end,
        horizontal_alignment = "center", vertical_alignment = "center",
      },
    }
  end

  children[#children + 1] = (selection.make("bar_chart", {
    x = PAD_L, y = PAD_T, width = plot_w, height = plot_h + PAD_B,
    items = entries, orientation = "horizontal", gap = 0, press_activates = true,
    item_width = slot_w, item_height = plot_h + PAD_B,
    accessible_name = spec.accessible_name or spec.title,
    item_id = spec.id and function(i) return spec.id .. "-bar-" .. i end or nil,
    delegate = bar,
    on_current_changed = function(i) if ready and spec.on_current_changed then spec.on_current_changed(i) end end,
    on_activated = function(i) if activated then activated(i, data[i]) end end,
  }))

  ready = true
  return ui.Rect(children)
end

return M
