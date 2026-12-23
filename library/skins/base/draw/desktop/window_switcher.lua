-- The base skin's window switcher (the WindowSwitcher archetype): a
-- floating ground, an accent frame travelling to the current window, each
-- window's icon and app, and the current one's title under them.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade

  S.WindowSwitcher = {
    background = function() return H.ground("float", { radius = (R.large or 12) + 6 }) end,
    highlight = function(t, spec)
      return draw.surface { x = function() return t.current_x - 4 end, y = function() return t.current_y - 4 end,
        width = function() return t.current_width + 8 end, height = function() return t.current_height + 8 end,
        size = "large", radius = R.large or 12, visible = function() return t.current > 0 end,
        fill = function() return fade(P().accent_bg, 0.18) end,
        border = { width = 2, color = function() return P().accent_bg end },
        behavior = { x = H.quick(), y = H.quick(), width = H.quick(), height = H.quick() } }
    end,
    item = function(t, spec)
      local w = spec.item_width or 120
      return function(_, entry, s)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true }, size = "large", radius = R.large or 12, fill = H.wash(0.06),
            visible = function() return s.hovered() and not s.current() end },
          ui.Column { anchors = { center_in = true }, gap = 8, align = "center",
            draw.app_icon(entry, "web_asset", 48, H.ink),
            draw.text { text = tostring(entry.app or entry.title or ""), width = w - 16, elide = "right",
              horizontal_alignment = "center", font_size = theme.size.small, color = H.dim } } }
      end
    end,
    title = function(t, spec)
      local pad = spec.padding or 16
      if spec.title_height == 0 then return ui.Item {} end
      return draw.text { anchors = { left = true, right = true, bottom = true, left_margin = pad, right_margin = pad },
        height = spec.title_height or 32, horizontal_alignment = "center", vertical_alignment = "center",
        elide = "right", font_weight = 600, text = function() return t.title end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
