-- The probe's tokens: one monospace face for every class, no radius
-- anywhere.
local base = require("skins.base.tokens")

local M = setmetatable({}, { __index = base })

M.font = "DejaVu Sans Mono, Liberation Mono, monospace"
M.mono = M.font

M.type = {}
for class, face in pairs(base.type) do
  local own = {}
  for k, v in pairs(face) do own[k] = v end
  own.family = M.font
  M.type[class] = own
end

M.radius = {}
for name in pairs(base.radius) do M.radius[name] = 0 end
M.shape = {}
for name, v in pairs(base.shape) do M.shape[name] = name:match("radius$") and 0 or v end

return M
