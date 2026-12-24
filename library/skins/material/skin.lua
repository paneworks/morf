-- The material skin: Material 3 Expressive, after halo's Material You.
return {
  api = 1, id = "material", name = "Material", extends = "base",
  about = "Material 3 Expressive tones, liquid shapes and springs",
  palette = "skins.material.palette",
  tokens = "skins.material.tokens",
  motion = "skins.material.motion",
  -- halo mixes translucent colours as a browser does.
  blend = "srgb",
  draw = { "skins.material.draw.press", "skins.material.draw.range", "skins.material.draw.text_field",
    "skins.material.draw.collection", "skins.material.draw.popup", "skins.material.draw.window",
    "skins.material.draw.shell", "skins.material.draw.controls", "skins.material.draw.desktop",
    "skins.material.draw.marks", "skins.material.draw.readings", "skins.material.draw.disclosure",
    "skins.material.draw.battery" },
}
