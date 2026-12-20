-- The adwaita kit's tokens: libadwaita's stylesheet (1.10) as the default
-- kit's tokens hold it, every name the same. Colours are its named colours
-- to the alpha; the standalone tones (`accent`, `destructive`, ...) are
-- derived from their grounds in Oklab, as its stylesheet does; high
-- contrast is light or dark with solid borders and stronger dim text.
-- What is not set here is the base skin's (skins.base.tokens).
local base = require("skins.base.tokens")

local M = setmetatable({}, { __index = base })

-- Blue unless another accent is asked for; the palettes hold libadwaita's names only.
M.default_accent = "blue"
M.palette_has_roles = false

local INK_LIGHT, INK_DARK = "#000006cc", "#ffffff"
local WASH = { button = 0.10, hover = 0.07, active = 0.16, selected = 0.10, checked = 0.24, raised_hover = 0.15 }

local light = {
  accent_bg = "#3584e4", accent_fg = "#ffffff",
  destructive_bg = "#e01b24", destructive_fg = "#ffffff",
  success_bg = "#2ec27e", success_fg = "#ffffff",
  warning_bg = "#e5a50a", warning_fg = "#000000cc",
  error_bg = "#e01b24", error_fg = "#ffffff",
  window_bg = "#fafafb", window_fg = INK_LIGHT,
  view_bg = "#ffffff", view_fg = INK_LIGHT,
  headerbar_bg = "#ffffff", headerbar_fg = INK_LIGHT, headerbar_border = INK_LIGHT, headerbar_backdrop = "#fafafb",
  headerbar_shade = "#0000061f", headerbar_darker_shade = "#0000061f",
  sidebar_bg = "#ebebed", sidebar_fg = INK_LIGHT, sidebar_backdrop = "#f2f2f4", sidebar_border = "#00000612",
  sidebar_shade = "#00000612",
  secondary_sidebar_bg = "#f3f3f5", secondary_sidebar_fg = INK_LIGHT, secondary_sidebar_backdrop = "#f6f6fa",
  secondary_sidebar_border = "#00000612", secondary_sidebar_shade = "#00000612",
  card_bg = "#ffffff", card_fg = INK_LIGHT, card_shade = "#00000612",
  dialog_bg = "#fafafb", dialog_fg = INK_LIGHT,
  popover_bg = "#ffffff", popover_fg = INK_LIGHT, popover_shade = "#00000612",
  thumbnail_bg = "#ffffff", thumbnail_fg = INK_LIGHT,
  shade = "#00000612", scrollbar_outline = "#ffffff",
  active_toggle_bg = "#ffffff", active_toggle_fg = INK_LIGHT, overview_bg = "#f3f3f5", overview_fg = INK_LIGHT,
  toast_bg = "#505053", tooltip_bg = "#000006cc", tooltip_border = "#ffffff1a",
  border = "#0000061f", dim_fg = "#00000670", info_bg = "#1c71d8", extra_bg = "#9141ac",
  track = "#0000061f", knob = "#ffffff",
  wash = WASH, strong = false, dark = false,
}

local dark = {
  accent_bg = "#3584e4", accent_fg = "#ffffff",
  destructive_bg = "#c01c28", destructive_fg = "#ffffff",
  success_bg = "#26a269", success_fg = "#ffffff",
  warning_bg = "#cd9309", warning_fg = "#000000cc",
  error_bg = "#c01c28", error_fg = "#ffffff",
  window_bg = "#222226", window_fg = INK_DARK,
  view_bg = "#1d1d20", view_fg = INK_DARK,
  headerbar_bg = "#2e2e32", headerbar_fg = INK_DARK, headerbar_border = INK_DARK, headerbar_backdrop = "#222226",
  headerbar_shade = "#0000065c", headerbar_darker_shade = "#00000ce6",
  sidebar_bg = "#2e2e32", sidebar_fg = INK_DARK, sidebar_backdrop = "#28282c", sidebar_border = "#0000065c",
  sidebar_shade = "#00000640",
  secondary_sidebar_bg = "#28282c", secondary_sidebar_fg = INK_DARK, secondary_sidebar_backdrop = "#252529",
  secondary_sidebar_border = "#0000065c", secondary_sidebar_shade = "#00000640",
  card_bg = "#ffffff14", card_fg = INK_DARK, card_shade = "#0000065c",
  dialog_bg = "#36363a", dialog_fg = INK_DARK,
  popover_bg = "#36363a", popover_fg = INK_DARK, popover_shade = "#00000640",
  thumbnail_bg = "#39393d", thumbnail_fg = INK_DARK,
  shade = "#00000640", scrollbar_outline = "#00000cf2",
  active_toggle_bg = "#525258", active_toggle_fg = INK_DARK, overview_bg = "#28282c", overview_fg = INK_DARK,
  toast_bg = "#38383c", tooltip_bg = "#000006cc", tooltip_border = "#ffffff1a",
  border = "#ffffff26", dim_fg = "#ffffff8c", info_bg = "#1c71d8", extra_bg = "#9141ac",
  track = "#ffffff26", knob = "#f2f2f4",
  wash = WASH, strong = false, dark = true,
}

-- High contrast: `--border-opacity` 50%, `--dim-opacity` 90%, troughs at 30%.
local function contrast(from, ink)
  local out = {}
  for k, v in pairs(from) do out[k] = v end
  out.border, out.track = ink .. "80", ink .. "4d"
  out.dim_fg = ink .. "e6"
  out.sidebar_border, out.secondary_sidebar_border, out.headerbar_shade = ink .. "80", ink .. "80", ink .. "80"
  out.card_shade = ink .. "80"
  out.wash = { button = 0.12, hover = 0.14, active = 0.28, selected = 0.18, checked = 0.30, raised_hover = 0.22 }
  out.strong = true
  return out
end

M.palettes = {
  light = light, dark = dark,
  high_contrast = contrast(light, "#000006"), high_contrast_dark = contrast(dark, "#ffffff"),
}
M.VARIANTS = { "dark", "light", "high_contrast", "high_contrast_dark" }

local STANDALONE = { "accent", "destructive", "success", "warning", "error", "info", "extra" }

--- Derives a palette's own tones: the accent's ground (`accent_bg`, a
--- named accent's), each standalone tone from its ground (Oklab lightness
--- at most 0.5 in light, at least 0.85 in dark), the focus ring the
--- accent at half alpha (80% in high contrast).
function M.finish(p, accent_bg, style)
  if accent_bg then p.accent_bg = accent_bg end
  for _, name in ipairs(STANDALONE) do p[name] = style.rgba_to_standalone(p[name .. "_bg"], p.dark) end
  p.focus = p.accent:alpha(p.strong and 0.8 or (p.dark and 0.65 or 0.5))
end

-- ------------------------------------------------------------------ type --

-- The document font at 11 pt, in px; the type classes as its percentages.
local PT = 11 * 96 / 72
local function px(percent) return math.floor(PT * percent + 0.5) / 100 end
local function face(percent, weight, family) return { size = px(percent), weight = weight, family = family or base.font } end

M.size = { small = px(82), smaller = px(91), normal = px(100), larger = px(118), large = px(136), extra = px(181) }
M.type = {
  title_1 = face(181, 800), title_2 = face(136, 800), title_3 = face(136, 700), title_4 = face(118, 700),
  heading = face(100, 700), body = face(100, 400), caption_heading = face(82, 700), caption = face(82, 400),
  monospace = face(100, 400, function()
    -- (The desktop's monospace face, as libadwaita's `.monospace`.)
    local family = require("lib.kit.style").parse_font(require("lib.kit.style").monospace_font_name())
    return family ~= "" and (family .. ", " .. base.mono) or base.mono
  end),
  numeric = { size = px(100), weight = 400, family = base.font, features = { "tnum" } },
}

-- ----------------------------------------------------------------- sizes --

-- Buttons, entries and toggle groups 9 (a toggle in one 6); cards 12;
-- popovers and windows 15; alert dialogs 18.
M.radius = { small = 9, medium = 9, large = 12, window = 15, popover = 15, alert = 18, tooltip = 9, group = 9,
  toggle = 6 }
-- Adwaita's own choices (the default kit's `extra`).
M.extra = { destructive_tint = true, plain_initials = true, recessed_trough = true, icon_weight = 500, icon_scale = 1.2,
  spinner_ink = "window_fg", dot_ink = "window_fg", dropdown_beak = true, switcher_plate = 34, toggle_hairlines = true,
  entry_pencil = true, undershoot_line = true, group = { size = "normal" } }

M.control_height = 34
M.heights = { control = 34, row = 50, header_bar = 47, toolbar = 46 }

-- Round corners (a toggle 6, a button 9, a card 12), smooth edges joined
-- by circular fillets, a hairline, and a card's three-layer shade at its
-- strongest layer.
M.shape = {
  window_radius = 15, dialog_radius = 15, alert_radius = 18, card_radius = 12, button_radius = 9,
  popover_radius = 15, border_opacity = 0.15, dim_opacity = 0.55, disabled_opacity = 0.5, focus_ring_width = 2,
  corner = base.corners("round", { small = 6, medium = 9, large = 12 }), edge = "smooth", edge_grid = 1,
  seam = { profile = "circular", blend = 6 }, stroke = { width = 1 },
  depth = { shadow = base.depth(1, 3, 1, 0.07), glow = base.depth(0, 0, 0, 0), inner = base.depth(0, 0, 0, 0) },
}

return M
