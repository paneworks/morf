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
-- accent; left out, the style manager's), `reduced_motion` (default `morf.prefers.reduced_motion`: every
-- duration 0, springs instant), `font`, `name` (the skin theme's name,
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
local tokens = require("lib.kit.skins.default.tokens")
local contract = require("lib.kit.contract")

local M = { tokens = tokens, VARIANTS = tokens.VARIANTS }

-- In order: the helpers the later files draw with come first.
local FILES = { "text", "liquid", "containers", "display", "press", "range", "plane", "selection", "popup", "text_field",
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

local function prefers(field)
  local ok, value = pcall(function() return morf.prefers and morf.prefers[field] end)
  if ok then return value end
  return nil
end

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
  local function accent() return options.accent or style.accent() end
  local reduced = options.reduced_motion
  if reduced == nil then reduced = prefers("reduced_motion") == true end
  local theme = {
    variant = fixed, reduced = reduced,
    size = tok.size, font = options.font or tok.font, mono = tok.mono, icon_font = tok.icon_font,
    radius = tok.radius, PAD = tok.PAD, GAP = tok.GAP, type = tok.type, shape = tok.shape,
    control_height = tok.control_height, ease = tok.ease, duration = tok.duration(reduced),
    motion = tok.motion(reduced),
  }
  if fixed then
    theme.P = function() return palette(fixed, accent()) end
  else
    theme.P = function() return palette(M.preferred(), accent()) end
  end

  local S, draw = {}, {}
  for _, file in ipairs(FILES) do require("lib.kit.skins.default." .. file)(S, theme, draw) end
  for _, extend in ipairs(options.extend or {}) do extend(S, theme, draw) end
  local press = {}
  for _, entry in ipairs(contract.archetypes.Press.widgets) do press[#press + 1] = entry.name end
  require("lib.kit.archetypes.press").fade(S, press, 0.5)

  -- The contract's tokens: each colour a binding of the live palette.
  local colors = {}
  for _, name in ipairs(contract.tokens.colors) do
    colors[name] = function() return theme.P()[name] end
  end
  local kit = {
    skins = S, theme = theme, variant = fixed or "auto", palette = palette,
    tokens = { colors = colors, type = tok.type, shape = tok.shape, motion = theme.motion },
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
