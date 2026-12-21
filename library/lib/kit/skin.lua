-- Skins: how a theme draws the archetypes and display widgets. A theme's
-- `skins` are keyed by widget (`button`) or archetype (`Press`): a function
-- of the live state giving its slots, or one function per slot; a display
-- widget's is a function of its spec. A control asks its archetype's entry,
-- through which the widget's own routes as an alias; a slot given as a
-- function is built when first needed. `motion` replaces verbs
-- (lib.kit.motion). A theme is whole: packages inherit
-- (lib.kit.skin_package); see docs/UI.md.
local M = {}

local themes = {}
local current = morf.signal("kit.skin.theme", "")
-- Every live control, so a theme switch can reach it.
local live = setmetatable({}, { __mode = "k" })
local switch_listeners = {}

--- Defines (or replaces) a theme: its `skins` and `motion` verbs.
function M.define(name, theme)
  theme = theme or {}
  themes[name] = { skins = theme.skins or {}, motion = theme.motion or {} }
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
  local core = names(contract.widgets.display)
  for name, archetype in pairs(contract.archetypes()) do
    core[#core + 1] = name
    for _, entry in ipairs(archetype.widgets) do core[#core + 1] = entry.name end
  end
  table.sort(core)
  M.vocabulary("core", { widgets = core })
  M.vocabulary("windows", { widgets = names(contract.composites()),
    names = contract.vocabularies.windows.colors })
end

--- The theme whose skins draw now ("" before any `use`).
function M.current() return current:get() end

--- Whether a theme is defined.
function M.has(name) return themes[name] ~= nil end

-- A theme's skins, none for one not defined.
local function skins_of(name)
  local theme = themes[name]
  return theme and theme.skins or {}
end

-- What draws `widget`: the archetype's entry, a widget's own standing in
-- for it as an alias for that widget only. The second is the archetype's
-- slot table, when it has one, for the slots the alias leaves.
local function drawing(skins, widget, archetype)
  local alias, shared = widget ~= archetype and skins[widget] or nil, skins[archetype]
  if alias == nil then return shared end
  return alias, type(shared) == "table" and shared or nil
end

--- A control's slots, `{ [slot] = node }`: `t` its live state, `spec` its
--- settings, `node` the control, `send` an event to its archetype. Each
--- drawing is made once: a function whole, a slot table slot by slot.
function M.build(widget, archetype, slots, t, spec, theme, node, send)
  local own, rest = drawing(skins_of(theme or current:get()), widget, archetype)
  local whole = type(own) == "function" and own(t, spec, node, send) or nil
  local built = {}
  for _, slot in ipairs(slots) do
    local filled
    if whole then
      filled = whole[slot]
    elseif type(own) == "table" and own[slot] then
      filled = own[slot](t, spec, node, send)
    end
    if not filled and rest and rest[slot] then filled = rest[slot](t, spec, node, send) end
    built[slot] = filled or nil
  end
  -- What a whole drawing made for a slot the archetype lacks.
  for slot, made in pairs(whole or {}) do
    if built[slot] ~= made and type(made) ~= "function" then require("morf.ui").destroy(made, true) end
  end
  return built
end

-- The default kit's skins, for an entry a theme leaves out.
local fallback

--- The current theme's skin entry `name`, else the default kit's.
function M.find(name)
  if current:get() == "" then local _ = require("lib.kit.skins.default").kit end
  local found = skins_of(current:get())[name]
  if found ~= nil then return found end
  fallback = fallback or require("lib.kit.skins.default").make { use = false }.skins
  return fallback[name]
end

--- The current theme's motion verb `name`, or nil.
function M.verb(name)
  local theme = themes[current:get()]
  return theme and theme.motion[name]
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
