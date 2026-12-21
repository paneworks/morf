-- Lattice's palette: base's, grown from a teal seed unless the appearance
-- names another.
local SEED = "#2a9d8f"

return function(inputs)
  inputs = inputs or {}
  inputs.seed = inputs.seed or SEED
  return require("skins.base.palette")(inputs)
end
