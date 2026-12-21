-- The base skin's launcher (the Launcher archetype): a floating ground, the
-- query's box with its search icon, a wash travelling to the current
-- result, each result's icon, title and subtitle, and a line when nothing
-- is found.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade

  S.Launcher = {
    background = function() return H.ground("float") end,
    field = function(t, spec)
      local pad = spec.padding or 12
      return draw.surface { anchors = { left = true, right = true, top = true, left_margin = pad, right_margin = pad,
          top_margin = pad }, height = spec.field_height or 44, size = "medium", radius = R.medium or 9,
        fill = H.wash(0.08),
        draw.icon("search", 18, H.dim, { anchors = { left = true, vertical_center = true, left_margin = 12 } }) }
    end,
    highlight = function(t, spec)
      local pad = spec.padding or 12
      return draw.surface { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.current_y end, height = spec.row_height or 44, size = "medium", radius = R.medium or 9,
        visible = function() return t.current > 0 end,
        fill = function() return fade(P().accent_bg, 0.2) end, behavior = { y = H.quick() } }
    end,
    result = function(t, spec)
      local row = spec.row_height or 44
      return function(_, entry, s)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true }, size = "medium", radius = R.medium or 9,
            visible = function() return s.hovered() end, fill = H.wash(0.05) },
          draw.icon(entry.icon or "apps", 24, H.ink, { x = 12, y = (row - 24) / 2 }),
          ui.Column { x = 48, anchors = { vertical_center = true }, gap = 0,
            draw.text { text = tostring(entry.title or entry.name or ""), font_weight = 600, elide = "right" },
            (entry.subtitle or entry.description) and draw.text { text = tostring(entry.subtitle or entry.description),
              font_size = theme.size.small, color = H.dim, elide = "right" } or ui.Item {} } }
      end
    end,
    empty = function(t, spec)
      local top = (spec.padding or 12) + (spec.field_height or 44) + (spec.spacing or 8)
      return draw.text { text = spec.empty_text or "No results", color = H.dim, y = top + 24,
        anchors = { horizontal_center = true }, visible = function() return t.empty and t.query ~= "" end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
