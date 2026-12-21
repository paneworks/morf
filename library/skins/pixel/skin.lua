-- The pixel skin: halo's Pixel.
return {
  api = 1, id = "pixel", name = "Pixel", extends = "base",
  about = "Flat controls, pixel type and mosaic motion",
  palette = "skins.pixel.palette",
  tokens = "skins.pixel.tokens",
  motion = "skins.pixel.motion",
  -- halo mixes translucent colours as a browser does.
  blend = "srgb",
  draw = { "skins.pixel.draw.icons", "skins.pixel.draw.press", "skins.pixel.draw.popup", "skins.pixel.draw.window",
    "skins.pixel.draw.shell", "skins.pixel.draw.desktop", "skins.pixel.draw.session", "skins.pixel.draw.marks",
    "skins.pixel.draw.battery" },
}
