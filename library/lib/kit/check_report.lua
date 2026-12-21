-- The skin checker's report (docs/SKINS.md, "Checking a skin") on package
-- `id`: the slots each contract section leaves undrawn, the verbs its
-- motion lacks, its text colours under 4.5:1 on their plates and grounds
-- (under 3:1 fails large text too), how many rectangles each of its
-- drawings is still made of, flat fills apart from those given a radius, a
-- border or a shadow (a `draw.flat` fill is not counted), the Lua
-- each control costs to build (`morf.fuel`), and the timing its drawing
-- files write inline rather than taking from the motion tokens and verbs.
--
--     local report = require("lib.kit.check_report").report("pixel")
--     for _, line in ipairs(require("lib.kit.check_report").lines(report)) do print(line) end
local morf = require("morf")
local contract = require("lib.kit.contract")
local check = require("lib.kit.check")

local M = {}

local function is_skin(v) return type(v) == "function" or type(v) == "table" end

-- Package `id`'s folder on the first module root that has it.
local function folder(id)
  for _, root in ipairs(morf.module_roots()) do
    local dir = root .. "/skins/" .. id
    if #(morf.fs.glob(dir .. "/skin.lua") or {}) > 0 then return dir end
  end
end

--- The Lua files of package `id`, each `{ path, file }` (`file` within its
--- folder), sorted.
function M.files(id)
  local dir, out = folder(id), {}
  if not dir then return out end
  for _, pattern in ipairs { "/*.lua", "/*/*.lua", "/*/*/*.lua", "/*/*/*/*.lua" } do
    for _, path in ipairs(morf.fs.glob(dir .. pattern) or {}) do out[#out + 1] = { path = path, file = path:sub(#dir + 2) } end
  end
  table.sort(out, function(a, b) return a.file < b.file end)
  return out
end

-- The files of package `id` its manifest names as palette, tokens and
-- motion, and the manifest's own: `skin.lua`, `motion.lua` and `motion/`
-- always among them.
local function manifest_files(id)
  local own = { ["skin.lua"] = "manifest", ["palette.lua"] = "palette", ["tokens.lua"] = "tokens",
    ["motion.lua"] = "motion" }
  local m = require("lib.kit.skin_package").manifest(id) or {}
  for _, kind in ipairs { "palette", "tokens", "motion" } do
    local module = m[kind]
    local rest = type(module) == "string" and module:match("^skins%." .. id:gsub("%-", "%%-") .. "%.(.+)$")
    if rest then
      own[rest:gsub("%.", "/") .. ".lua"] = kind
      own[rest:gsub("%.", "/") .. "/init.lua"] = kind
    end
  end
  return function(file)
    return own[file] or (file:match("^motion/") and "motion") or nil
  end
end

-- What writes timing inline: a pattern, what it is, and whether its
-- number must be more than 0.
local TIMING = {
  { "duration%s*=%s*(%d+%.?%d*)", "a duration", true },
  { "[^%w_]delay%s*=%s*(%d+%.?%d*)", "a delay", true },
  { "easing%s*=%s*[\"'{]", "an easing" },
  { "stiffness%s*=%s*%d", "a spring" },
  { "damping_ratio%s*=%s*%d", "a spring" },
  { "damping%s*=%s*%d", "a spring" },
  { "spring%s*%(%s*%d", "a spring" },
}

--- Where `text` (one drawing file) writes timing inline, each `{ line,
--- what, text }`: a duration or delay given as a number, an easing given
--- as a string or table, a spring given its numbers. Comments aside.
function M.timing_in(text)
  local code = " " .. text:gsub("%-%-[^\n]*", "")
  local first = {}
  for order, rule in ipairs(TIMING) do
    for at, value in code:gmatch("()" .. rule[1]) do
      if not rule[3] or (tonumber(value) or 0) > 0 then
        local before = code:sub(1, at)
        local line = select(2, before:gsub("\n", "\n")) + 1
        if not first[line] or first[line].order > order then
          local start = before:match(".*\n()") or 2
          first[line] = { line = line, what = rule[2], order = order,
            text = code:match("^%s*([^\n]-)%s*\n", start) or code:match("^%s*([^\n]-)%s*$", start) }
        end
      end
    end
  end
  local out = {}
  for _, hit in pairs(first) do out[#out + 1] = { line = hit.line, what = hit.what, text = hit.text } end
  table.sort(out, function(a, b) return a.line < b.line end)
  return out
end

--- Every place package `id`'s own files outside its manifest, palette,
--- tokens and motion write timing inline (`M.timing_in`), each `{ file,
--- line, what, text }`.
function M.timing(id)
  local out, kind_of = {}, manifest_files(id)
  for _, f in ipairs(M.files(id)) do
    if not kind_of(f.file) then
      for _, hit in ipairs(M.timing_in(morf.fs.read(f.path) or "")) do
        out[#out + 1] = { file = f.file, line = hit.line, what = hit.what, text = hit.text }
      end
    end
  end
  return out
end

-- Where a drawing starts: `S.Name = `, `function S.Name(`, `S["name"] = `,
-- or a local function building parts of several.
local HEADS = {
  { "^%s*S%.([%w_]+)%s*=", "S.%s" }, { "^%s*function%s+S%.([%w_]+)", "S.%s" },
  { "^%s*S%[%s*[\"']([%w_]+)[\"']%s*%]%s*=", "S.%s" }, { "^%s*local%s+function%s+([%w_]+)", "%s()" },
}

-- What makes a `ui.Rect` more than a flat fill, among its own keys.
local SHAPING = { "[^%w_.]radius%s*=[^=]", "_radius%s*=[^=]", "[^%w_.]border_width%s*=[^=]", "[^%w_.]shadow_[%w_]+%s*=[^=]" }

-- Whether the `ui.Rect` call opening at `from` in `code` gives itself a
-- radius, a border or a shadow: its outermost table's keys, a nested
-- table's aside.
local function shaped_at(code, from)
  local paren = code:sub(from, from) == "("
  local _, close = code:find(paren and "%b()" or "%b{}", from)
  local body = code:sub(from, close or #code)
  if paren then body = body:match("%b{}") or "" end
  local own = " " .. body:sub(2, -2):gsub("%b{}", "")
  for _, pattern in ipairs(SHAPING) do
    if own:find(pattern) then return true end
  end
  return false
end

--- How many `ui.Rect`s each drawing in `text` builds, in order, each
--- `{ drawing, flat, shaped }`: `shaped` those given a radius, a border
--- or a shadow, which a field draws (none counted for a drawing with none).
function M.rects_in(text)
  local lines, drawing, current = {}, {}, "(file)"
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local code = line:gsub("%-%-.*$", "")
    for _, head in ipairs(HEADS) do
      local name = code:match(head[1])
      if name then current = head[2]:format(name) break end
    end
    lines[#lines + 1], drawing[#drawing + 1] = code, current
  end
  local code, out, counts, at, line = table.concat(lines, "\n"), {}, {}, 1, 1
  while true do
    local start, opener = code:find("ui%.Rect%s*[{(]", at)
    if not start then break end
    line = line + select(2, code:sub(at, start):gsub("\n", ""))
    local name = drawing[line]
    if not counts[name] then
      counts[name] = { drawing = name, flat = 0, shaped = 0 }
      out[#out + 1] = counts[name]
    end
    local kind = shaped_at(code, opener) and "shaped" or "flat"
    counts[name][kind] = counts[name][kind] + 1
    line = line + select(2, code:sub(start + 1, opener):gsub("\n", ""))
    at = opener + 1
  end
  return out
end

--- The drawings of package `id`'s own files (not its manifest, palette or
--- tokens) still made of `ui.Rect`s, each `{ file, drawing, flat, shaped }`.
function M.rects(id)
  local out, kind_of = {}, manifest_files(id)
  for _, f in ipairs(M.files(id)) do
    local kind = kind_of(f.file)
    if kind ~= "manifest" and kind ~= "palette" and kind ~= "tokens" then
      for _, row in ipairs(M.rects_in(morf.fs.read(f.path) or "")) do
        out[#out + 1] = { file = f.file, drawing = row.drawing, flat = row.flat, shaped = row.shaped }
      end
    end
  end
  return out
end

-- Each contract section's archetypes and the drawings that stand for one.
local function section_archetypes(name)
  if name == "shell" then return contract.shell.archetypes end
  local out = {}
  for key, entry in pairs(contract[name].archetypes) do out[key] = entry end
  if name == "windows" then out.Window = contract.windows.chrome end
  return out
end

--- Each section's slots `kit` draws: `{ name, slots, drawn, missing }`,
--- `missing` as `Archetype.slot`. A slot is drawn by its archetype's skin
--- or any of its widgets', a skin given as one function drawing them all.
function M.sections(kit)
  local skins = type(kit.skins) == "table" and kit.skins or {}
  local out = {}
  for _, name in ipairs { "widgets", "windows", "shell" } do
    local row = { name = name, slots = 0, drawn = 0, missing = {} }
    for archetype, entry in pairs(section_archetypes(name)) do
      local drawings = { skins[archetype] }
      for _, widget in ipairs(entry.widgets or {}) do drawings[#drawings + 1] = skins[widget.name] end
      local ok, slots = pcall(function() return entry.slots end)
      for _, slot in ipairs(ok and slots or {}) do
        row.slots = row.slots + 1
        local drawn = false
        for _, drawing in pairs(drawings) do
          drawn = drawn or type(drawing) == "function" or (is_skin(drawing) and drawing[slot] ~= nil)
        end
        if drawn then row.drawn = row.drawn + 1 else row.missing[#row.missing + 1] = archetype .. "." .. slot end
      end
    end
    table.sort(row.missing)
    out[#out + 1] = row
  end
  return out
end

--- Where `kit`'s text colours fail, each `{ text, ground, ratio, fails }`:
--- `fails` is `"large"` under 3:1, else `"body"` under the pair's own
--- (4.5:1 for every text role but the dim one), or `"accepted"` when the
--- ratio still meets the floor `accepted` (an ink onto a ratio) gives it.
function M.contrast(kit, accepted)
  accepted = accepted or {}
  local out = {}
  for _, row in ipairs(check.ratios(kit) or {}) do
    local fails = row.ratio < 2.995 and "large" or (row.ratio < row.need - 0.005 and "body") or nil
    local floor = accepted[row.text]
    if fails and floor and row.ratio >= floor - 0.005 then fails = "accepted" end
    if fails then out[#out + 1] = { text = row.text, ground = row.ground, ratio = row.ratio, fails = fails } end
  end
  return out
end

-- What a build gave back taken down again: nodes, and a handle's node.
local function destroy(values)
  local ui = require("morf.ui")
  for i = 2, values.n do
    local v = values[i]
    if not pcall(ui.destroy, v, true) and type(v) == "table" then pcall(ui.destroy, v.node, true) end
  end
end

-- What a control is built with: a size, and what some cannot go without.
local function sample(control)
  local ui = require("morf.ui")
  local spec = { width = 160, height = 120 }
  if control == "carousel" then spec.pages = { ui.Item {}, ui.Item {} } end
  return spec
end

--- What building each control costs in the skin in use, by `morf.fuel`:
--- `{ control, section, first, fuel }` (`first` with its drawings loaded,
--- `fuel` once they are), or `{ control, section, error }`.
function M.costs()
  local widgets = require("lib.kit.widgets")
  local out = {}
  local function cost(control, section)
    local make = widgets[control]
    if type(make) ~= "function" then return end
    local spent = {}
    for round = 1, 2 do
      local spec = sample(control)
      local before = morf.fuel()
      local made = table.pack(pcall(make, spec))
      spent[round] = morf.fuel() - before
      if not made[1] then
        out[#out + 1] = { control = control, section = section, error = tostring(made[2]) }
        return
      end
      destroy(made)
    end
    out[#out + 1] = { control = control, section = section, first = spent[1], fuel = spent[2] }
  end
  for _, section in ipairs { "widgets", "windows", "shell" } do
    local names = {}
    for _, entry in pairs(section_archetypes(section)) do
      for _, widget in ipairs(entry.widgets or {}) do names[#names + 1] = widget.name end
    end
    if section == "widgets" then
      for _, entry in ipairs(contract.widgets.display) do names[#names + 1] = entry.name end
    end
    table.sort(names)
    for _, name in ipairs(names) do cost(name, section) end
  end
  return out
end

--- The report on package `id`, made in use in each variant: `{ id, chain,
--- sections, verbs, contrast (per variant), rects, costs, timing }`, or
--- `{ id, refused }`.
function M.report(id)
  local packages = require("lib.kit.skin_package")
  local chain, why = packages.chain(id)
  if not chain then return { id = id, refused = tostring(why) } end
  local out = { id = id, chain = {}, contrast = {}, verbs = {} }
  for i, m in ipairs(chain) do out.chain[i] = m.id end
  local accepted = {}
  for i = #chain, 1, -1 do
    for ink, ratio in pairs(chain[i].contrast or {}) do accepted[ink] = ratio end
  end
  local made
  for _, variant in ipairs { "light", "dark", "high_contrast" } do
    local kit, refused = packages.try(id, { use = false, variant = variant })
    if not kit then return { id = id, refused = variant .. ": " .. tostring(refused) } end
    made = made or kit
    for _, row in ipairs(M.contrast(kit, accepted)) do
      row.variant = variant
      out.contrast[#out.contrast + 1] = row
    end
  end
  out.sections = M.sections(made)
  out.verbs = check.verbs(made)
  out.rects, out.timing = M.rects(id), M.timing(id)
  assert(packages.try(id, { variant = "light" }))
  out.costs = M.costs()
  return out
end

--- `report` as JSON, every list an array.
function M.json(report)
  local json = morf.json
  local function lists(t)
    for k, v in pairs(t) do
      if type(v) == "table" then
        lists(v)
        if #v > 0 or k == "missing" or k == "chain" or k == "verbs" or k == "contrast" or k == "rects"
          or k == "costs" or k == "timing" or k == "sections" then t[k] = json.array(v) end
      end
    end
    return t
  end
  return json.encode(lists(report))
end

local function pad(s, n) s = tostring(s) return s .. string.rep(" ", math.max(1, n - #s)) end

--- `report` as a readable table, one line a string.
function M.lines(report)
  local out = {}
  local function add(...) out[#out + 1] = table.concat({ ... }) end
  if report.refused then
    add("skin ", report.id, ": refused: ", report.refused)
    return out
  end
  add("skin ", report.id, " (", table.concat(report.chain, " > "), ")")
  add(pad("section", 10), pad("slots", 7), pad("drawn", 7), "missing")
  for _, s in ipairs(report.sections) do
    add(pad(s.name, 10), pad(s.slots, 7), pad(s.drawn, 7), #s.missing == 0 and "-" or table.concat(s.missing, ", "))
  end
  add("verbs     ", #report.verbs == 0 and "all there" or table.concat(report.verbs, "; "))
  local body, large, kept = 0, 0, 0
  for _, row in ipairs(report.contrast) do
    if row.fails == "large" then large = large + 1
    elseif row.fails == "accepted" then kept = kept + 1
    else body = body + 1 end
  end
  add(("contrast  %d under 4.5:1 (body text), %d under 3:1 (large text too), %d accepted by the package")
    :format(body, large, kept))
  for _, row in ipairs(report.contrast) do
    local verdict = row.fails == "accepted" and "accepted" or "fails " .. row.fails
    add(("  %-14s %-12s on %-16s %5.2f:1  %s"):format(row.variant, row.text, row.ground, row.ratio, verdict))
  end
  local flat, shaped = 0, 0
  for _, row in ipairs(report.rects) do flat, shaped = flat + row.flat, shaped + row.shaped end
  add(("rects     %d flat, %d shaped ui.Rect in %d drawings"):format(flat, shaped, #report.rects))
  if #report.rects > 0 then add(("  %-34s %-28s %5s %6s"):format("file", "drawing", "flat", "shaped")) end
  for _, row in ipairs(report.rects) do
    add(("  %-34s %-28s %5d %6d"):format(row.file, row.drawing, row.flat, row.shaped))
  end
  add(pad("cost", 10), pad("control", 26), pad("fuel", 10), "first")
  for _, row in ipairs(report.costs) do
    if row.error then add("  ", pad(row.control, 34), "did not build: ", row.error)
    else add("  ", pad(row.section, 8), pad(row.control, 26), pad(row.fuel, 10), row.first) end
  end
  add(("timing    %d written inline"):format(#report.timing))
  for _, row in ipairs(report.timing) do add(("  %s:%d %s: %s"):format(row.file, row.line, row.what, row.text)) end
  return out
end

return M
