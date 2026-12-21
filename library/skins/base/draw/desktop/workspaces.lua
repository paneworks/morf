-- The base skin's workspace indicator (the Workspaces archetype): a pill
-- ground, the accent travelling to the current workspace, and a dot for
-- each -- full for one with windows, red for one asking for attention.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local function side(spec) return math.min(get(spec.item_width) or 24, get(spec.item_height) or 24) end

  S.Workspaces = {
    background = function(t, spec)
      return draw.surface { anchors = { fill = true }, size = "full",
        radius = function() return (side(spec) + 2 * (spec.padding or 4)) / 2 end, fill = H.wash(0.06) }
    end,
    indicator = function(t, spec)
      return draw.surface { x = function() return t.current_x end, y = function() return t.current_y end,
        width = function() return t.current_width end, height = function() return t.current_height end,
        size = "full", radius = function() return side(spec) / 2 end,
        visible = function() return t.current > 0 end,
        fill = function() return P().accent_bg end, behavior = { x = H.quick(), y = H.quick() } }
    end,
    item = function()
      return function(_, s)
        return draw.surface { anchors = { center_in = true }, width = 8, height = 8, size = "full", radius = 4, z = 1,
          fill_motion = H.quick(), fill = function()
            local p = P()
            if s.current() then return p.accent_fg end
            if s.target() then return p.accent_bg end
            if s.urgent() then return p.destructive_bg end
            return fade(p.window_fg, s.occupied() and 0.9 or (s.hovered() and 0.55 or 0.3))
          end }
      end
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
