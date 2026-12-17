-- The default kit: the base skin package as a kit (lib.kit.skin_package);
-- `make` takes skins.base.kit's options, `M.kit` is made when first read.
local base = require("skins.base.kit")
local tokens = require("skins.base.tokens")

local M = { tokens = tokens, VARIANTS = tokens.VARIANTS, palettes = base.palettes, palette = base.palette,
  preferred = base.preferred }

function M.make(options) return require("lib.kit.skin_package").make("base", options) end

setmetatable(M, { __index = function(t, key)
  if key == "kit" then
    local kit = M.make()
    rawset(t, "kit", kit)
    return kit
  end
end })

return M
