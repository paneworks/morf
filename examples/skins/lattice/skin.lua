-- Lattice: a whole skin in Lua over base. Its buttons, toggles and panels
-- are hexagonal plates, a distance function written in Lua that draws them
-- and decides where a press lands.
return {
  api = 1, id = "lattice", name = "Lattice", about = "hexagonal plates from a shape written in Lua",
  palette = "skins.lattice.palette",
  tokens = "skins.lattice.tokens",
  draw = { "skins.lattice.draw" },
}
