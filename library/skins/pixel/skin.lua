-- The pixel skin: halo's Pixel.
return {
  api = 1, id = "pixel", name = "Pixel", extends = "base",
  about = "Flat controls, pixel type and mosaic motion",
  palette = "skins.pixel.palette",
  tokens = "skins.pixel.tokens",
  motion = "skins.pixel.motion",
  draw = { "skins.pixel.draw.press", "skins.pixel.draw.popup", "skins.pixel.draw.marks", "skins.halo.details",
    "skins.halo.sprites" },
}
