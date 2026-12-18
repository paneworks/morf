-- Right-click context menu wrapper opening a popover_menu at pointer coordinates.
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")

return function(spec)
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

  local area = ui.MouseArea {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = spec.width or 240, height = spec.height or 120,
    accepted_buttons = { "left", "right" },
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

  local handle = {
    node = area,
    open_at = open_at,
    close = function() if menu then menu.close() end end,
    is_open = function() return menu ~= nil and menu.is_open() end,
  }
  require("lib.kit.props").keep(area, handle)
  return area, handle
end
