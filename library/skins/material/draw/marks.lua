-- The material skin's marks, halo's Material You: the header bar carries
-- two soft waves of the primary and the tertiary at its middle.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade = theme.P, draw.fade

  -- A wave's outline across `w` by `h`, `phase` along it, closed at the bottom.
  local function wave(w, h, phase)
    local out = { ("M0 %.1f"):format(h) }
    for i = 0, 48 do
      local x = w * i / 48
      local y = h - math.sin(i / 48 * math.pi) * h * (0.42 + 0.22 * math.sin(i / 48 * math.pi * 3 + phase))
      out[#out + 1] = ("L%.1f %.1f"):format(x, y)
    end
    out[#out + 1] = ("L%.1f %.1f Z"):format(w, h)
    return table.concat(out, " ")
  end

  --- The header bar's mark, over its ground: `spec.width`, `spec.height`.
  function S.header_mark(spec)
    local size, h = 360, draw.get(spec.height) or 46
    local function x() return math.floor(((draw.get(spec.width) or 600) - size) / 2) end
    return ui.Item { x = x, width = size, height = h, clip = true,
      ui.Path { width = size, height = h, d = wave(size, h, 0), fill_color = function() return fade(P().accent_fill, 0.12) end },
      ui.Path { width = size, height = h, d = wave(size, h, 1.4),
        fill_color = function() return fade(P().tertiary or P().accent_fill, 0.1) end } }
  end
end
