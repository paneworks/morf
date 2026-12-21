-- Dusk's tokens over adwaita's: plum grounds and an amber accent in its
-- light and dark palettes (whatever accent the desktop asks for),
-- chamfered corners and seams, and the notch its button plate takes.
local adwaita = require("skins.adwaita.tokens")
local base = require("skins.base.tokens")

local M = {}

local function over(palette, own)
  local out = {}
  for k, v in pairs(palette) do out[k] = v end
  for k, v in pairs(own) do out[k] = v end
  return out
end

local LIGHT = {
  accent_bg = "#b5461d", accent_fg = "#ffffff",
  window_bg = "#f7f1f5", view_bg = "#fdf9fb", card_bg = "#fffbfd", dialog_bg = "#f7f1f5", popover_bg = "#fffbfd",
  headerbar_bg = "#efe4ec", headerbar_backdrop = "#f7f1f5", sidebar_bg = "#eadde7", sidebar_backdrop = "#f1e8ee",
}
local DARK = {
  accent_bg = "#b9541c", accent_fg = "#ffffff",
  window_bg = "#231a26", view_bg = "#1c1520", dialog_bg = "#35293a", popover_bg = "#35293a",
  headerbar_bg = "#2f2433", headerbar_backdrop = "#231a26", sidebar_bg = "#2c2131", sidebar_backdrop = "#271d2b",
}

M.default_accent = false
M.palettes = {
  light = over(adwaita.palettes.light, LIGHT), dark = over(adwaita.palettes.dark, DARK),
  high_contrast = adwaita.palettes.high_contrast, high_contrast_dark = adwaita.palettes.high_contrast_dark,
}

M.shape = {
  corner = base.corners("chamfer", { small = 6, medium = 8, large = 10 }),
  seam = { profile = "chamfer", blend = 4 },
}
M.extra = { plate_notch = 10 }

return M
