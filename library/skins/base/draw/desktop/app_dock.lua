-- The base skin's dock (the AppDock archetype): a floating ground along its
-- edge, each app's icon growing with the pointer over a hover wash, and a
-- dot under a running one that widens for the focused one.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade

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
        return ui.Item { anchors = { fill = true },
          ui.Rect { anchors = { fill = true }, radius = R.medium or 9,
            color = function() return fade(P().window_fg, s.pressed() and 0.16 or (s.hovered() and 0.08 or 0)) end,
            behavior = { color = H.quick() } },
          draw.icon(entry.icon or "apps", 30, H.ink, { anchors = { center_in = true },
            scale = function() return size() / 48 end }),
          ui.Rect { anchors = { fill = true }, radius = R.medium or 9, color = "transparent", border_width = 2,
            border_color = function() return P().focus or P().accent_bg end, visible = s.cursor } }
      end
    end,
    indicator = function(t, spec)
      local edge = H.get(spec.edge) or "bottom"
      return function(_, _, s)
        local across = edge == "top" or edge == "bottom"
        local long = function() return s.focused() and 12 or 4 end
        local anchors = { [edge] = true, [across and "horizontal_center" or "vertical_center"] = true,
          [edge .. "_margin"] = -5 }
        return ui.Rect { anchors = anchors, radius = 2, visible = s.running,
          width = across and long or 4, height = across and 4 or long,
          color = function() return s.attention() and P().warning_bg or (s.focused() and P().accent_bg or H.ink()) end,
          behavior = { width = H.quick(), height = H.quick() } }
      end
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
