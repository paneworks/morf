-- The adwaita kit: the default kit's skins on libadwaita's own tokens
-- (tokens.lua: its stylesheet's colours, radii, type scale and heights).
--
--     package.loaded.kit = require("lib.kit.skins.adwaita").make { variant = "light" }
--     -- or simply: package.loaded.kit = require("lib.kit.skins.adwaita").kit
--
-- `make(options)` takes the default kit's options (`variant`: "light",
-- "dark", "high_contrast", "high_contrast_dark"; left out, the style
-- manager's), its skin theme named "adwaita". The kit's `blend` is
-- "srgb": its inks carry alpha and mix as GTK mixes them, so a surface it
-- draws on wants `blend = kit.blend` (lib.kit.app's windows take it).
local default = require("lib.kit.skins.default")
local tokens = require("lib.kit.skins.adwaita.tokens")

local M = { tokens = tokens, VARIANTS = tokens.VARIANTS }

--- A variant's palette as morf colours (the default kit's `palette`).
M.palette = default.palettes(tokens)

function M.make(options)
  local merged = {}
  for k, v in pairs(options or {}) do merged[k] = v end
  merged.tokens = tokens
  merged.name = merged.name or "adwaita"
  local kit = default.make(merged)
  kit.blend = "srgb"
  return kit
end

setmetatable(M, { __index = function(t, key)
  if key == "kit" then
    local kit = M.make()
    rawset(t, "kit", kit)
    return kit
  end
end })

return M
