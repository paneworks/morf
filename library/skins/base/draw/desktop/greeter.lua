-- The base skin's greeter (the Greeter archetype): each user's avatar and
-- name, the chosen one ringed with the accent, and the session's name with
-- a chevron; the wallpaper behind is the backdrop's.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P = theme.P

  S.Greeter = {
    background = function() return ui.Item { anchors = { fill = true } } end,
    user = function(t, spec)
      local size = spec.user_size or 96
      local face = math.floor(size * 0.66)
      return function(_, entry, s)
        local name = tostring(entry.name or entry.real_name or "")
        return ui.Column { anchors = { horizontal_center = true }, gap = 6, align = "center",
          ui.Rect { width = face + 8, height = face + 8, radius = (face + 8) / 2, color = "transparent",
            border_width = 3, border_color = function() return s.current() and P().accent_bg or "transparent" end,
            (draw.skins or S).avatar { text = name, size = face, custom_image = entry.avatar,
              anchors = { center_in = true } } },
          draw.text { text = name, font_weight = function() return s.current() and 700 or 400 end,
            elide = "right" } }
      end
    end,
    session = function(t)
      return ui.Row { anchors = { center_in = true }, gap = 6, align = "center",
        draw.icon("desktop_windows", 16, H.dim),
        draw.text { text = function() return t.session_name end, color = H.dim, font_size = theme.size.small },
        draw.icon("expand_more", 16, H.dim) }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
