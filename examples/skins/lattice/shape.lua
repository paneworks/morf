-- The lattice plate: a hexagon filling its box, flat along the top and
-- bottom, its ends pointed `slant` px in. Registered for SdfShape layers
-- (ui.sdf_shape) in WGSL, with its Lua twin for input regions and for
-- where a press lands.
local morf = require("morf")
local ui = require("morf.ui")

local M = { NAME = "lattice_hex" }

--- The signed distance from the box's centre at (x, y), negative inside.
function M.distance(x, y, half_width, half_height, slant)
  local k = slant / math.max(half_height, 0.001)
  local ax, ay = math.abs(x), math.abs(y)
  return math.max(ay - half_height, (ax + ay * k - half_width) / math.sqrt(1 + k * k))
end

ui.sdf_shape(M.NAME, {
  wgsl = [[
    let q = abs(p);
    let k = slant / max(half.y, 0.001);
    return max(q.y - half.y, (q.x + q.y * k - half.x) / sqrt(1.0 + k * k));
  ]],
  params = { slant = 12 },
  cpu = function(x, y, params) return M.distance(x, y, params.half_width, params.half_height, params.slant) end,
})

--- Whether (x, y), from the top left of a `width` x `height` box, is in
--- the box but off the hexagon.
function M.outside(x, y, width, height, slant)
  if x < 0 or y < 0 or x > width or y > height then return false end
  return M.distance(x - width / 2, y - height / 2, width / 2, height / 2, slant) > 0
end

--- The input region of a hexagon in `box` (`{ x, y, width, height, slant }`).
function M.region(box)
  return morf.window.region { shape = M.NAME, x = box.x or 0, y = box.y or 0, width = box.width,
    height = box.height, slant = box.slant or box.height * 0.35 }
end

return M
