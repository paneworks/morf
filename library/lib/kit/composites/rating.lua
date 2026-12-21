-- A rating: `max` stars (5), the value among them -- a range (the Range
-- archetype) from 0 to `max` in whole steps.
--
--     local node, rating = composites.rating { value = 3, on_value_changed = function(v) end }
--
-- A press on a star sets it; the pointer over the stars shows what a press
-- would set. The arrows step it (their sense following the text
-- direction), Home and End go to the ends; `read_only` takes no input.
-- `value` may be a binding; `on_value_changed(v)` (`on_changed`) hears
-- each change. `size` (24), `gap` (4), `filled_icon`, `empty_icon`,
-- `tone` (a colour token). The handle: `get_value()`, `set_value(v)`.
-- Ids: `<id>`, `<id>-star-<i>`.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local control = require("lib.kit.control")
local props = require("lib.kit.props")

local M = {}

function M.make(spec)
  spec = spec or {}
  local max_n = spec.max or 5
  local sz = spec.size or 24
  local gap = spec.gap or 4
  local read_only = spec.read_only == true
  local hover_idx = morf.signal("kit.rating.hov." .. tostring(spec), 0)
  local enabled = spec.enabled
  if read_only then enabled = false elseif enabled == nil then enabled = true end
  local changed, ready = props.handler(spec, "on_value_changed", "on_changed"), false
  local function whole(v) return math.tointeger(v) or v end
  local node, t, ctl = control.make("Range", "rating", {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = max_n * (sz + 4) + (max_n - 1) * gap, height = sz + 4,
    from = 0, to = max_n, step = 1, snap = "always", value = spec.value or 0,
    enabled = enabled, wheel = false,
    accessible_name = spec.accessible_name or "Rating",
    ring_radius = function() return math.min(tokens.shape("button_radius") or 6, 6) end,
    on_value_changed = function(v) if ready and changed then changed(whole(v)) end end,
  })
  ready = true
  local function current() return whole(t.value or 0) end
  local row = { gap = gap, align = "center", anchors = { fill = true } }
  for i = 1, max_n do
    local function lit()
      local shown = hover_idx:get() > 0 and hover_idx:get() or current()
      return i <= shown
    end
    row[#row + 1] = ui.MouseArea {
      id = spec.id and (spec.id .. "-star-" .. i) or nil,
      width = sz + 4, height = sz + 4,
      cursor = read_only and "default" or "pointer", accessible_hidden = true,
      on_entered = function() if not read_only then hover_idx:set(i) end end,
      on_exited = function() if hover_idx:get() == i then hover_idx:set(0) end end,
      on_pressed = function() if not read_only then morf.focus.set(node, false) end end,
      on_clicked = function() if not read_only then ctl.send("set", i) end end,
      widgets.image {
        icon = function() return lit() and (spec.filled_icon or "star") or (spec.empty_icon or "star_border") end,
        pixel_size = sz, anchors = { center_in = true },
        color = function()
          if lit() then return tokens.color(spec.tone or "warning_bg")() end
          return tokens.color("window_fg")():alpha(style.dark() and 0.32 or 0.28)
        end,
      },
    }
  end
  ui.reparent(ui.Row(row), node)

  local handle = { node = node }
  function handle.get_value() return current() end
  function handle.set_value(v) ctl.configure("value", math.max(0, math.min(max_n, v))) end
  props.keep(node, handle)
  return node, handle
end

return M
