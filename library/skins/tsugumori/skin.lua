-- The tsugumori skin: halo's Tsugumori style.
return {
  api = 1, id = "tsugumori", name = "Tsugumori", extends = "base",
  about = "Instrument panels and precise markings",
  palette = "skins.tsugumori.palette",
  tokens = "skins.tsugumori.tokens",
  motion = "skins.tsugumori.motion",
  -- halo mixes translucent colours as a browser does.
  blend = "srgb",
  draw = { "skins.tsugumori.draw.icons", "skins.tsugumori.draw.press", "skins.tsugumori.draw.popup",
    "skins.tsugumori.draw.chrome", "skins.tsugumori.draw.window", "skins.tsugumori.draw.shell",
    "skins.tsugumori.draw.desktop", "skins.tsugumori.draw.session", "skins.tsugumori.draw.marks",
    "skins.tsugumori.draw.details", "skins.tsugumori.draw.range", "skins.tsugumori.draw.disclosure",
    "skins.tsugumori.draw.battery" },
}
