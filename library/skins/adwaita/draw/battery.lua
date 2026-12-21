-- The adwaita skin's battery (lib.kit.battery): a thin outlined body with
-- its nub joined on, and the level inset in it.
local ui = require("morf.ui")
local battery = require("lib.kit.battery")

return function(S, theme, draw)
  function S.battery(spec, look)
    local H = spec.size or 16
    local STROKE, NUB = math.max(1, H / 10), math.max(2, math.floor(H / 6))
    local BODY_W, R = 2 * H - NUB - 1, math.max(2, H / 6)
    local PAD = STROKE + math.max(1, math.floor(H / 12))
    local INNER_W, INNER_H = BODY_W - 2 * PAD, H - 2 * PAD
    return battery.glyph(spec, theme, draw, look, {
      height = H, body_w = BODY_W, pad = PAD, inner_w = INNER_W, inner_h = INNER_H, least = 2, frame_alpha = 0.85,
      edged = true,
      body = {
        ui.SdfShape { shape = "box", width = BODY_W, height = H, radius = R },
        ui.SdfShape { shape = "box", x = STROKE, y = STROKE, width = BODY_W - 2 * STROKE, height = H - 2 * STROKE,
          radius = R - STROKE, operation = "subtract" },
        ui.SdfShape { shape = "box", x = BODY_W, y = H * 0.3, width = NUB, height = H * 0.4,
          top_right_radius = NUB / 2, bottom_right_radius = NUB / 2, top_left_radius = 0, bottom_left_radius = 0 },
      },
      cells = { ui.SdfShape { shape = "box", x = PAD, y = PAD, width = INNER_W, height = INNER_H,
        radius = math.max(1, R - PAD) } },
    })
  end
end
