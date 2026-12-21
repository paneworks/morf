-- Lattice: a whole skin in Lua over base. Its buttons, toggles and panels
-- are hexagonal plates, a distance function written in WGSL with a Lua
-- twin that decides where a press lands.
return {
  api = 1, id = "lattice", name = "Lattice", about = "hexagonal plates from a shape written in WGSL",
  palette = "skins.lattice.palette",
  tokens = "skins.lattice.tokens",
  motion = "skins.lattice.motion",
  draw = { "skins.lattice.draw" },
}
