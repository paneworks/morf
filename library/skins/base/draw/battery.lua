-- The base skin's battery (lib.kit.battery): a rounded body filled as a
-- track, its nub, and the level over it.
local ui = require("morf.ui")
local battery = require("lib.kit.battery")

return function(S, theme, draw)
  function S.battery(spec, look)
    local H = spec.size or 16
    local NUB, PAD = math.max(2, math.floor(H / 8)), math.max(2, math.floor(H / 8))
    local BODY_W, R = 2 * H - NUB - 1, math.max(2, math.floor(H / 5))
    local INNER_W, INNER_H = BODY_W - 2 * PAD, H - 2 * PAD
    return battery.glyph(spec, theme, draw, look, {
      height = H, body_w = BODY_W, pad = PAD, inner_w = INNER_W, inner_h = INNER_H, least = 2, frame_alpha = 0.22,
      edged = true,
      body = {
        ui.SdfShape { shape = "box", width = BODY_W, height = H, radius = R },
        ui.SdfShape { shape = "box", x = BODY_W + 1, y = H / 3, width = NUB, height = H / 3, radius = NUB / 2 },
      },
      cells = { ui.SdfShape { shape = "box", x = PAD, y = PAD, width = INNER_W, height = INNER_H,
        radius = math.max(1, R - PAD) } },
    })
  end
end
