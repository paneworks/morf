-- The pixel skin.
return {
  api = 1, id = "pixel", name = "Pixel", extends = "base",
  about = "Crisp keys, bitmap type and icons, all in 2 px cells",
  palette = "skins.pixel.palette",
  tokens = "skins.pixel.tokens",
  motion = "skins.pixel.motion",
  -- Translucent colours mix as a browser mixes them.
  blend = "srgb",
  draw = { "skins.pixel.draw.icons", "skins.pixel.draw.press", "skins.pixel.draw.fields", "skins.pixel.draw.popup",
    "skins.pixel.draw.window", "skins.pixel.draw.shell", "skins.pixel.draw.desktop", "skins.pixel.draw.session",
    "skins.pixel.draw.marks", "skins.pixel.draw.battery" },
}
