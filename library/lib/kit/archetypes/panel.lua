-- Panels (the Panel archetype): a bar along an edge of the screen -- a top
-- bar, a side panel -- keeping windows clear of it and hiding until the
-- pointer comes to its edge.
--
--     local node, t, ctl = widgets.panel {
--       edge = "top", size = 32, exclusive = true, autohide = false,
--       start = { menu }, center = { widgets.label { text = "12:00" } }, ["end"] = { button },
--       on_zone_changed = function(px) end,
--     }
--
-- Unless the configuration places it, it lies along `edge` of what it is
-- in (the edge it is made with), `size` thick; hidden, it slides off that
-- edge but for `peek` px. Its sections -- `start`, `center` and `end`,
-- lists of nodes, where the state and handle a shell archetype also returns
-- are passed over -- sit at the start, the middle and the end of the skin's
-- `content` slot, `spacing` (6) apart. The skin draws `background`,
-- `separator` (along the side that faces the screen) and `handle` (while
-- it is hidden). `ctl.edge_reached()` (the pointer at the screen's edge)
-- shows it; `ctl.hold(on)` keeps it shown while a popup of its own is open.
-- With `frame = { id, box, opening, shapes, on_drawn }` the skin's `frame`
-- carries its ground round `box` less `opening` as one field joining
-- `shapes`, in place of `background` and `separator` (docs/UI.md).
-- With `ground = false` it draws neither: it lies on what is under it.
-- With `placed = true` each section fills the `content` slot and its
-- nodes keep the places the configuration gives them.
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")

local M = {}

-- Which way each edge pushes a hidden panel: the property and its sign.
local AWAY = { top = { "translate_y", -1 }, bottom = { "translate_y", 1 }, left = { "translate_x", -1 },
  right = { "translate_x", 1 } }

local function section(nodes, where, horizontal, gap, placed)
  local a = horizontal and { top = true, bottom = true } or { left = true, right = true }
  if where == "start" then a[horizontal and "left" or "top"] = true
  elseif where == "end" then a[horizontal and "right" or "bottom"] = true
  else a[horizontal and "horizontal_center" or "vertical_center"] = true end
  local box = placed and ui.Item { anchors = { fill = true } }
    or (horizontal and ui.Row or ui.Column) { anchors = a, gap = gap, align = "center" }
  for _, node in ipairs(nodes or {}) do
    if type(node) == "userdata" then ui.reparent(node, box) end
  end
  return box
end

function M.make(widget, spec)
  spec = spec or {}
  local edge = desktop.value(spec.edge) or "top"
  local away = AWAY[edge] or AWAY.top
  local horizontal = edge ~= "left" and edge ~= "right"
  local gap = spec.spacing or 6
  local props = { behavior = { [away[1]] = { duration = 220, easing = "out_cubic" } } }
  if spec.anchors == nil then
    props.anchors = horizontal and { left = true, right = true, [edge] = true }
      or { top = true, bottom = true, [edge] = true }
  end
  local full = desktop.full(widget, spec)
  full.start, full.center, full["end"] = nil, nil, nil
  local frame = type(spec.frame) == "table" and spec.frame or nil
  local root, t, ctl = desktop.make("Panel", widget, full, { props = props, clock = "hide_in",
    held = frame and frame.shapes or nil,
    on_rebuild = (frame or spec.ground == false) and function(_, _, _, slots)
      for _, name in ipairs { "background", "separator" } do
        if slots[name] then slots[name].visible = false end
      end
    end or nil,
    children = { section(spec.start, "start", horizontal, gap, spec.placed), section(spec.center, "center", horizontal,
      gap, spec.placed), section(spec["end"], "end", horizontal, gap, spec.placed) } })
  local axis = horizontal and "height" or "width"
  if spec[axis] == nil then root[axis] = function() return t.size end end
  if spec[away[1]] == nil then root[away[1]] = function() return away[2] * t.offset end end
  ctl.edge_reached = function() ctl.send("edge") end
  ctl.hold = function(on) ctl.send("hold", on ~= false) end
  return root, t, ctl
end

return M
