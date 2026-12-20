-- Conformance: a theme against the contract (contract.lua).
--
-- `check.kit(kit)` lists what the theme lacks: a token of every group
-- (`kit.tokens.colors.<name>` and the type, shape and motion ones), a skin
-- for every archetype (`kit.skins.<Archetype>`, a function of the state or
-- a table of one per slot) and for every display widget
-- (`kit.skins.<widget>`, a function of the spec), and -- the library's own
-- -- a module for every composite and shell widget. Only entries at or
-- below the contract's `stage` are due, unless `options.stage` says
-- otherwise. `check.editor(kit)` lists what it lacks of the editor group,
-- which a theme may skip. Both return a list of problems, empty when all
-- is well. `check.adwaita(kit)` reports libadwaita's coverage
-- (lib.kit.adwaita). `morf::testing::check_kit` runs them inside a loaded
-- configuration.

local contract = require("lib.kit.contract")
local M = {}

local function is_skin(v) return type(v) == "function" or type(v) == "table" end

--- What `kit` lacks, as messages. `options.stage`: the stage to hold it to.
function M.kit(kit, options)
  if type(kit) ~= "table" then
    return { "the kit is not a table (got " .. type(kit) .. ")" }
  end
  local stage = options and options.stage or contract.stage
  local problems = {}
  local tokens = type(kit.tokens) == "table" and kit.tokens or {}
  for group, names in pairs(contract.tokens) do
    local have = type(tokens[group]) == "table" and tokens[group] or {}
    for _, name in ipairs(names) do
      if have[name] == nil and contract.token_due(group, name, stage) then
        problems[#problems + 1] = ("token %s.%s is missing"):format(group, name)
      end
    end
  end
  local skins = type(kit.skins) == "table" and kit.skins or {}
  for name in pairs(contract.archetypes) do
    if not is_skin(skins[name]) then problems[#problems + 1] = ("archetype %s: kit.skins.%s is missing"):format(name, name) end
  end
  for _, entry in ipairs(contract.display) do
    if type(skins[entry.name]) ~= "function" and contract.due(entry, stage) then
      problems[#problems + 1] = ("display %s: kit.skins.%s is missing"):format(entry.name, entry.name)
    end
  end
  if not options or options.composites ~= false then
    local composites = require("lib.kit.composites")
    for _, group in ipairs { "composites", "shell" } do
      for _, entry in ipairs(contract[group]) do
        if not composites.has(entry.name) and contract.due(entry, stage) then
          problems[#problems + 1] = ("%s %s: lib.kit.composites.%s is missing"):format(group, entry.name, entry.name)
        end
      end
    end
  end
  table.sort(problems)
  return problems
end

--- The vocabulary widgets (other than core's) a package's kit leaves to
--- their vocabulary's default drawing, as `vocabulary.widget`: information,
--- not problems (lib.kit.skin_package).
function M.fallbacks(kit)
  local package = type(kit) == "table" and kit.package or nil
  return package and package.fallbacks or {}
end

--- What `kit` lacks of the editor group (Canvas and Dock), as messages.
function M.editor(kit)
  local skins = type(kit) == "table" and type(kit.skins) == "table" and kit.skins or {}
  local problems = {}
  for name in pairs(contract.editor) do
    if not is_skin(skins[name]) then problems[#problems + 1] = ("editor %s: kit.skins.%s is missing"):format(name, name) end
  end
  table.sort(problems)
  return problems
end

--- How many names the contract has due, and how many of them `kit`
--- lacks; the editor group's apart.
function M.summary(kit, options)
  local stage = options and options.stage or contract.stage
  local due = 0
  for _, group in ipairs { "display", "composites", "shell" } do
    for _, entry in ipairs(contract[group]) do
      if contract.due(entry, stage) then due = due + 1 end
    end
  end
  for group, names in pairs(contract.tokens) do
    for _, name in ipairs(names) do if contract.token_due(group, name, stage) then due = due + 1 end end
  end
  for _ in pairs(contract.archetypes) do due = due + 1 end
  local editor = 0
  for _ in pairs(contract.editor) do editor = editor + 1 end
  return { due = due, missing = #M.kit(kit, options), editor = editor, editor_missing = #M.editor(kit),
    stage = stage }
end

-- Whether `path` (`module.field`) names something that is there.
local function reachable(path)
  local module, field = path:match("^(.*)%.([^.]+)$")
  if not module then return false end
  local ok, loaded = pcall(require, module)
  return ok and type(loaded) == "table" and loaded[field] ~= nil
end

-- What a done row lacks: its name in the contract, drawn by `kit`.
local function missing_for(row, kit)
  if row.api then
    return not reachable(row.api) and (row.api .. " is not there") or nil
  end
  local group, entry, archetype = contract.locate(row.name)
  if not group then return "not in the contract" end
  local skins = type(kit) == "table" and type(kit.skins) == "table" and kit.skins or {}
  if group == "archetypes" or group == "editor" then
    if not (is_skin(skins[row.name]) or is_skin(skins[archetype])) then return "no skin draws it" end
  elseif group == "display" then
    if type(skins[row.name]) ~= "function" then return "no skin draws it" end
  elseif not require("lib.kit.composites").has(entry.name) then
    return "no composite builds it"
  end
end

--- libadwaita's coverage (lib.kit.adwaita) against the contract and `kit`
--- (default: the default kit): `counts` by status, the rows of each
--- status, and `problems`, done rows the contract or the kit lacks.
function M.adwaita(kit)
  local adwaita = require("lib.kit.adwaita")
  kit = kit or require("lib.kit.skins.default").make { use = false }
  local report = { counts = { done = 0, partial = 0, missing = 0, excluded = #adwaita.excluded },
    done = {}, partial = {}, missing = {}, problems = {}, reference = adwaita.reference }
  for _, row in ipairs(adwaita.rows) do
    report.counts[row.status] = report.counts[row.status] + 1
    local list = report[row.status]
    list[#list + 1] = row
    if row.status == "done" then
      local why = missing_for(row, kit)
      if why then report.problems[#report.problems + 1] = ("%s (%s): %s"):format(row.class, row.name, why) end
    end
  end
  return report
end

--- The report as lines: the counts, then each partial row with its gaps
--- and each missing row, then the problems.
function M.adwaita_lines(report)
  report = report or M.adwaita()
  local c = report.counts
  local out = { ("adwaita: %d done, %d partial, %d missing, %d out of scope (libadwaita %s)"):format(c.done,
    c.partial, c.missing, c.excluded, report.reference.version) }
  for _, status in ipairs { "partial", "missing" } do
    for _, row in ipairs(report[status]) do
      out[#out + 1] = ("%s %s: %s"):format(status, row.class, table.concat(row.gaps, "; "))
    end
  end
  for _, problem in ipairs(report.problems) do out[#out + 1] = "problem " .. problem end
  return out
end

-- The pairs a skin's colours are held to (WCAG ratios): ink on each ground,
-- the accent's and each status's ink on its fill, text colours on the
-- window's ground.
local GROUNDS = { "surface", "surface_content", "surface_side", "surface_raised", "surface_float", "surface_top" }
local PAIRS = { { "accent_ink", "accent_fill", 4.5 }, { "accent_text", "surface", 4.5 } }
for _, ground in ipairs(GROUNDS) do
  PAIRS[#PAIRS + 1] = { "ink", ground, 4.5 }
  PAIRS[#PAIRS + 1] = { "ink_dim", ground, 3 }
end
for _, status in ipairs { "good", "warn", "bad", "info" } do
  PAIRS[#PAIRS + 1] = { status .. "_ink", status, 4.5 }
  PAIRS[#PAIRS + 1] = { status .. "_text", "surface", 4.5 }
end
M.CONTRAST = PAIRS

--- Where `kit`'s roles fall short of `M.CONTRAST`, a colour with alpha laid
--- on its ground (a ground with alpha on the window's) first; `accepted`
--- (an ink onto a lower ratio) turns a shortfall above it into a note.
--- Returns problems and notes.
function M.contrast(kit, accepted)
  accepted = accepted or {}
  local morf = require("morf")
  local roles = type(kit.tokens) == "table" and kit.tokens.roles
  if type(roles) ~= "table" then return { "it has no colour roles" }, {} end
  local function get(name)
    local v = roles[name]
    if type(v) == "function" then v = v() end
    return v ~= nil and morf.color(v) or nil
  end
  local window, problems, notes = get("surface"), {}, {}
  for _, pair in ipairs(PAIRS) do
    local fg, bg = get(pair[1]), get(pair[2])
    if fg and bg then
      if (bg.a or 1) < 1 and window then bg = window:mix(bg:alpha(1), bg.a, "srgb") end
      if (fg.a or 1) < 1 then fg = bg:mix(fg:alpha(1), fg.a, "srgb") end
      local ratio = fg:contrast(bg)
      if ratio < pair[3] - 0.005 then
        local line = ("contrast %s on %s is %.2f:1, under %.1f:1"):format(pair[1], pair[2], ratio, pair[3])
        local floor = accepted[pair[1]]
        if floor and ratio >= floor - 0.005 then notes[#notes + 1] = line .. " (accepted)"
        else problems[#problems + 1] = line end
      end
    end
  end
  return problems, notes
end

--- What `kit`'s motion lacks: every verb a function, the package's own each a verb.
function M.verbs(kit)
  local motion, problems, known = require("lib.kit.motion"), {}, {}
  for _, name in ipairs(motion.VERBS) do
    known[name] = true
    if type((kit.motion or {})[name]) ~= "function" then problems[#problems + 1] = "motion verb " .. name .. " is missing" end
  end
  for name in pairs(kit.package and kit.package.motion or {}) do
    if not known[name] and not (motion.FLAGS and motion.FLAGS[name]) then
      problems[#problems + 1] = "it replaces " .. tostring(name) .. ", which is no verb"
    end
  end
  table.sort(problems)
  return problems
end

--- `morf::testing::check_skin`: package `id` in each variant -- its manifest and
--- chain, the contract, its colours' contrast, its verbs. Returns problems
--- and notes (its chain, faces this machine lacks, widgets left to a
--- vocabulary's default).
function M.skin(id)
  local packages = require("lib.kit.skin_package")
  local problems, notes = {}, {}
  local chain, why = packages.chain(id)
  if not chain then return { "refused: " .. tostring(why) }, notes end
  local ids = {}
  for i, m in ipairs(chain) do ids[i] = m.id end
  notes[#notes + 1] = "chain " .. table.concat(ids, " > ")
  local accepted = {}
  for i = #chain, 1, -1 do
    for ink, ratio in pairs(chain[i].contrast or {}) do accepted[ink] = ratio end
  end
  local made
  for _, variant in ipairs { "light", "dark", "high_contrast" } do
    local kit, refused = packages.try(id, { use = false, variant = variant, check_composites = true })
    if not kit then
      problems[#problems + 1] = variant .. ": refused: " .. tostring(refused)
    else
      made = made or kit
      local short, kept = M.contrast(kit, accepted)
      for _, problem in ipairs(short) do problems[#problems + 1] = variant .. ": " .. problem end
      for _, note in ipairs(kept) do notes[#notes + 1] = variant .. ": " .. note end
      for _, problem in ipairs(M.verbs(kit)) do problems[#problems + 1] = variant .. ": " .. problem end
    end
  end
  if made then
    local have = {}
    for _, family in ipairs(require("morf").text.families()) do have[family:lower()] = true end
    local font = type(made.tokens) == "table" and made.tokens.font or nil
    local first = type(font) == "string" and font:match("^%s*([^,]+)") or nil
    if first and not have[first:lower():gsub("%s+$", "")] then notes[#notes + 1] = "face " .. first .. " is not installed here" end
    for _, widget in ipairs(M.fallbacks(made)) do notes[#notes + 1] = "default drawing " .. widget end
  end
  return problems, notes
end

return M
