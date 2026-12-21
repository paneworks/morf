-- An accordion: sections that open and close under their headers, one
-- at a time unless `exclusive = false` -- a disclosure (the Disclosure
-- archetype) per section, sharing one group.
--
--     local node, accordion = composites.accordion { width = 440, expanded = 1, items = {
--       { title = "General", icon = "settings", content = node },
--     }, on_expanded_changed = function(i, open) end }
--
-- A press on a header, Space or Return toggles its section; Right opens
-- and Left closes it (the other way right to left); Tab goes from header
-- to header. `on_expanded_changed(i, open)` (`on_changed`) hears each
-- section that opens or closes. The handle: `get_expanded(i)`
-- (`is_open`), `set_expanded(i, open)`, `toggle(i)`. Ids: `<id>`,
-- `<id>-header-<i>`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local draw = require("lib.kit.draw")
local style = require("lib.kit.style")
local disclosure = require("lib.kit.archetypes.disclosure")
local props = require("lib.kit.props")
local read = props.read

local M = {}
local serial = 0

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 440
  local items = spec.items or {}
  local group
  if spec.exclusive ~= false then
    serial = serial + 1
    group = "kit.accordion." .. serial
  end
  local changed, ready = props.handler(spec, "on_expanded_changed", "on_changed"), false
  local col = { gap = 0, width = W }
  local sections = {}
  for i, item in ipairs(items) do
    local body_node = type(item.content) == "function" and item.content() or item.content
    local body = ui.MouseArea { width = W, on_pressed = function() end, height = function()
        return math.max(36, (body_node and (body_node.layout_height or body_node.height) or 36) + 18)
      end,
      ui.Item { x = 16, y = 4, width = function() return math.max(40, read(W) - 32) end, body_node } }
    local over = morf.signal("kit.accordion.over." .. tostring(body), false)
    local node, t, ctl = disclosure.make("accordion", {
      id = spec.id and (spec.id .. "-header-" .. i) or nil,
      width = W, header_height = 46, cursor = "pointer", content = body,
      title = tostring(item.title or ""), expanded = spec.expanded == i, group = group,
      animated = spec.animated,
      on_position_changed = function(_, _, _, _, _, y) over:set((y or 0) < 46) end,
      on_exited = function() over:set(false) end,
      on_toggled = function(open) if ready and changed then changed(i, open) end end,
    })
    local function hovered() return t.hovered == true and over:get() end
    local top = i == 1 and draw.corner("large").radius or 0
    local function bottom() return i == #items and not t.expanded and draw.corner("large").radius or 0 end
    local head = ui.Item { width = W, height = 46,
      draw.surface { anchors = { fill = true }, size = "large", radius = { top, top, bottom, bottom }, fill = function()
        local fg = tokens.color("window_fg")()
        return hovered() and fg:alpha(style.dark() and 0.06 or 0.04) or fg:alpha(0)
      end },
      draw.surface { anchors = { fill = true, margins = 2 }, size = "small",
        focus = function() return t.visual_focus == true end } }
    if item.icon then
      ui.reparent(widgets.image { icon = item.icon, pixel_size = 18,
        anchors = { left = true, left_margin = 16, vertical_center = true },
        color = tokens.color("window_fg", 0.78) }, head)
    end
    ui.reparent(widgets.label { anchors = { left = true, left_margin = item.icon and 44 or 16, vertical_center = true },
      width = function() return math.max(60, read(W) - (item.icon and 84 or 56)) end,
      text = tostring(item.title or ""), variant = "heading", elide = "right" }, head)
    ui.reparent(widgets.image {
      icon = function() return t.expanded and "expand_less" or "expand_more" end,
      pixel_size = 20, anchors = { right = true, right_margin = 14, vertical_center = true },
      color = tokens.color("window_fg", 0.65),
    }, head)
    ui.reparent(head, node)
    sections[i] = { t = t, ctl = ctl }
    if i > 1 then
      col[#col + 1] = ui.Rect { width = W, height = 1, color = tokens.color("border") }
    end
    col[#col + 1] = node
  end

  ready = true
  local list = ui.Column(col)
  local root = draw.surface {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = W, height = function() return math.max(46, list.layout_height or 0) end,
    clip = true, size = "large",
    fill = tokens.color("card_bg"), border = { width = 1, color = tokens.color("border") },
    accessible_role = "group", accessible_name = spec.accessible_name,
    list,
  }

  local handle = { node = root }
  function handle.get_expanded(i) return sections[i] ~= nil and sections[i].t.expanded == true end
  function handle.set_expanded(i, open)
    local s = sections[i]
    if s and (s.t.expanded == true) ~= (open == true) then s.ctl.send("clicked") end
  end
  function handle.toggle(i) if sections[i] then sections[i].ctl.send("clicked") end end
  handle.is_open = handle.get_expanded
  props.keep(root, handle)
  return root, handle
end

return M
