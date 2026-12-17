-- The tsugumori skin: halo's Tsugumori style.
return {
  api = 1, id = "tsugumori", name = "Tsugumori", extends = "base",
  about = "Instrument panels and precise markings",
  palette = "skins.tsugumori.palette",
  tokens = "skins.tsugumori.tokens",
  draw = { "skins.halo.press", "skins.halo.marks", "skins.halo.details" },
}
