-- The base skin's tray icon (the TrayItem archetype): a round wash under
-- the pointer and the press, its icon, and a dot while it needs attention.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, fade = theme.P, draw.fade

  S.TrayItem = {
    background = function(t, spec)
      local size = spec.size or 28
      return ui.Rect { anchors = { fill = true }, radius = size / 2,
        color = function() return fade(P().window_fg, (t.down or t.menu_open) and 0.16 or (t.hovered and 0.08 or 0)) end,
        behavior = { color = H.quick() }, draw.ring(t, size / 2)() }
    end,
    icon = function(t, spec)
      return draw.icon(spec.icon or "apps", math.floor((spec.size or 28) * 0.6), H.ink,
        { anchors = { center_in = true } })
    end,
    badge = function(t)
      return ui.Rect { anchors = { top = true, right = true, top_margin = 2, right_margin = 2 }, width = 7, height = 7,
        radius = 3.5, z = 2, visible = function() return t.attention end,
        color = function() return P().destructive_bg end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
