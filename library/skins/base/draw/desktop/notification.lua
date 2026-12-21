-- The base skin's notification card (the Notification archetype): a card,
-- a red edge on a critical one, the app's icon on an accent tint, a close
-- mark, and a hairline running out with its timeout, cut to the card's
-- shape.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade

  S.Notification = {
    background = function(t, _, node)
      return H.ground("card", { control = node, draw.ring(t, R.large or 12, "large")() })
    end,
    urgency = function(t)
      return draw.surface { anchors = { left = true, top = true, bottom = true, top_margin = 10, bottom_margin = 10 },
        width = 3, size = "full", radius = 1.5, z = 1, visible = function() return t.urgency == "critical" end,
        fill = function() return P().destructive_bg end }
    end,
    icon = function(t, spec)
      local size, pad = spec.icon_size or 32, spec.padding or 12
      return draw.surface { x = pad, y = pad, width = size, height = size, size = "full", radius = size / 2, z = 1,
        fill = function() return fade(t.urgency == "critical" and P().destructive_bg or P().accent_bg, 0.18) end,
        draw.icon(spec.icon or "notifications", math.floor(size * 0.56), function()
          return t.urgency == "critical" and P().destructive_bg or P().accent_bg
        end, { anchors = { center_in = true } }) }
    end,
    close = function(t, spec)
      local size, pad = spec.close_size or 24, spec.padding or 12
      return draw.surface { anchors = { top = true, right = true, top_margin = pad - 4, right_margin = pad - 4 },
        width = size, height = size, size = "full", radius = size / 2, z = 1,
        fill = function() return fade(P().window_fg, t.close_hovered and 0.1 or 0) end,
        draw.icon("close", 16, H.dim, { anchors = { center_in = true } }) }
    end,
    progress = function(t, spec, node)
      local function radius()
        local card = draw.surface_of(node)
        local r = card and card.spec.radius
        if r == nil then return draw.corner("large").radius end
        return draw.get(r)
      end
      local bar = ui.SdfShape { shape = "box", operation = "intersect", x = R.large or 12, width = 0, height = 2,
        y = function() return (node.layout_height or 0) - 3 end }
      local field = ui.Sdf(draw.edged { anchors = { fill = true }, z = 1,
        fill_color = function() return fade(P().accent_bg, 0.6) end,
        draw.box({ anchors = { fill = true } }, "large", radius), bar })
      local running
      morf.effect("kit.base.notification.progress." .. tostring(bar), function()
        local ms, total = t.remaining, t.timeout
        local _ = t.serial
        local whole = math.max(0, (node.layout_width or 0) - 2 * (R.large or 12))
        if running then running:stop() running = nil end
        if ms < 0 or total <= 0 then bar.width = 0 return end
        local from = whole * math.min(1, ms / total)
        bar.width = from
        running = morf.animation.play { { node = bar, property = "width", from = from, to = 0, duration = ms,
          easing = draw.timing("countdown").easing } }
      end, { owner = field })
      return field
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
