-- Skins: how a theme draws the archetypes and display widgets. A theme's
-- `skins` are keyed by widget (`button`) or archetype (`Press`): a function
-- of the live state giving its slots, or one function per slot; a display
-- widget's is a function of its spec. A slot comes from the first theme
-- along `extends` that fills it for the widget, then for the archetype,
-- then from the chain's `defaults`; one given as a function is built when
-- first needed. `motion` replaces verbs (lib.kit.motion); see docs/UI.md.
local M = {}

local themes = {}
local chains = {}
local current = morf.signal("kit.skin.theme", "")
-- Every live control, so a theme switch can reach it.
local live = setmetatable({}, { __mode = "k" })
local switch_listeners = {}

--- Defines (or replaces) a theme's skins.
function M.define(name, theme, options)
  theme = theme or {}
  chains = {}
  themes[name] = {
    skins = theme.skins or {},
    defaults = theme.defaults or {},
    motion = theme.motion or {},
    extends = options and options.extends or theme.extends,
  }
end

local vocabularies, vocabulary_order = {}, {}

--- Registers a vocabulary: `widgets`, `names` (colour name to role) and
--- `draw` (default drawings, module names or `(S, theme, draw)` functions).
function M.vocabulary(name, spec)
  if vocabularies[name] == nil then vocabulary_order[#vocabulary_order + 1] = name end
  spec = spec or {}
  vocabularies[name] = { name = name, widgets = spec.widgets or {}, names = spec.names or {}, draw = spec.draw or {} }
end

--- The registered vocabularies, in the order they came.
function M.vocabularies()
  local out = {}
  for i, name in ipairs(vocabulary_order) do out[i] = vocabularies[name] end
  return out
end

-- morf's own: core (archetypes, display widgets) and windows (composites).
do
  local contract = require("lib.kit.contract")
  local function names(...)
    local out = {}
    for _, list in ipairs { ... } do
      for _, entry in ipairs(list) do out[#out + 1] = entry.name end
    end
    return out
  end
  local core = names(contract.display)
  for name, archetype in pairs(contract.archetypes) do
    core[#core + 1] = name
    for _, entry in ipairs(archetype.widgets) do core[#core + 1] = entry.name end
  end
  table.sort(core)
  M.vocabulary("core", { widgets = core })
  M.vocabulary("windows", { widgets = names(contract.composites, contract.shell),
    names = contract.vocabularies.windows.colors })
end

--- The theme whose skins draw now ("" before any `use`).
function M.current() return current:get() end

--- Whether a theme is defined.
function M.has(name) return themes[name] ~= nil end

--- The theme and those it extends, nearest first (kept until a define).
local function chain(name)
  local kept = chains[name]
  if kept then return kept end
  local out, seen, from = {}, {}, name
  while name and themes[name] and not seen[name] do
    seen[name] = true
    out[#out + 1] = themes[name]
    name = themes[name].extends
  end
  chains[from] = out
  return out
end

-- The keys a build keeps a skin's result under, by depth along the chain.
local WIDGET_KEY, ARCHETYPE_KEY = {}, {}
for depth = 1, 16 do WIDGET_KEY[depth], ARCHETYPE_KEY[depth] = "w" .. depth, "a" .. depth end

--- A control's slots, `{ [slot] = node }`: `t` its live state, `spec` its
--- settings, `node` the control, `send` an event to its archetype.
function M.build(widget, archetype, slots, t, spec, theme, node, send)
  local themes_chain = chain(theme or current:get())
  local built, made = {}, {}
  local function from(skin, slot, key)
    if type(skin) == "table" then
      local fill = skin[slot]
      return fill and fill(t, spec, node, send) or nil
    elseif type(skin) == "function" then
      if made[key] == nil then made[key] = skin(t, spec, node, send) or false end
      return made[key] and made[key][slot] or nil
    end
  end
  for _, slot in ipairs(slots) do
    local filled
    for depth, theme_entry in ipairs(themes_chain) do
      filled = from(theme_entry.skins[widget], slot, WIDGET_KEY[depth] or "w" .. depth)
        or (widget ~= archetype and from(theme_entry.skins[archetype], slot, ARCHETYPE_KEY[depth] or "a" .. depth)) or nil
      if filled then break end
    end
    if not filled then
      for _, theme_entry in ipairs(themes_chain) do
        local defaults = theme_entry.defaults[archetype]
        if defaults and defaults[slot] then filled = defaults[slot](t, spec, node, send) break end
      end
    end
    built[slot] = filled
  end
  local kept = {}
  for _, node in pairs(built) do kept[node] = true end
  for _, result in pairs(made) do
    if result then
      for _, node in pairs(result) do
        if not kept[node] and type(node) ~= "function" then require("morf.ui").destroy(node, true) end
      end
    end
  end
  return built
end

-- The default kit's skins, for an entry a theme leaves out.
local fallback

--- The first skin entry `name` along the current chain, else the default kit's.
function M.find(name)
  if current:get() == "" then local _ = require("lib.kit.skins.default").kit end
  for _, theme_entry in ipairs(chain(current:get())) do
    local found = theme_entry.skins[name]
    if found ~= nil then return found end
  end
  fallback = fallback or require("lib.kit.skins.default").make { use = false }.skins
  return fallback[name]
end

--- The first motion verb `name` along the current chain, or nil.
function M.verb(name)
  for _, theme_entry in ipairs(chain(current:get())) do
    local found = theme_entry.motion[name]
    if found ~= nil then return found end
  end
end

--- Draws display widget `widget` with the current theme's skin of that name.
function M.draw(widget, spec)
  local draw = M.find(widget)
  if type(draw) ~= "function" then error("no skin draws `" .. tostring(widget) .. "`", 2) end
  return draw(spec or {})
end

--- Registers a live control: `rebuild()` is called on a theme switch.
function M.track(control, rebuild) live[control] = rebuild end
function M.untrack(control) live[control] = nil end

--- Registers `fn(name)` called when `M.use` switches the active theme.
function M.on_switch(fn) switch_listeners[#switch_listeners + 1] = fn end

--- Switches theme: every live control rebuilds its slots (`again`: even
--- when it is the theme in use, redefined). `spread`: `batch` controls a
--- timer apart, so no one handler runs out, then `done()`.
function M.use(name, again, spread)
  if themes[name] == nil then error("no skins defined for theme `" .. tostring(name) .. "`", 2) end
  local done = spread and spread.done or function() end
  if current:get() == name and not again then return done() end
  current:set(name)
  for _, fn in ipairs(switch_listeners) do
    local ok, problem = pcall(fn, name)
    if not ok then morf.log("warn", "kit.skin: switch listener failed: " .. tostring(problem)) end
  end
  local controls = {}
  for control in pairs(live) do controls[#controls + 1] = control end
  if not spread then
    for _, control in ipairs(controls) do live[control]() end
    return done()
  end
  local i = 0
  local function batch()
    local last = math.min(#controls, i + (spread.batch or 16))
    while i < last do
      i = i + 1
      local rebuild = live[controls[i]]
      local ok, problem = pcall(rebuild or function() end)
      if not ok then morf.log("warn", "kit.skin: a control did not rebuild: " .. tostring(problem)) end
    end
    if i < #controls then morf.time.timer(1, batch, false) else done() end
  end
  batch()
end

--- How many live controls a switch rebuilds.
function M.tracked()
  local n = 0
  for _ in pairs(live) do n = n + 1 end
  return n
end

return M
