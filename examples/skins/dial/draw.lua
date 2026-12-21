-- The dial's drawings. Loading them registers its Range
-- (skins.dial.range) over morf-kit's for the process; a scale is then a
-- dial: its track a field (ui.Sdf) of a round body and a pip at the
-- value's angle, outlined by the focus ring while the keyboard holds it,
-- and the value written beside it.
local ui = require("morf.ui")

require("lib.kit.archetype").define("Range", require("skins.dial.range"))

local SIZE = 64

return function(S, theme, draw)
  local P = theme.P

  function S.scale(t, spec)
    local digits = math.max(0, math.floor(tonumber(spec.digits) or 0))
    local function pip()
      local turn, r = math.rad(t.angle or -135), SIZE / 2 - 11
      return SIZE / 2 + r * math.sin(turn) - 5, SIZE / 2 - r * math.cos(turn) - 5
    end
    local face = ui.Sdf { width = SIZE, height = SIZE, fill_color = "transparent",
      stroke_alignment = "inside",
      stroke_width = function() return t.visual_focus and 2 or 1 end,
      stroke_color = function() return t.visual_focus and P().focus or P().border end,
      ui.SdfShape { id = "dial-body", shape = "circle", anchors = { fill = true },
        fill_color = function() return t.hovered and P().view_bg:mix(P().window_fg, 0.06) or P().view_bg end },
      ui.SdfShape { id = "dial-pip", shape = "circle", width = 10, height = 10,
        x = function() return (pip()) end, y = function() return select(2, pip()) end,
        fill_color = function() return P().accent_bg end },
    }
    return {
      background = ui.Item { width = SIZE, height = SIZE },
      track = face,
      value_label = draw.text { x = SIZE + 12, y = SIZE / 2 - 10,
        text = function() return ("%." .. digits .. "f"):format(t.value or 0) end },
    }
  end
end
