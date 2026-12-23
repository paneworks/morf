-- The pixel skin.
return {
  api = 1, id = "pixel", name = "Pixel", extends = "base",
  about = "Quiet greys, thin lines and pixel lettering for what is large",
  palette = "skins.pixel.palette",
  tokens = "skins.pixel.tokens",
  -- Colours fade and pages slide, nothing pours or bounces.
  motion = "skins.adwaita.motion",
  -- Translucent colours mix as a browser mixes them.
  blend = "srgb",
}
