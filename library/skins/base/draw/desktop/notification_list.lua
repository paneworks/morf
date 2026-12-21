-- The base skin's notification centre (the NotificationList archetype): a
-- floating ground, its title, a quiet line while it holds nothing, and the
-- rows it builds (skins/base/draw/desktop/center_rows.lua); and the shell's
-- card, which holds a group of controls.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R = theme.P, theme.radius

  S.NotificationList = {
    background = function() return H.ground("float") end,
    header = function(t, spec)
      local pad = spec.padding or 12
      return draw.text { x = pad, y = pad / 2, height = spec.header_height or 40, vertical_alignment = "center",
        text = spec.title or "Notifications", font_weight = 700, font_size = theme.size.larger }
    end,
    empty = function(t, spec)
      local top = (spec.header_height or 40) + (spec.padding or 12)
      return ui.Column { anchors = { horizontal_center = true }, y = top + 8, gap = 4, align = "center",
        visible = function() return t.count == 0 end,
        draw.icon("notifications_off", 28, H.dim),
        draw.text { text = spec.empty_text or "No Notifications", color = H.dim } }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
  local rows = require("skins.base.draw.desktop.center_rows")(draw, { dim = H.dim, title = function(text)
    return require("lib.kit.widgets").label { text = text(), variant = "heading" }
  end })
  for _, part in ipairs { "section", "group", "undo", "more" } do S.NotificationList[part] = rows[part] end

  --- A card that holds a group of controls: `color` over the card ground.
  function S.shell_card(spec)
    spec = spec or {}
    return draw.surface { anchors = { fill = true }, z = -1, size = "large", radius = R.large or 12,
      fill = function() return spec.color and H.get(spec.color) or P().card_bg end,
      border = { width = function() return P().strong and 2 or 1 end, color = function()
        local p = P()
        if p.strong then return p.border end
        return p.dark and morf.color("#ffffff"):alpha(0.05) or (p.shade or morf.color("#000006")):alpha(0.10)
      end },
      shadow = { blur = 10, offset_y = 2, color = function()
        local p = P()
        return (p.shade or morf.color("#000006")):alpha(p.strong and 0 or (p.dark and 0.30 or 0.10))
      end } }
  end
end
