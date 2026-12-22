-- The lattice plate: a hexagon filling its box, flat along the top and
-- bottom, its ends pointed `slant` px in. One distance function in Lua,
-- registered for SdfShape layers (ui.sdf_shape): morf compiles it for the
-- GPU and runs the same for input regions and for where a press lands.
local morf = require("morf")
local ui = require("morf.ui")

local M = { NAME = "lattice_hex" }

ui.sdf_shape(M.NAME, {
  params = { slant = 12 },
  lua = [[
    function distance(p, half, slant)
      local q = abs(p)
      local k = slant / max(half.y, 0.001)
      return max(q.y - half.y, (q.x + q.y * k - half.x) / sqrt(1 + k * k))
    end
  ]],
})

--- The input region of a hexagon in `box` (`{ x, y, width, height, slant }`).
function M.region(box)
  return morf.window.region { shape = M.NAME, x = box.x or 0, y = box.y or 0, width = box.width,
    height = box.height, slant = box.slant or box.height * 0.35 }
end

return M
