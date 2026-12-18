-- Skin packages (PLAN.md §3.2, §3.3): a folder `skins/<id>/` on any module
-- root, its manifest `skin.lua`, made into a kit by the base skin's maker.
--
--     local packages = require("lib.kit.skin_package")
--     packages.list()                      -- { { id, name, about, path, problem }, ... }
--     local kit = packages.make("adwaita", { variant = "dark" })
--     packages.refused("broken")           -- why it fell back to base, or nil
--
-- A manifest: `api` (1), `id` (its folder's name), `name`, `about` (one
-- line on its look), `morf` (a
-- requirement on the engine), `extends` (default "base"), `palette` (a
-- module: inputs to every role, as skins.base.palette), `tokens` (a module
-- whose fields stand over its parent's; `extra`, `space`, `type` and
-- `shape` key by key), `motion` (a module of the verbs it replaces, each
-- `(base, ...)`), `draw` (modules, each `(S, theme, draw)`, run after its
-- parent's), `names` (per vocabulary, a colour name onto a role), `blend`
-- and `contrast` (an ink onto the lowest ratio the package accepts for it,
-- under `morf check --skin`'s).
local morf = require("morf")
local contract = require("lib.kit.contract")

local M = { API = 1 }

local GROUPS = { extra = true, space = true, type = true, shape = true }
local ROLE = {}
for _, name in ipairs(contract.tokens.roles) do ROLE[name] = true end

local refusals = {}

local function needs(value, kind) return value == nil or type(value) == kind end

--- The manifest of `id`, checked on its own; nil and why it is refused.
function M.manifest(id)
  if type(id) ~= "string" or not id:match("^[%w_%-]+$") then return nil, "not a package id: " .. tostring(id) end
  local ok, m = pcall(require, "skins." .. id .. ".skin")
  if not ok then return nil, "its manifest did not load: " .. tostring(m) end
  if type(m) ~= "table" then return nil, "its manifest returns " .. type(m) .. ", not a table" end
  if m.api ~= M.API then return nil, ("it is written for skin api %s; this morf reads %d"):format(tostring(m.api), M.API) end
  if m.id ~= id then return nil, ("its manifest says id %q in the folder %q"):format(tostring(m.id), id) end
  if m.morf ~= nil then
    local fine, met = pcall(morf.satisfies, m.morf)
    if not fine then return nil, "its morf requirement does not read: " .. tostring(met) end
    if not met then return nil, ("it needs morf %s; this is %s"):format(m.morf, morf.version) end
  end
  for field, kind in pairs { name = "string", about = "string", extends = "string", palette = "string",
    tokens = "string", motion = "string", draw = "table", names = "table", blend = "string", contrast = "table" } do
    if not needs(m[field], kind) then return nil, ("its %s is a %s, not a %s"):format(field, type(m[field]), kind) end
  end
  for ink, ratio in pairs(m.contrast or {}) do
    if not ROLE[ink] or type(ratio) ~= "number" then return nil, "its contrast maps " .. tostring(ink) .. " to no ratio" end
  end
  for _, map in pairs(m.names or {}) do
    if type(map) ~= "table" then return nil, "its names are not tables per vocabulary" end
    for name, role in pairs(map) do
      if not ROLE[role] then return nil, ("it names %s onto %s, which is not a role"):format(tostring(name), tostring(role)) end
    end
  end
  return m
end

--- The manifests from `id` up to base, nearest first; nil and why.
function M.chain(id)
  local list, seen, at = {}, {}, id
  while true do
    if seen[at] then return nil, "its extends chain loops at " .. at end
    seen[at] = true
    local m, why = M.manifest(at)
    if not m then return nil, at == id and why or ("its parent %s is refused: %s"):format(at, why) end
    list[#list + 1] = m
    if at == "base" then return list end
    at = m.extends or "base"
  end
end

--- Every package on the module roots, the first root's for each id, by id.
function M.list()
  local found, out = {}, {}
  for _, root in ipairs(morf.module_roots()) do
    local paths = morf.fs.glob(root .. "/skins/*/skin.lua") or {}
    table.sort(paths)
    for _, path in ipairs(paths) do
      local id = path:match("/skins/([^/]+)/skin%.lua$")
      if id and not found[id] then
        found[id] = true
        local m, problem = M.chain(id)
        out[#out + 1] = { id = id, name = m and m[1].name or id, about = m and m[1].about, path = path,
          problem = problem }
      end
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

local function copy(into, from)
  for k, v in pairs(from or {}) do into[k] = v end
  return into
end

-- The tokens of a package over its parent's.
local function over(parent, own)
  local out = copy({}, own)
  for group in pairs(GROUPS) do
    if type(own[group]) == "table" and type(parent[group]) == "table" then
      out[group] = copy(copy({}, parent[group]), own[group])
    end
  end
  return setmetatable(out, { __index = parent })
end

-- Each verb over the one below it: a verb's `base` is its parent's.
local function stack(verbs, own)
  for name, fn in pairs(own) do
    if type(fn) ~= "function" then
      verbs[name] = fn
    else
      local under = verbs[name]
      verbs[name] = under and function(base, ...)
        return fn(function(...) return under(base, ...) end, ...)
      end or fn
    end
  end
end

--- What a package makes, merged along its chain: `tokens`, `motion`,
--- `draw`, `names`, `blend`, `chain` (ids, nearest first); nil and why.
function M.load(id)
  local chain, why = M.chain(id)
  if not chain then return nil, why end
  local tokens = require("skins.base.tokens")
  local base_tokens = tokens
  local verbs, draw, names, blend = {}, {}, {}, nil
  for i = #chain, 1, -1 do
    local m = chain[i]
    if m.id ~= "base" then
      if m.tokens then tokens = over(tokens, require(m.tokens)) end
      if m.palette then
        local palettes, finish, key = base_tokens.grown(require(m.palette))
        tokens = over(tokens, { palettes = palettes, finish = finish, palette_key = key, palette_has_roles = true })
      end
      for _, file in ipairs(m.draw or {}) do draw[#draw + 1] = require(file) end
    end
    if m.motion then stack(verbs, require(m.motion)) end
    for _, map in pairs(m.names or {}) do copy(names, map) end
    blend = m.blend or blend
  end
  local ids = {}
  for i, m in ipairs(chain) do ids[i] = m.id end
  return { id = id, name = chain[1].name or id, chain = ids, tokens = tokens, motion = verbs, draw = draw,
    names = names, blend = blend }
end

-- The drawings after base's (PLAN.md §3.7): each vocabulary's defaults,
-- then the chain's; a widget base alone drew yields to its archetype when
-- the chain redraws that; `fallbacks` gets each vocabulary widget the
-- chain left to its vocabulary's default.
local function drawings(loaded, fallbacks)
  local skin = require("lib.kit.skin")
  local after_base, after_vocabularies = {}, {}
  local steps = { function(S) copy(after_base, S) end }
  for _, vocabulary in ipairs(skin.vocabularies()) do
    for _, file in ipairs(vocabulary.draw) do steps[#steps + 1] = type(file) == "string" and require(file) or file end
  end
  steps[#steps + 1] = function(S) copy(after_vocabularies, S) end
  for _, file in ipairs(loaded.draw) do steps[#steps + 1] = file end
  steps[#steps + 1] = function(S)
    for name, archetype in pairs(contract.archetypes) do
      if S[name] ~= after_vocabularies[name] then
        for _, entry in ipairs(archetype.widgets) do
          local widget = entry.name
          if widget ~= name and S[widget] ~= nil and S[widget] == after_base[widget] then S[widget] = nil end
        end
      end
    end
    for _, vocabulary in ipairs(skin.vocabularies()) do
      if vocabulary.name ~= "core" and #vocabulary.draw > 0 then
        for _, widget in ipairs(vocabulary.widgets) do
          if S[widget] == after_vocabularies[widget] then fallbacks[#fallbacks + 1] = vocabulary.name .. "." .. widget end
        end
      end
    end
  end
  return steps
end

local function build(id, options)
  local loaded, why = M.load(id)
  if not loaded then return nil, why end
  local made = copy({}, options)
  made.tokens, made.blend, made.names = options.tokens or loaded.tokens, loaded.blend, loaded.names
  made.motion = next(loaded.motion) and loaded.motion or nil
  loaded.fallbacks = {}
  made.extend = drawings(loaded, loaded.fallbacks)
  for _, extend in ipairs(options.extend or {}) do made.extend[#made.extend + 1] = extend end
  made.name = options.name or (id == "base" and "default" or id)
  made.use = false
  local fine, kit = pcall(require("skins.base.kit").make, made)
  if not fine then return nil, "it did not build: " .. tostring(kit) end
  local problems = require("lib.kit.check").kit(kit, { composites = options.check_composites == true })
  if #problems > 0 then return nil, "it fails the kit check: " .. table.concat(problems, "; ") end
  kit.package = loaded
  return kit
end

--- A kit of package `id`, made with the base kit maker's options
--- (skins.base.kit); a package refused falls back to base, and why is kept.
function M.make(id, options)
  options = options or {}
  local kit, why = build(id, options)
  if not kit then
    refusals[id] = why
    morf.log.warn(("skin %s is refused, base stands in: %s"):format(id, why))
    kit = assert(build("base", options))
  else
    refusals[id] = nil
  end
  if options.use ~= false then kit.use() end
  return kit
end

--- A kit of package `id`, or nil and why; nothing stands in.
function M.try(id, options)
  options = options or {}
  local kit, why = build(id, options)
  refusals[id] = why
  if kit and options.use ~= false then kit.use() end
  return kit, why
end

--- Why package `id` was last refused, or nil.
function M.refused(id) return refusals[id] end

return M
