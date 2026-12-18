-- Grouped collapsible accordion supporting exclusive (single-open) or multi-open mode.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

return function(spec)
  spec = spec or {}
  local W = spec.width or 440
  local items = spec.items or {}
  local exclusive = spec.exclusive ~= false
  local open_sigs = {}
  for i = 1, #items do
    open_sigs[i] = morf.signal("kit.accordion." .. i .. "." .. tostring(spec), spec.expanded == i)
  end

  local function is_open(i) return open_sigs[i] ~= nil and open_sigs[i]:get() == true end
  local function toggle(i)
    if not open_sigs[i] then return end
    local next_v = not open_sigs[i]:get()
    if exclusive and next_v then
      for k = 1, #items do if k ~= i then open_sigs[k]:set(false) end end
    end
    open_sigs[i]:set(next_v)
    if spec.on_changed then spec.on_changed(i, next_v) end
  end

  local col = { gap = 0, width = W }
  local body_heights = {}
  for i, item in ipairs(items) do
    local body_node = type(item.content) == "function" and item.content() or item.content
    local function bh()
      if not is_open(i) then return 0 end
      return math.max(36, (body_node and (body_node.layout_height or body_node.height) or 36) + 18)
    end
    body_heights[i] = bh
    local body_wrap = ui.Item {
      width = W,
      height = bh,
      clip = true,
      visible = function() return is_open(i) end,
      ui.Item { x = 16, y = 4, width = function() return math.max(40, get(W) - 32) end, body_node },
    }
    local hov = morf.signal("kit.accordion.hov." .. i .. "." .. tostring(spec), false)
    local head_props = {
      id = spec.id and (spec.id .. "-header-" .. i) or nil,
      width = W, height = 46, cursor = "pointer",
      accessible_role = "button", accessible_name = tostring(item.title or ""),
      on_entered = function() hov:set(true) end,
      on_exited = function() hov:set(false) end,
      on_clicked = function() toggle(i) end,
      ui.Rect { anchors = { fill = true }, color = function()
        local fg = tokens.color("window_fg")()
        return hov:get() and fg:alpha(style.dark() and 0.06 or 0.04) or fg:alpha(0)
      end },
    }
    if item.icon then
      head_props[#head_props + 1] = widgets.image { icon = item.icon, pixel_size = 18, x = 16,
        anchors = { vertical_center = true }, color = tokens.color("window_fg", 0.78) }
    end
    head_props[#head_props + 1] = widgets.label { x = item.icon and 44 or 16, anchors = { vertical_center = true },
      width = function() return math.max(60, get(W) - (item.icon and 84 or 56)) end,
      text = tostring(item.title or ""), variant = "heading", elide = "right" }
    head_props[#head_props + 1] = widgets.image {
      icon = function() return is_open(i) and "expand_less" or "expand_more" end,
      pixel_size = 20, anchors = { right = true, right_margin = 14, vertical_center = true },
      color = tokens.color("window_fg", 0.65),
    }
    if i > 1 then
      col[#col + 1] = ui.Rect { width = W, height = 1, color = tokens.color("border") }
    end
    col[#col + 1] = ui.MouseArea(head_props)
    col[#col + 1] = body_wrap
  end

  local function total_h()
    local h = 0
    for i = 1, #items do
      if i > 1 then h = h + 1 end
      h = h + 46 + body_heights[i]()
    end
    return math.max(46, h)
  end

  local list = ui.Column(col)
  local node = ui.Rect {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W, height = total_h,
    clip = true,
    radius = function() return tokens.shape("card_radius") or 12 end,
    color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
    list,
  }

  local handle = { node = node, is_open = is_open, toggle = toggle }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end
