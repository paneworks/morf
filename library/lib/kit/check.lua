-- Conformance: a theme against the contract (contract.lua).
--
-- `check.kit(kit)` lists what the theme lacks: a token of every group
-- (`kit.tokens.colors.<name>` and the type, shape and motion ones, the
-- structured shape ones as `contract.shape` says), a skin
-- for every archetype (`kit.skins.<Archetype>`, a function of the state or
-- a table of one per slot), for every display widget and every shell
-- control (`kit.skins.<name>`, a function), and -- the library's own -- a
-- module for every composite, a drawing that draws something for each a
-- skin draws by name (`check.empty`), and a skin for every shell archetype
-- (`check.shell(kit)` reads each of their slots). `check.editor(kit)`
-- lists what it lacks of the editor group, which a theme may skip. Both
-- return a list of problems, empty when all is well; an archetype written
-- in Lua that morf-kit lacks (lib.kit.archetype) is no problem left
-- undrawn: `check.slots(kit)` warns of the slots a kit leaves undrawn
-- instead. `check.adwaita(kit)` reports libadwaita's coverage
-- (lib.kit.adwaita). `morf::testing::check_kit` runs them inside a loaded
-- configuration.

local contract = require("lib.kit.contract")
local M = {}

local function is_skin(v) return type(v) == "function" or type(v) == "table" end

-- Whether a contract entry is an archetype written in Lua that morf-kit lacks.
local function added(entry) return entry.lua == true and not entry.replaces end

-- Whether `v` is a number from `least` to `most` (either nil: no bound).
local function within(v, least, most)
  return type(v) == "number" and (least == nil or v >= least) and (most == nil or v <= most)
end

local function one_of(list, v)
  for _, x in ipairs(list) do if x == v then return true end end
  return false
end

--- What `kit`'s structured shape tokens hold that the contract does not
--- take (contract.shape), as messages; a missing token is `M.kit`'s.
function M.shape(kit)
  local S, problems = contract.shape, {}
  local shape = type(kit) == "table" and type(kit.tokens) == "table" and kit.tokens.shape
  if type(shape) ~= "table" then return problems end
  local function wrong(name, want) problems[#problems + 1] = ("token shape.%s is not %s"):format(name, want) end
  local function choice(name, v, list)
    if not one_of(list, v) then wrong(name, "one of " .. table.concat(list, ", ")) end
  end
  if shape.corner ~= nil then
    for _, size in ipairs(S.sizes) do
      local corner = type(shape.corner) == "table" and shape.corner[size]
      if type(corner) ~= "table" then wrong("corner." .. size, "a { kind, radius }")
      else
        choice("corner." .. size .. ".kind", corner.kind, S.corners)
        if not within(corner.radius, 0) then wrong("corner." .. size .. ".radius", "a number of 0 or more") end
      end
    end
  end
  if shape.edge ~= nil then choice("edge", shape.edge, S.edges) end
  if shape.pill ~= nil then choice("pill", shape.pill, S.pills) end
  if shape.lift ~= nil then choice("lift", shape.lift, S.lifts) end
  if shape.field ~= nil then choice("field", shape.field, S.fields) end
  if shape.fab ~= nil then choice("fab", shape.fab, S.fabs) end
  if shape.flat ~= nil and type(shape.flat) ~= "boolean" then wrong("flat", "true or false") end
  if shape.edge_grid ~= nil and not within(shape.edge_grid, 1) then wrong("edge_grid", "a number of 1 or more") end
  if shape.seam ~= nil then
    if type(shape.seam) ~= "table" then wrong("seam", "a { profile, blend }")
    else
      choice("seam.profile", shape.seam.profile, S.seams)
      if not within(shape.seam.blend, 0) then wrong("seam.blend", "a number of 0 or more") end
    end
  end
  local line = shape.stroke
  if line ~= nil and not (type(line) == "table" and within(line.width, 0)) then
    wrong("stroke", "a { width } of 0 or more")
  elseif line ~= nil then
    local dash = line.dash
    local dashes = dash == nil or (type(dash) == "table" and #dash > 0)
    for _, length in ipairs(type(dash) == "table" and dash or {}) do dashes = dashes and within(length, 0) end
    if not dashes then wrong("stroke.dash", "a list of lengths of 0 or more") end
    if line.dash_offset ~= nil and not within(line.dash_offset) then wrong("stroke.dash_offset", "a number") end
    for _, k in ipairs { "trim_start", "trim_end" } do
      if line[k] ~= nil and not within(line[k], 0, 1) then wrong("stroke." .. k, "a number from 0 to 1") end
    end
  end
  if shape.depth ~= nil then
    for _, layer in ipairs(S.depths) do
      local d = type(shape.depth) == "table" and shape.depth[layer]
      for _, field in ipairs(S.depth) do
        local name, least, most = field[1], field[2], field[3]
        if not within(type(d) == "table" and d[name] or nil, least, most) then
          wrong(("depth.%s.%s"):format(layer, name), least and ("a number from " .. least .. (most and (" to " .. most) or " up"))
            or "a number")
        end
      end
    end
  end
  return problems
end

-- Each section's composites, by the name a problem gives the section.
local COMPOSITES = { widgets = contract.widgets.composites, windows = contract.windows.composites,
  shell = contract.shell.composites }

--- What `kit` lacks, as messages. `options.composites = false` leaves out
--- the composites' modules.
function M.kit(kit, options)
  if type(kit) ~= "table" then
    return { "the kit is not a table (got " .. type(kit) .. ")" }
  end
  local problems = {}
  local tokens = type(kit.tokens) == "table" and kit.tokens or {}
  for group, names in pairs(contract.tokens) do
    local have = type(tokens[group]) == "table" and tokens[group] or {}
    for _, name in ipairs(names) do
      if have[name] == nil then problems[#problems + 1] = ("token %s.%s is missing"):format(group, name) end
    end
  end
  local skins = type(kit.skins) == "table" and kit.skins or {}
  for name, entry in pairs(contract.archetypes()) do
    if not added(entry) and not is_skin(skins[name]) then
      problems[#problems + 1] = ("archetype %s: kit.skins.%s is missing"):format(name, name)
    end
  end
  for _, entry in ipairs(contract.widgets.display) do
    if type(skins[entry.name]) ~= "function" then
      problems[#problems + 1] = ("display %s: kit.skins.%s is missing"):format(entry.name, entry.name)
    end
  end
  for _, entry in ipairs(contract.shell.controls) do
    if type(skins[entry.name]) ~= "function" then
      problems[#problems + 1] = ("shell %s: kit.skins.%s is missing"):format(entry.name, entry.name)
    end
  end
  for _, problem in ipairs(M.shape(kit)) do problems[#problems + 1] = problem end
  for name in pairs(contract.shell.archetypes) do
    if not is_skin(skins[name]) then problems[#problems + 1] = ("shell %s: kit.skins.%s is missing"):format(name, name) end
  end
  if not options or options.composites ~= false then
    local composites = require("lib.kit.composites")
    for section, list in pairs(COMPOSITES) do
      for _, entry in ipairs(list) do
        if not composites.has(entry.name) then
          problems[#problems + 1] = ("%s %s: lib.kit.composites.%s is missing"):format(section, entry.name, entry.name)
        elseif entry.drawn and M.empty(kit, entry.name) then
          problems[#problems + 1] = ("%s %s: kit.skins.%s is missing: it draws nothing"):format(section, entry.name,
            entry.name)
        end
      end
    end
  end
  table.sort(problems)
  return problems
end

--- Whether `kit`'s drawing `name`, built over a bare state, draws
--- nothing: it gives no slots, or only slots `draw.none` marks (lazy
--- slots aside). One it lacks falls to its archetype's; one that fails
--- over a bare state is not judged.
function M.empty(kit, name)
  local drawing = type(kit) == "table" and type(kit.skins) == "table" and kit.skins[name]
  if type(drawing) ~= "function" then return false end
  local ok, slots = pcall(drawing, {}, { width = 160, height = 40, title = "" })
  if not ok then return false end
  if type(slots) ~= "table" then return true end
  local ui = require("morf.ui")
  local none = type(kit.draw) == "table" and kit.draw.is_none or function() return false end
  local drawn = false
  for _, node in pairs(slots) do
    if type(node) ~= "function" then
      drawn = drawn or not none(node)
      pcall(ui.destroy, node, true)
    end
  end
  return not drawn
end

--- What `kit` leaves undrawn of the archetypes written in Lua, as
--- warnings: each slot of its own (past `background`, `content` and a
--- replaced native's) that no slot table of the archetype or its widgets
--- draws, or the whole archetype when it adds one and nothing draws it;
--- and each of the window's own slots (`contract.windows.chrome`) its
--- `Window` leaves undrawn. A drawing given as one function is taken to
--- draw every slot.
function M.slots(kit)
  local skins = type(kit) == "table" and type(kit.skins) == "table" and kit.skins or {}
  local all, warnings = contract.archetypes(), {}
  for name, entry in pairs(contract.widgets.editor) do all[name] = entry end
  for name, entry in pairs(all) do
    if entry.lua then
      local keys, drawings, whole = { name }, {}, false
      for _, w in ipairs(entry.widgets) do keys[#keys + 1] = w.name end
      for _, key in ipairs(keys) do
        local drawing = skins[key]
        if is_skin(drawing) then
          drawings[#drawings + 1] = drawing
          whole = whole or type(drawing) == "function"
        end
      end
      if #drawings == 0 and #entry.warn_slots == 0 and added(entry) then
        warnings[#warnings + 1] = ("archetype %s: kit.skins.%s is missing"):format(name, name)
      end
      for _, slot in ipairs(whole and {} or entry.warn_slots) do
        local drawn = false
        for _, drawing in ipairs(drawings) do drawn = drawn or drawing[slot] ~= nil end
        if not drawn then warnings[#warnings + 1] = ("archetype %s: slot %s is not drawn"):format(name, slot) end
      end
    end
  end
  local chrome = skins.Window
  if type(chrome) ~= "function" then
    for _, slot in ipairs(contract.windows.chrome.slots) do
      if type(chrome) ~= "table" or chrome[slot] == nil then
        warnings[#warnings + 1] = ("window: slot %s is not drawn"):format(slot)
      end
    end
  end
  table.sort(warnings)
  return warnings
end

--- The vocabulary widgets (other than core's) a package's kit leaves to
--- their vocabulary's default drawing, as `vocabulary.widget`: information,
--- not problems (lib.kit.skin_package).
function M.fallbacks(kit)
  local package = type(kit) == "table" and kit.package or nil
  return package and package.fallbacks or {}
end

--- The shell archetypes' slots `kit` leaves undrawn, as messages, and its
--- coverage: `slots` (how many there are), `drawn` (how many it draws)
--- and `own` (how many its own files draw, not the base's: `kit.drawn`).
--- An archetype's skin given as one function draws them all.
function M.shell(kit)
  local skins = type(kit) == "table" and type(kit.skins) == "table" and kit.skins or {}
  local mine = type(kit) == "table" and kit.drawn or {}
  local problems, coverage = {}, { slots = 0, drawn = 0, own = 0 }
  for name, entry in pairs(contract.shell.archetypes) do
    local skin = skins[name]
    for _, slot in ipairs(entry.slots) do
      coverage.slots = coverage.slots + 1
      local fill = type(skin) == "table" and skin[slot] or skin
      if type(fill) == "function" then
        coverage.drawn = coverage.drawn + 1
        if mine[name] and mine[name][slot] then coverage.own = coverage.own + 1 end
      elseif not is_skin(skin) then
        if slot == entry.slots[1] then problems[#problems + 1] = ("shell %s: kit.skins.%s is missing"):format(name, name) end
      else
        problems[#problems + 1] = ("shell %s: kit.skins.%s.%s is missing"):format(name, name, slot)
      end
    end
  end
  table.sort(problems)
  return problems, coverage
end

--- What `kit` lacks of the editor group (Canvas and Dock), as messages.
function M.editor(kit)
  local skins = type(kit) == "table" and type(kit.skins) == "table" and kit.skins or {}
  local problems = {}
  for name, entry in pairs(contract.widgets.editor) do
    if not added(entry) and not is_skin(skins[name]) then
      problems[#problems + 1] = ("editor %s: kit.skins.%s is missing"):format(name, name)
    end
  end
  table.sort(problems)
  return problems
end

--- How many names the contract holds a kit to, and how many of them `kit`
--- lacks; the editor group's apart.
function M.summary(kit, options)
  local due = #contract.widgets.display + #contract.composites() + #contract.shell.controls
  for _, names in pairs(contract.tokens) do due = due + #names end
  for _, entry in pairs(contract.archetypes()) do
    if not added(entry) then due = due + 1 end
  end
  for _ in pairs(contract.shell.archetypes) do due = due + 1 end
  local editor = 0
  for _, entry in pairs(contract.widgets.editor) do
    if not added(entry) then editor = editor + 1 end
  end
  return { due = due, missing = #M.kit(kit, options), editor = editor, editor_missing = #M.editor(kit),
    api = contract.api }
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
  elseif group == "display" or group == "controls" then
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

--- Each pair of `M.CONTRAST` `kit`'s roles give, as `{ text, ground, ratio,
--- need }`, a colour with alpha laid on its ground (a ground with alpha on
--- the window's) first; nil when it has no colour roles.
function M.ratios(kit)
  local morf = require("morf")
  local roles = type(kit.tokens) == "table" and kit.tokens.roles
  if type(roles) ~= "table" then return nil end
  local function get(name)
    local v = roles[name]
    if type(v) == "function" then v = v() end
    return v ~= nil and morf.color(v) or nil
  end
  local window, out = get("surface"), {}
  for _, pair in ipairs(PAIRS) do
    local fg, bg = get(pair[1]), get(pair[2])
    if fg and bg then
      if (bg.a or 1) < 1 and window then bg = window:mix(bg:alpha(1), bg.a, "srgb") end
      if (fg.a or 1) < 1 then fg = bg:mix(fg:alpha(1), fg.a, "srgb") end
      out[#out + 1] = { text = pair[1], ground = pair[2], ratio = fg:contrast(bg), need = pair[3] }
    end
  end
  return out
end

--- Where `kit`'s roles fall short of `M.CONTRAST` (`M.ratios`); `accepted`
--- (an ink onto a lower ratio) turns a shortfall above it into a note.
--- Returns problems and notes.
function M.contrast(kit, accepted)
  accepted = accepted or {}
  local ratios = M.ratios(kit)
  if not ratios then return { "it has no colour roles" }, {} end
  local problems, notes = {}, {}
  for _, row in ipairs(ratios) do
    if row.ratio < row.need - 0.005 then
      local line = ("contrast %s on %s is %.2f:1, under %.1f:1"):format(row.text, row.ground, row.ratio, row.need)
      local floor = accepted[row.text]
      if floor and row.ratio >= floor - 0.005 then notes[#notes + 1] = line .. " (accepted)"
      else problems[#problems + 1] = line end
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
--- chain, the contract, its colours' contrast, its verbs, its shell
--- coverage. Returns problems and notes (its chain, its shell coverage,
--- faces this machine lacks, widgets left to a vocabulary's default, and
--- each place a drawing file writes timing inline: lib.kit.check_report).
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
    local short, coverage = M.shell(made)
    for _, problem in ipairs(short) do problems[#problems + 1] = problem end
    notes[#notes + 1] = ("shell coverage %d/%d slots, %d its own"):format(coverage.drawn, coverage.slots, coverage.own)
  end
  if made then
    local have = {}
    for _, family in ipairs(require("morf").text.families()) do have[family:lower()] = true end
    local font = type(made.tokens) == "table" and made.tokens.font or nil
    local first = type(font) == "string" and font:match("^%s*([^,]+)") or nil
    if first and not have[first:lower():gsub("%s+$", "")] then notes[#notes + 1] = "face " .. first .. " is not installed here" end
    for _, widget in ipairs(M.fallbacks(made)) do notes[#notes + 1] = "default drawing " .. widget end
    for _, warning in ipairs(M.slots(made)) do notes[#notes + 1] = "warning " .. warning end
  end
  for _, inline in ipairs(require("lib.kit.check_report").timing(id)) do
    notes[#notes + 1] = ("timing %s:%d writes %s inline"):format(inline.file, inline.line, inline.what)
  end
  return problems, notes
end

return M
