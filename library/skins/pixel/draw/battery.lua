-- The pixel skin's battery (lib.kit.battery): a frame one grid cell thick,
-- the level filled in whole cells, every field drawn on the grid.
local ui = require("morf.ui")
local battery = require("lib.kit.battery")

return function(S, theme, draw)
  function S.battery(spec, look)
    local G = theme.shape and theme.shape.edge_grid or 2
    local function snap(v) return math.max(G, math.floor(v / G + 0.5) * G) end
    local H = spec.size or 16
    local BODY_W, PAD = 2 * H - 2 * G, 2 * G
    local INNER_W, INNER_H = BODY_W - 2 * PAD, H - 2 * PAD
    local NUB_H = snap(H / 2)
    return battery.glyph(spec, theme, draw, look, {
      height = H, body_w = BODY_W, pad = PAD, inner_w = INNER_W, inner_h = INNER_H, least = G, snap = snap,
      frame_alpha = 0.9, edged = true,
      body = {
        ui.SdfShape { shape = "box", width = BODY_W, height = H },
        ui.SdfShape { shape = "box", x = G, y = G, width = BODY_W - 2 * G, height = H - 2 * G, operation = "subtract" },
        ui.SdfShape { shape = "box", x = BODY_W + G, y = (H - NUB_H) / 2, width = G, height = NUB_H },
      },
      cells = { ui.SdfShape { shape = "box", x = PAD, y = PAD, width = INNER_W, height = INNER_H } },
    })
  end
end
