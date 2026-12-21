-- The adwaita skin: libadwaita's palette, type, shapes and subtle motion.
return {
  api = 1, id = "adwaita", name = "Adwaita", extends = "base",
  tokens = "skins.adwaita.tokens",
  motion = "skins.adwaita.motion",
  draw = { "skins.adwaita.draw.icons", "skins.adwaita.draw.press", "skins.adwaita.draw.fields",
    "skins.adwaita.draw.popup", "skins.adwaita.draw.chrome", "skins.adwaita.draw.window", "skins.adwaita.draw.shell",
    "skins.adwaita.draw.desktop", "skins.adwaita.draw.battery" },
  blend = "srgb",
  -- libadwaita's own: white on its blue accent and on its green success.
  contrast = { accent_ink = 3.75, good_ink = 2.25 },
}
