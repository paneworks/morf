-- The base skin's kit maker: its drawings and motion verbs over a tokens
-- table, a kit (contract.lua) every package is made with. `make` options:
-- `variant`, `accent`, `reduced_motion`, `font`, `name`, `use` (false:
-- define without switching), `tokens`, `extend` (more `(S, theme, draw)`
-- files), `motion` (verbs over base's), `blend`, `names` (`M.named`), `P` (a
-- function giving the palette, for a host that owns the colours), `after`
-- (`(S, theme, draw)` files run last, past the disabled fade: a host's own
-- drawings, whole).
local morf = require("morf")
local tokens = require("skins.base.tokens")
local contract = require("lib.kit.contract")

local M = { tokens = tokens, VARIANTS = tokens.VARIANTS }

-- The drawings (draw/), the helpers first, the motion verbs after them.
local HELPERS = { "text", "containers" }
local FILES = { "display", "press", "range", "plane", "selection", "popup", "text_field",
  "scroll", "collection", "disclosure", "drag", "navigation", "shell", "composites", "canvas", "dock" }

--- `(variant, accent)` to a tokens table's palette in morf colours, with an
--- accent's colours (or the table's `finish`); high contrast keeps its own.
function M.palettes(tok)
  local converted = {}
  return function(variant, accent)
    local key = variant .. ":" .. (accent or "") .. ":" .. (tok.palette_key and tok.palette_key() or "")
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

-- Each role in a palette without roles: a name, or a function of it.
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

-- Role `name` in palette `p` of a tokens table.
local function role_in(tok, p, name)
  local from = tok.palette_has_roles and name or ROLES[name]
  if type(from) == "function" then return from(p) end
  return p[from]
end

--- `palette` with each colour name in `names` holding its role's colour.
function M.named(palette, tok, names)
  local done = {}
  return function(variant, accent)
    local p = palette(variant, accent)
    if not done[p] then
      local out = {}
      for k, v in pairs(p) do out[k] = v end
      for name, role in pairs(names) do out[name] = role_in(tok, p, role) end
      done[p] = out
    end
    return done[p]
  end
end

--- The variant the style manager resolves (lib.kit.style).
function M.preferred() return require("lib.kit.style").variant() end

function M.make(options)
  options = options or {}
  local tok = options.tokens or tokens
  local palette = tok == tokens and M.palette or M.palettes(tok)
  if options.names and next(options.names) then palette = M.named(palette, tok, options.names) end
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
  if options.P then
    theme.P = options.P
  elseif fixed then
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
  for _, after in ipairs(options.after or {}) do after(S, theme, draw) end

  -- The contract's tokens: each colour and role a binding of the live palette.
  local colors, roles = {}, {}
  for _, name in ipairs(contract.tokens.colors) do
    colors[name] = function() return theme.P()[name] end
  end
  for _, name in ipairs(contract.tokens.roles) do
    roles[name] = function() return role_in(tok, theme.P(), name) end
  end
  local kit = {
    skins = S, theme = theme, variant = fixed or "auto", palette = palette, motion = draw.motion,
    tokens = { colors = colors, roles = roles, space = tok.space, type = tok.type, shape = tok.shape,
      motion = theme.motion, extra = theme.extra },
    blend = options.blend,
  }

  local name = options.name or "default"
  function kit.use(spread)
    local skin = require("lib.kit.skin")
    skin.define(name, { skins = kit.skins, motion = options.motion })
    skin.use(name, true, spread)
  end
  if options.use ~= false then kit.use() end
  return kit
end

return M
