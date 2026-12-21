-- `library/lib/kit/`: the widget contract and the check.
--
--     MORF_SPEC_FILTER=tests/kit_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local contract = require("lib.kit.contract")
  local check = require("lib.kit.check")
  local function join(list) return table.concat(list, "\n") end
  morf.ipc.empty_kit = function() return join(check.kit({})) end
  morf.ipc.not_a_kit = function() return join(check.kit(42)) end
  -- A theme with every token and every skin, and no editor group.
  morf.ipc.full_kit = function()
    local kit = { tokens = {}, skins = {} }
    for group, names in pairs(contract.tokens) do
      kit.tokens[group] = {}
      for _, name in ipairs(names) do kit.tokens[group][name] = 1 end
    end
    kit.tokens.shape = require("skins.base.tokens").shape
    for name in pairs(contract.archetypes()) do kit.skins[name] = function() end end
    for _, entry in ipairs(contract.widgets.display) do kit.skins[entry.name] = function() end end
    for _, entry in ipairs(contract.shell.controls) do kit.skins[entry.name] = function() end end
    for name in pairs(contract.shell.archetypes) do kit.skins[name] = function() end end
    return join(check.kit(kit)), join(check.editor(kit))
  end
  -- Every archetype says what it is, from morf-kit; every widget names its
  -- class; every composite is made of archetypes; every shell control says
  -- what it is called with.
  morf.ipc.shapes = function()
    local wrong = {}
    local archetypes = contract.archetypes()
    for name, a in pairs(contract.widgets.editor) do archetypes[name] = a end
    for name, a in pairs(contract.shell.archetypes) do
      archetypes[name] = a
      if type(a.surface) ~= "string" then wrong[#wrong + 1] = name .. ".surface" end
    end
    local unclassed = function(name) return contract.widgets.editor[name] or contract.shell.archetypes[name] end
    for name, a in pairs(archetypes) do
      for _, field in ipairs { "roles", "settings", "state", "signals", "slots" } do
        if type(a[field]) ~= "table" or #a[field] == 0 then wrong[#wrong + 1] = name .. "." .. field end
      end
      if type(a.keys) ~= "table" then wrong[#wrong + 1] = name .. ".keys" end
      if a.name ~= name then wrong[#wrong + 1] = name .. ".name" end
      if type(a.adw) ~= "string" and not unclassed(name) then wrong[#wrong + 1] = name .. ".adw" end
      for _, w in ipairs(a.widgets) do
        if type(w.adw) ~= "string" and not unclassed(name) then wrong[#wrong + 1] = w.name .. ".adw" end
      end
    end
    for _, c in ipairs(contract.composites()) do
      for _, part in ipairs(c.parts) do
        if not archetypes[part] then wrong[#wrong + 1] = c.name .. " uses " .. part end
      end
    end
    for _, s in ipairs(contract.shell.composites) do
      if type(s.surface) ~= "string" then wrong[#wrong + 1] = s.name .. ".surface" end
    end
    for _, s in ipairs(contract.shell.controls) do
      if type(s.args) ~= "table" or #s.args == 0 then wrong[#wrong + 1] = s.name .. ".args" end
    end
    return join(wrong)
  end
  morf.ipc.counts = function()
    local archetypes, names = 0, #contract.widgets.display + #contract.composites()
    for _, a in pairs(contract.archetypes()) do archetypes = archetypes + 1 names = names + #a.widgets end
    return archetypes, names
  end
  morf.ipc.sections = function()
    local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
    return count(contract.widgets.archetypes), #contract.widgets.composites, count(contract.windows.archetypes),
      #contract.windows.composites, #contract.shell.composites, #contract.shell.controls,
      count(contract.shell.archetypes)
  end
  morf.ipc.selection_slots = function() return #contract.widgets.archetypes.Selection.slots end
  -- The base kit, then its range slider drawing no slots and its rating
  -- only a slot marked as drawing nothing.
  morf.ipc.empty_drawings = function()
    local ui = require("morf.ui")
    local kit = assert(require("lib.kit.skin_package").try("base", { use = false }))
    local before = join(check.kit(kit))
    kit.skins.range_slider = function() return {} end
    kit.skins.rating = function() return { background = kit.draw.none(ui.Item {}) } end
    return before, join(check.kit(kit))
  end
  -- Each composite a module whose `make` builds it.
  morf.ipc.modules = function()
    local rows = { action_row = true, switch_row = true, combo_row = true, entry_row = true, password_entry_row = true,
      spin_row = true, expander_row = true, button_row = true, preferences_group = true, preferences_page = true,
      preferences_row = true }
    local wrong = {}
    for _, list in ipairs { contract.widgets.composites, contract.windows.composites } do
      for _, c in ipairs(list) do
        local module = require("lib.kit.composites." .. (rows[c.name] and "rows." or "") .. c.name)
        if type(module) ~= "table" or type(module.make) ~= "function" then wrong[#wrong + 1] = c.name end
      end
    end
    return join(wrong)
  end
  -- Each name once across the contract: a constructor of lib.kit.widgets.
  morf.ipc.unique = function()
    local widgets = require("lib.kit.widgets")
    local seen, wrong = {}, {}
    local function see(name)
      if seen[name] then wrong[#wrong + 1] = name .. " twice" end
      seen[name] = true
      if type(widgets[name]) ~= "function" then wrong[#wrong + 1] = name .. " has no constructor" end
    end
    for _, a in pairs(contract.archetypes()) do for _, w in ipairs(a.widgets) do see(w.name) end end
    for _, a in pairs(contract.widgets.editor) do for _, w in ipairs(a.widgets) do see(w.name) end end
    for _, a in pairs(contract.shell.archetypes) do for _, w in ipairs(a.widgets) do see(w.name) end end
    for _, w in ipairs(contract.widgets.display) do see(w.name) end
    for _, w in ipairs(contract.composites()) do see(w.name) end
    return join(wrong)
  end
]]

local function load() test.load { source = HOST } end

test.it("names every token and skin an empty kit lacks", function()
  load()
  local problems = test.ipc("empty_kit")
  test.contains(problems, "token colors.accent_bg is missing")
  test.contains(problems, "archetype Press: kit.skins.Press is missing")
  test.contains(problems, "display label: kit.skins.label is missing")
  test.contains(problems, "shell shell_card: kit.skins.shell_card is missing")
  test.contains(problems, "shell Panel: kit.skins.Panel is missing")
end)

test.it("names a composite a skin draws by name as missing when its drawing draws nothing", function()
  load()
  local before, after = test.ipc("empty_drawings")
  test.eq(before, "")
  test.contains(after, "widgets range_slider: kit.skins.range_slider is missing: it draws nothing")
  test.contains(after, "widgets rating: kit.skins.rating is missing: it draws nothing")
  test.falsy(after:find("accordion", 1, true), "the accordion draws: " .. after)
end)

test.it("refuses a kit that is not a table", function()
  load()
  test.contains(test.ipc("not_a_kit"), "the kit is not a table")
end)

test.it("passes a kit that has every token and skin, and reports the editor group apart", function()
  load()
  local problems, editor = test.ipc("full_kit")
  test.eq(problems, "")
  test.contains(editor, "editor Canvas: kit.skins.Canvas is missing")
end)

test.it("describes twelve archetypes and builds composites from them", function()
  load()
  local archetypes, names = test.ipc("counts")
  test.eq(archetypes, 12)
  test.eq(names, 135)
  test.eq(test.ipc("shapes"), "")
end)

test.it("splits the contract into widgets, windows and shell, and reads the lists from morf-kit", function()
  load()
  test.eq({ test.ipc("sections") }, { 10, 58, 2, 4, 3, 8, 14 })
  test.eq(test.ipc("selection_slots"), 7)
end)

test.it("finds each composite as a module with make", function()
  load()
  test.eq(test.ipc("modules"), "")
end)

test.it("names each widget once, and makes every one", function()
  load()
  test.eq(test.ipc("unique"), "")
end)
