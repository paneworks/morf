-- The adwaita skin: libadwaita's palette, type and shapes, and its own
-- choices (`extra`), over the base skin's drawings.
return {
  api = 1, id = "adwaita", name = "Adwaita", extends = "base",
  tokens = "skins.adwaita.tokens",
  blend = "srgb",
  -- libadwaita's own: white on its blue accent and on its green success.
  contrast = { accent_ink = 3.75, good_ink = 2.25 },
}
