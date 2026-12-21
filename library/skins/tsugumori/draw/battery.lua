-- The tsugumori skin's battery (lib.kit.battery): an instrument's square
-- hairline frame and a row of cells the level wipes across.
local ui = require("morf.ui")
local battery = require("lib.kit.battery")

return function(S, theme, draw)
  function S.battery(spec, look)
    local H = spec.size or 16
    local NUB, STROKE, CELLS, GAP = 2, 1, 5, 1
    local BODY_W, PAD = 2 * H - NUB - 1, STROKE + 1
    local INNER_W, INNER_H = BODY_W - 2 * PAD, H - 2 * PAD
    local CELL_W = (INNER_W - (CELLS - 1) * GAP) / CELLS
    local cells = {}
    for i = 1, CELLS do
      cells[i] = ui.SdfShape { shape = "box", x = PAD + (i - 1) * (CELL_W + GAP), y = PAD, width = CELL_W, height = INNER_H }
    end
    local inset = math.floor(H / 4)
    return battery.glyph(spec, theme, draw, look, {
      height = H, body_w = BODY_W, pad = PAD, inner_w = INNER_W, inner_h = INNER_H, least = CELL_W, frame_alpha = 0.7,
      cells = cells,
      body = {
        ui.SdfShape { shape = "box", width = BODY_W, height = H },
        ui.SdfShape { shape = "box", x = STROKE, y = STROKE, width = BODY_W - 2 * STROKE, height = H - 2 * STROKE,
          operation = "subtract" },
        ui.SdfShape { shape = "box", x = BODY_W + 1, y = inset, width = NUB, height = H - 2 * inset },
      },
    })
  end
end
