-- The material skin: halo's Material You style.
return {
  api = 1, id = "material", name = "Material", extends = "base",
  about = "Material You colours and fluid shapes",
  palette = "skins.material.palette",
  tokens = "skins.material.tokens",
  motion = "skins.material.motion",
  -- halo mixes translucent colours as a browser does.
  blend = "srgb",
  draw = { "skins.material.draw.icons", "skins.material.draw.press", "skins.material.draw.shell", "skins.material.draw.desktop", "skins.material.draw.marks", "lib.kit.draw.details" },
}
