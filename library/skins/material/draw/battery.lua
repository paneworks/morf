-- The material skin's battery (lib.kit.battery): a rounded hairline body
-- and nub, the level a rounded fill inside it.
local ui = require("morf.ui")
local battery = require("lib.kit.battery")

return function(S, theme, draw)
  function S.battery(spec, look)
    local H = spec.size or 16
    local NUB, STROKE = math.max(2, math.floor(H / 7)), math.max(1.5, H / 11)
    local BODY_W, R = 2 * H - NUB - 1, math.floor(H / 4)
    local PAD = STROKE + 1
    local INNER_W, INNER_H = BODY_W - 2 * PAD, H - 2 * PAD
    return battery.glyph(spec, theme, draw, look, {
      height = H, body_w = BODY_W, pad = PAD, inner_w = INNER_W, inner_h = INNER_H, least = 2, frame_alpha = 0.62,
      body = {
        ui.SdfShape { shape = "box", width = BODY_W, height = H, radius = R },
        ui.SdfShape { shape = "box", x = STROKE, y = STROKE, width = BODY_W - 2 * STROKE, height = H - 2 * STROKE,
          radius = R - STROKE, operation = "subtract" },
        ui.SdfShape { shape = "box", x = BODY_W + 1, y = H / 4, width = NUB, height = H / 2,
          top_right_radius = NUB, bottom_right_radius = NUB, top_left_radius = 0, bottom_left_radius = 0 },
      },
      cells = { ui.SdfShape { shape = "box", x = PAD, y = PAD, width = INNER_W, height = INNER_H,
        radius = math.max(1, R - PAD) } },
    })
  end
end
