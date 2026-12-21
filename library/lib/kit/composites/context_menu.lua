-- A context menu: an area round `child` whose secondary press opens a
-- popover menu of `items` where it was pressed.
--
--     local node, menu = composites.context_menu { child = node, width = 240, height = 120,
--       items = { { label = "Copy", on_clicked = copy } } }
--
-- The Menu key or Shift+F10, on the area or on what has focus inside it,
-- opens the menu at the area's middle; the area is a Tab stop of its own
-- (`focus_policy`). `on_opened`, `on_closed`; a primary press calls
-- `on_clicked(x, y, button)`. The handle: `open_at(x, y)`, `close()`,
-- `is_open()`. Ids: `<id>`, `<id>-menu`.
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local tokens = require("lib.kit.tokens")
local props = require("lib.kit.props")

local M = {}

function M.make(spec)
  spec = spec or {}
  local anchor = ui.Item { width = 1, height = 1, x = 0, y = 0, visible = true, accessible_hidden = true }
  local menu

  local function ensure()
    if menu then return menu end
    local items = type(spec.items) == "function" and spec.items() or (spec.items or {})
    menu = popup.make("popover_menu", {
      id = spec.id and (spec.id .. "-menu") or nil,
      items = items,
      width = spec.menu_width or 210,
      placement = "bottom-start",
      gap = 2,
      on_opened = spec.on_opened,
      on_closed = spec.on_closed,
    })
    return menu
  end

  local function open_at(x, y)
    anchor.x, anchor.y = x or 0, y or 0
    ensure().open(anchor)
  end

  local area
  area = ui.MouseArea {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = spec.width or 240, height = spec.height or 120,
    accepted_buttons = { "left", "right" },
    focus_policy = spec.focus_policy or "tab",
    accessible_role = "group", accessible_name = spec.accessible_name,
    on_key_pressed = function(_, _, modifiers, _, name)
      local shifted = tostring(modifiers or ""):find("shift", 1, true) ~= nil
      if name == "Menu" or (name == "F10" and shifted) then
        open_at((area.layout_width or 0) / 2, (area.layout_height or 0) / 2)
        return true
      end
      return false
    end,
    on_clicked = function(x, y, button)
      if button == "right" or button == 2 or button == 3 then
        open_at(x, y)
      elseif spec.on_clicked then
        spec.on_clicked(x, y, button)
      end
    end,
    spec.child,
    anchor,
  }
  ui.reparent(ui.Rect { anchors = { fill = true }, z = 50, color = "transparent", border_width = 2,
    border_color = tokens.role("focus"), visible = function() return area.visual_focus == true end }, area)

  local handle = {
    node = area,
    open_at = open_at,
    close = function() if menu then menu.close() end end,
    is_open = function() return menu ~= nil and menu.is_open() end,
  }
  props.keep(area, handle)
  return area, handle
end

return M
