-- The default kit: a complete Adwaita-like (GNOME HIG) theme, so an
-- application needs none of its own. Its tokens (contract.lua, `tokens`)
-- and a skin for every archetype, display widget and editor archetype.
--
--     local default = require("lib.kit.skins.default")
--     package.loaded.kit = default.make { variant = "dark" }   -- or "light", "high_contrast"
--     -- or simply: package.loaded.kit = default.kit
--
-- `make(options)`: `variant` ("dark", "light", "high_contrast"; left out,
-- the style manager's, lib.kit.style, followed live), `accent` (a named
-- accent; left out, the style manager's), `reduced_motion` (default the
-- appearance's, lib.kit.appearance: every duration 0, springs instant),
-- `font`, `name` (the skin theme's name,
-- "default"), `use` (false: define the skins without switching to them;
-- `kit.use()` switches later), `tokens` (another tokens table in place of
-- tokens.lua: a kit built on this one, lib.kit.skins.adwaita), `extend` (a
-- list of skin files run after these, each `(S, theme, draw)`). `M.kit` is
-- the default instance, made the first time it is read.
--
-- The skins are assembled from one file per concern below, each a
-- function of `(S, theme, draw)` that adds skins to `S`; `draw` is the skin's
-- own drawing helpers, shared between the files and given to no one else.
local morf = require("morf")
local tokens = require("skins.base.tokens")
local contract = require("lib.kit.contract")

local M = { tokens = tokens, VARIANTS = tokens.VARIANTS }

-- The base skin's drawings (library/skins/base/draw), in order: the helpers
-- the motion verbs and later files draw with come first; the motion verbs
-- (library/skins/base/motion) load after them.
local HELPERS = { "text", "containers" }
local FILES = { "display", "press", "range", "plane", "selection", "popup", "text_field",
  "scroll", "collection", "disclosure", "drag", "navigation", "shell", "composites", "canvas", "dock" }

--- The palette reader of a tokens table: `(variant, accent)` to a variant's
--- palette as morf colours, with a named accent's colours (lib.kit.style)
--- in place of blue's when `accent` is given; high contrast keeps its own.
--- A table with `finish(palette, accent_bg, style)` derives its colours
--- itself.
function M.palettes(tok)
  local converted = {}
  return function(variant, accent)
    local key = variant .. ":" .. (accent or "")
    if not converted[key] then
      local src = assert(tok.palettes[variant], "unknown variant " .. tostring(variant))
      local out = {}
      for k, v in pairs(src) do out[k] = type(v) == "string" and morf.color(v) or v end
      local style = require("lib.kit.style")
      if tok.finish then
        tok.finish(out, accent and style.accent_color(accent) or nil, style)
      elseif accent and variant ~= "high_contrast" then
        out.accent_bg = style.accent_color(accent)
        out.accent = style.rgba_to_standalone(out.accent_bg, out.dark)
        out.focus = out.dark and out.accent or out.accent_bg
      end
      converted[key] = out
    end
    return converted[key]
  end
end

--- A variant's palette of the default tokens (`M.palettes`).
M.palette = M.palettes(tokens)

-- A colour at `share` of its own opacity.
local function faint(c, share) return c:alpha((c.a or 1) * share) end

-- Each colour role (contract.lua, `roles`) as these palettes hold it: a
-- palette name, or a function of the palette.
local ROLES = {
  surface = "window_bg", surface_content = "view_bg", surface_side = "sidebar_bg", surface_raised = "card_bg",
  surface_float = "popover_bg", surface_top = "dialog_bg",
  surface_inverse = function(p) return p.tooltip_bg or (p.strong and p.window_fg or morf.color("#000000"):alpha(0.82)) end,
  ink = "window_fg", ink_dim = "dim_fg", ink_faint = function(p) return faint(p.window_fg, 0.5) end,
  ink_inverse = function() return morf.color("#ffffff") end,
  line = "border", line_strong = function(p) return faint(p.window_fg, 0.5) end,
  track = "track", knob = "knob", focus = "focus",
  accent_fill = "accent_bg", accent_ink = "accent_fg", accent_text = "accent",
  accent_soft = function(p) return p.accent_bg:alpha(0.25) end, accent_soft_ink = "accent",
  good = "success_bg", good_ink = "success_fg", good_text = "success",
  warn = "warning_bg", warn_ink = "warning_fg", warn_text = "warning",
  bad = "destructive_bg", bad_ink = "destructive_fg", bad_text = "destructive",
  info = "info_bg", info_ink = "accent_fg", info_text = "info",
  shade = "shade", scrim = function() return morf.color("#00000052") end,
}

--- The variant the style manager resolves (lib.kit.style: the desktop's
--- preference and the application's override; read in a binding, it is
--- followed).
function M.preferred() return require("lib.kit.style").variant() end

function M.make(options)
  options = options or {}
  local tok = options.tokens or tokens
  local palette = tok == tokens and M.palette or M.palettes(tok)
  local fixed = options.variant
  if fixed == "auto" or fixed == "" then fixed = nil end
  if fixed then palette(fixed) end
  local style = require("lib.kit.style")
  local function accent() return options.accent or style.accent_asked() or tok.default_accent end
  local reduced = options.reduced_motion
  if reduced == nil then reduced = require("lib.kit.appearance").reduced() end
  local theme = {
    variant = fixed, reduced = reduced,
    size = tok.size, font = options.font or tok.font, mono = tok.mono, icon_font = tok.icon_font,
    radius = tok.radius, PAD = tok.PAD, GAP = tok.GAP, type = tok.type, shape = tok.shape,
    control_height = tok.control_height, ease = tok.ease, duration = tok.duration(reduced), extra = tok.extra or {},
    motion = tok.motion(reduced),
  }
  if fixed then
    theme.P = function() return palette(fixed, accent()) end
  else
    theme.P = function() return palette(M.preferred(), accent()) end
  end

  local S, draw = {}, {}
  for _, file in ipairs(HELPERS) do require("skins.base.draw." .. file)(S, theme, draw) end
  require("lib.kit.motion").attach(theme, draw)
  for _, file in ipairs(FILES) do require("skins.base.draw." .. file)(S, theme, draw) end
  for _, extend in ipairs(options.extend or {}) do extend(S, theme, draw) end
  local press = {}
  for _, entry in ipairs(contract.archetypes.Press.widgets) do press[#press + 1] = entry.name end
  require("lib.kit.archetypes.press").fade(S, press, 0.5)

  -- The contract's tokens: each colour and role a binding of the live palette.
  local colors, roles = {}, {}
  for _, name in ipairs(contract.tokens.colors) do
    colors[name] = function() return theme.P()[name] end
  end
  for _, name in ipairs(contract.tokens.roles) do
    local from = tok.palette_has_roles and name or ROLES[name]
    roles[name] = type(from) == "function" and function() return from(theme.P()) end
      or function() return theme.P()[from] end
  end
  local kit = {
    skins = S, theme = theme, variant = fixed or "auto", palette = palette, motion = draw.motion,
    tokens = { colors = colors, roles = roles, space = tok.space, type = tok.type, shape = tok.shape,
      motion = theme.motion, extra = theme.extra },
  }

  local name = options.name or "default"
  --- Makes this kit's skins the ones every control draws with.
  function kit.use()
    local skin = require("lib.kit.skin")
    skin.define(name, { skins = kit.skins })
    skin.use(name)
  end
  if options.use ~= false then kit.use() end
  return kit
end

setmetatable(M, { __index = function(t, key)
  if key == "kit" then
    local kit = M.make()
    rawset(t, "kit", kit)
    return kit
  end
end })

return M
