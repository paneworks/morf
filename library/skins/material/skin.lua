-- The material skin: halo's Material You style.
return {
  api = 1, id = "material", name = "Material", extends = "base",
  about = "Material You colours and fluid shapes",
  palette = "skins.material.palette",
  tokens = "skins.material.tokens",
  motion = "skins.material.motion",
  draw = { "skins.halo.press", "skins.halo.marks", "skins.halo.details" },
}
