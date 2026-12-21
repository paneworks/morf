-- The default kit's looks for what a composite adds over its parts: a
-- boxed-list row's press (lib.kit.composites.rows: a wash under the
-- pointer and the keyboard's ring, the row's own content over it), and the
-- kit's own composites, which draw themselves over their archetype and
-- take only the keyboard's ring from the skin.
local ui = require("morf.ui")
local native = require("morf.kit.native")

-- Slots that are builders, not nodes.
local BUILDERS = { item = true, place = true, container = true }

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
      background = ui.Rect { anchors = { fill = true }, radius = 0,
        color = function()
          local p = P()
          if listed() then return fade(p.window_fg, t.down and math.max(0, p.wash.active - p.wash.hover) or 0) end
          if t.down then return fade(p.window_fg, p.wash.active) end
          return t.hovered and fade(p.window_fg, p.wash.hover) or fade(p.window_fg, 0)
        end, behavior = { color = draw.quick() } },
      indicator = draw.ring(t, 0),
    }
  end

  -- A composite that draws itself: every slot of `archetype` an empty
  -- item over the whole control, and in `ring` the keyboard's ring, its
  -- corners `spec.ring_radius`.
  local function own(archetype, ring)
    return function(t, spec)
      local slots = {}
      for _, name in ipairs(native.slots(archetype)) do
        if name == ring then slots[name] = draw.ring(t, spec.ring_radius or 0)
        elseif not BUILDERS[name] then slots[name] = ui.Item { anchors = { fill = true } } end
      end
      return slots
    end
  end
  S.chip = own("Press", "indicator")
  S.drop_zone = own("Press", "indicator")
  S.floating_button = own("Press", "indicator")
  S.accordion = own("Disclosure")
  S.rating = own("Range", "background")
  S.range_slider = own("Range")
  S.pin_input = own("TextField")
  S.stepper = own("Selection")
  S.menu_bar = own("Selection")
  S.bar_chart = own("Selection")
end
