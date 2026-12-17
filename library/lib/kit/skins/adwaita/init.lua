-- The adwaita kit: the adwaita skin package as a kit; its `blend` is
-- "srgb", which a surface it draws on takes (`blend = kit.blend`).
local tokens = require("skins.adwaita.tokens")

local M = { tokens = tokens, VARIANTS = tokens.VARIANTS }

M.palette = require("skins.base.kit").palettes(tokens)

function M.make(options) return require("lib.kit.skin_package").make("adwaita", options) end

setmetatable(M, { __index = function(t, key)
  if key == "kit" then
    local kit = M.make()
    rawset(t, "kit", kit)
    return kit
  end
end })

return M
