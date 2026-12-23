-- The pixel skin.
return {
  api = 1, id = "pixel", name = "Pixel", extends = "base",
  about = "Stepped corners, dithered fades and motion made of pixels",
  palette = "skins.pixel.palette",
  tokens = "skins.pixel.tokens",
  motion = "skins.pixel.motion",
  -- Translucent colours mix as a browser mixes them.
  blend = "srgb",
  draw = { "skins.pixel.draw.press", "skins.pixel.draw.range", "skins.pixel.draw.shell",
    "skins.pixel.draw.readings" },
}
