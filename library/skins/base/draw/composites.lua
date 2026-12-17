-- The default kit's looks for what a composite adds over its parts: a
-- boxed-list row's press (lib.kit.composites.rows: a wash under the
-- pointer and the keyboard's ring, the row's own content over it).
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local R = theme.radius

  --- An activatable row: no ground until the pointer, then the wash; in a
  --- list that draws the hover for all its rows (`spec.listed()`), only
  --- the press's deeper shade over it.
  function S.action_row(t, spec)
    local listed = spec and spec.listed or function() return false end
    return {
      background = ui.Rect { anchors = { fill = true }, radius = R.small,
        color = function()
          local p = P()
          if listed() then return fade(p.window_fg, t.down and math.max(0, p.wash.active - p.wash.hover) or 0) end
          if t.down then return fade(p.window_fg, p.wash.active) end
          return t.hovered and fade(p.window_fg, p.wash.hover) or fade(p.window_fg, 0)
        end, behavior = { color = draw.quick() } },
      indicator = draw.ring(t, R.small),
    }
  end
end
