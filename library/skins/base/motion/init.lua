-- The base skin's motion verbs (lib.kit.motion), one file per group, each
-- a function of the kit's theme, its drawing helpers and the verbs table.
--
--     local verbs = require("skins.base.motion")(theme, draw)
local GROUPS = { "flow", "press", "popup", "reveal", "swap", "change", "cover", "gesture", "field" }

return function(theme, draw)
  local verbs = {}
  for _, group in ipairs(GROUPS) do require("skins.base.motion." .. group)(theme, draw, verbs) end
  return verbs
end
