-- The base skin's dock (the AppDock archetype): a floating ground along its
-- edge, each app's icon growing with the pointer over a hover wash, and a
-- dot under a running one that widens for the focused one.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R = theme.P, theme.radius

  S.AppDock = {
    background = function(t, spec)
      local anchors = H.side(H.get(spec.edge) or "bottom", false)
      local thick = (spec.item_size or 48) + 2 * (spec.padding or 8)
      local props = { anchors = anchors, radius = R.large or 12 }
      if anchors.left and anchors.right then props.height = thick else props.width = thick end
      return H.ground("float", props)
    end,
    item = function()
      return function(_, entry, s)
        local size = function() return s.area.layout_width or 0 end
        return draw.surface { anchors = { fill = true }, size = "medium", radius = R.medium or 9, motion = H.quick(),
          states = { hover = H.wash(0.08), press = H.wash(0.16) }, on = { hover = s.hovered, press = s.pressed },
          focus = s.cursor, focus_color = function() return P().focus or P().accent_bg end,
          draw.icon(entry.icon or "apps", 30, H.ink, { anchors = { center_in = true },
            scale = function() return size() / 48 end }) }
      end
    end,
    indicator = function(t, spec)
      local edge = H.get(spec.edge) or "bottom"
      return function(_, _, s)
        local across = edge == "top" or edge == "bottom"
        local long = function() return s.focused() and 12 or 4 end
        local anchors = { [edge] = true, [across and "horizontal_center" or "vertical_center"] = true,
          [edge .. "_margin"] = -5 }
        return draw.surface { anchors = anchors, size = "full", radius = 2, visible = s.running,
          width = across and long or 4, height = across and 4 or long,
          fill = function() return s.attention() and P().warning_bg or (s.focused() and P().accent_bg or H.ink()) end,
          behavior = { width = H.quick(), height = H.quick() } }
      end
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
