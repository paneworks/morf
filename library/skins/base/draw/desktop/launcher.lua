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
    caption = function(t, spec)
      local pad = spec.padding or 12
      return ui.Item { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.caption_y end, height = function() return t.caption_height end,
        visible = function() return t.caption_height > 0 end }
    end,
    field = function(t, spec)
      local pad = spec.padding or 12
      return draw.surface { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.field_y end, height = spec.field_height or 44, size = "medium", radius = R.medium or 9,
        fill = H.wash(0.08),
        draw.icon("search", 18, H.dim, { anchors = { left = true, vertical_center = true, left_margin = 12 } }) }
    end,
    filters = function(t, spec)
      local pad = spec.padding or 12
      return ui.Item { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.filters_y end, height = function() return t.filters_height end,
        visible = function() return t.filters_height > 0 end }
    end,
    highlight = function(t, spec)
      local pad = spec.padding or 12
      return draw.surface { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.current_y end, height = function() return t.current_height end, size = "medium",
        radius = R.medium or 9,
        visible = function() return t.current > 0 end,
        fill = function() return fade(P().accent_bg, 0.2) end, behavior = { y = H.quick() } }
    end,
    result = function()
      return function(_, entry, s)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true }, size = "medium", radius = R.medium or 9,
            visible = function() return s.hovered() end, fill = H.wash(0.05) },
          draw.app_icon(entry, "apps", 24, H.ink, { anchors = { left = true, vertical_center = true, left_margin = 12 } }),
          draw.lines({ gap = 0,
              anchors = { left = true, right = true, vertical_center = true, left_margin = 48, right_margin = 12 } }, {
            { text = function() local e = s.entry() return tostring(e.title or e.name or "") end, font_weight = 600 },
            { text = function() local e = s.entry() return tostring(e.subtitle or e.description or "") end,
              visible = function() local e = s.entry() return (e.subtitle or e.description) ~= nil end,
              font_size = theme.size.small, color = H.dim } }) }
      end
    end,
    empty = function(t, spec)
      return draw.text { text = spec.empty_text or "No results", color = H.dim, y = function() return t.list_y + 24 end,
        anchors = { horizontal_center = true }, visible = function() return t.empty and t.query ~= "" end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
