-- The installed theme's tokens (contract.lua, `tokens`), for what is built
-- the same in every theme -- the composites, the shell group -- to read.
--
--     local tokens = require("lib.kit.tokens")
--     ui.Rect { color = tokens.color("card_bg"), radius = tokens.shape("card_radius") }
--     ui.Text { color = tokens.role("ink_dim") }
--     widgets.label { text = "Title", font_size = tokens.type("title_2").size }
--
-- The theme is `require("kit")`; with none installed, the default kit's.
-- `color` and `role` return bindings, so a theme that follows the
-- desktop's light or dark preference is followed; the others return the
-- value. A colour is asked for by role (contract.lua, `roles`) or by a
-- vocabulary's name (`vocabularies`): a kit's own colour of that name,
-- else the role the name stands for. A kit with no roles answers each
-- with its colour standing for it, else the base palette's.
local contract = require("lib.kit.contract")

local M = {}

local WINDOWS = contract.vocabularies.windows.colors
local ROLE = {}
for _, name in ipairs(contract.tokens.roles) do ROLE[name] = true end
-- A role's colour in a kit with no roles: the first contract colour the
-- windows vocabulary maps onto it.
local FROM = {}
for _, name in ipairs(contract.tokens.colors) do
  local role = WINDOWS[name]
  if role and not FROM[role] then FROM[role] = name end
end

local fallback
-- The installed kit; else the default one, put in use only when no skin is.
local function kit()
  -- Read first: a binding follows every skin put in use.
  local current = require("lib.kit.skin").current()
  local ok, k = pcall(require, "kit")
  if ok and type(k) == "table" and k.tokens then return k end
  if current == "" then return require("lib.kit.skins.default").kit end
  fallback = fallback or require("lib.kit.skins.default").make { use = false }
  return fallback
end

local function value(v) if type(v) == "function" then return v() end return v end

local bases = {}
-- The base palette's roles for the scheme in use.
local function base_roles()
  local style = require("lib.kit.style")
  local key = (style.dark() and "dark" or "light") .. (style.high_contrast() and "+" or "")
  bases[key] = bases[key] or require("skins.base.palette") { dark = style.dark(), strong = style.high_contrast() }
  return bases[key]
end

-- A role: the kit's, else (a kit with none) its colour standing for it,
-- else the base palette's.
local function role_of(tokens, name)
  if tokens.roles then return value(tokens.roles[name]) end
  local from = FROM[name] and tokens.colors and value(tokens.colors[FROM[name]])
  if from ~= nil then return from end
  return base_roles()[name]
end

-- A colour by vocabulary name or role, nil when the kit has neither.
local function resolve(tokens, name)
  local c = value(tokens.colors and tokens.colors[name])
  if c ~= nil then return c end
  if ROLE[name] then return role_of(tokens, name) end
  if WINDOWS[name] then return role_of(tokens, WINDOWS[name]) end
  for _, vocabulary in ipairs(require("lib.kit.skin").vocabularies()) do
    local role = vocabulary.names[name]
    if role then return role_of(tokens, role) end
  end
end

--- The installed theme's tokens table.
--- The kit in use, whose tokens these are: `require("kit")`, else the
--- default kit.
function M.kit() return kit() end

function M.all() return kit().tokens end

--- A colour token as a binding: `tokens.color("accent_bg")`, by a
--- vocabulary's name or a role; `alpha` (0..1) takes it at that opacity.
function M.color(name, alpha)
  return function()
    local c = resolve(kit().tokens, name)
    if c == nil then error("no colour token " .. tostring(name), 2) end
    if alpha then return c:alpha(alpha) end
    return c
  end
end

--- A colour role as a binding: `tokens.role("ink_dim")`.
function M.role(name, alpha)
  return function()
    local c = ROLE[name] and role_of(kit().tokens, name)
    if not c then error("no colour role " .. tostring(name), 2) end
    if alpha then return c:alpha(alpha) end
    return c
  end
end

--- A type token: `{ size, weight, family }`.
function M.type(name) return kit().tokens.type[name] end

--- A shape token: a radius in px or an opacity.
function M.shape(name) return kit().tokens.shape[name] end

--- A space token: a spacing step or a height, in px.
function M.space(name)
  local space = kit().tokens.space
  return space and space[name]
end

--- One of the kit's own choices (`tokens.extra`), nil when it makes none.
function M.extra(name)
  local extra = kit().tokens.extra
  return extra and extra[name]
end

--- `props` of a `ui.Text` or `ui.TextInput` set in the kit's faces, for a
--- skin that sets them itself (`tokens.extra.fit_text`), and given back.
function M.fit_text(props)
  local fit = M.extra("fit_text")
  if fit then fit(props) end
  return props
end

--- A `ui.Text` of `props` in the kit's faces.
function M.text(props)
  if props.font_family == nil then props.font_family = M.type("body").family end
  return require("morf.ui").Text(M.fit_text(props))
end

--- The ink of an entry that may be the chosen one, as a binding: the
--- accent's while `chosen()` in a kit that fills what is chosen with the
--- accent (`tokens.extra.group.solid`), else `plain()` or the window's, at
--- `alpha`. A sidebar list whose delegate wears it says so with
--- `chosen_ink = true`, and gets the solid plate.
function M.chosen_ink(chosen, alpha, plain)
  local on = M.role("accent_ink", alpha and math.max(alpha, 0.8))
  plain = plain or M.color("window_fg", alpha)
  return function()
    local group = M.extra("group")
    if group and group.solid and chosen() then return on() end
    return plain()
  end
end

--- How thick a rule between two things is, in px: the `stroke` token's.
function M.hairline()
  local stroke = M.shape("stroke")
  return type(stroke) == "table" and math.max(1, math.floor(stroke.width or 1)) or 1
end

--- A motion token: a spring's `{ mass, damping, stiffness }`, a duration
--- in ms, or the easing's name.
function M.motion(name) return kit().tokens.motion[name] end

return M
