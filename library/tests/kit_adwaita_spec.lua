-- The libadwaita inventory (library/lib/kit/adwaita.lua) and its report
-- (lib.kit.check.adwaita): rows of the right shape, each class once, every
-- Adw entry of the contract inventoried, and every done row reachable.
--
--     MORF_SPEC_FILTER=kit_adwaita_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local adwaita = require("lib.kit.adwaita")
  local contract = require("lib.kit.contract")
  local check = require("lib.kit.check")
  local function join(list) return table.concat(list, "\n") end
  local KINDS = { class = true, interface = true, struct = true, enum = true, bitfield = true, ["function"] = true,
    callback = true }
  local STATUS = { done = true, partial = true, missing = true }
  morf.ipc.shapes = function()
    local wrong, classes, names = {}, {}, {}
    for _, row in ipairs(adwaita.rows) do
      local id = tostring(row.class)
      if not KINDS[row.kind] then wrong[#wrong + 1] = id .. " kind" end
      if not tostring(row.class):match("^[Aa]dw") then wrong[#wrong + 1] = id .. " class" end
      if not tostring(row.since):match("^%d+%.%d+$") then wrong[#wrong + 1] = id .. " since" end
      if not tostring(row.name):match("^[a-z][a-z0-9_]*$") then wrong[#wrong + 1] = id .. " name" end
      if not STATUS[row.status] then wrong[#wrong + 1] = id .. " status" end
      if row.status ~= "done" and #row.gaps == 0 then wrong[#wrong + 1] = id .. " has no gaps" end
      if classes[row.class] then wrong[#wrong + 1] = id .. " twice" end
      if names[row.name] then wrong[#wrong + 1] = row.name .. " named twice" end
      classes[row.class], names[row.name] = true, true
    end
    for _, gone in ipairs(adwaita.excluded) do
      if classes[gone.class] then wrong[#wrong + 1] = gone.class .. " is out of scope" end
    end
    return join(wrong)
  end
  morf.ipc.contract = function()
    local wrong = {}
    local function see(entry)
      if type(entry.adw) ~= "string" or not entry.adw:match("^Adw") then return end
      local row = adwaita.find(entry.name)
      if not row then wrong[#wrong + 1] = entry.name .. " has no row"
      elseif row.class ~= entry.adw then wrong[#wrong + 1] = entry.name .. ": " .. row.class .. " ~= " .. entry.adw end
    end
    for _, a in pairs(contract.archetypes()) do for _, w in ipairs(a.widgets) do see(w) end end
    for _, list in ipairs { contract.widgets.display, contract.composites() } do
      for _, w in ipairs(list) do see(w) end
    end
    return join(wrong)
  end
  morf.ipc.report = function()
    local report = check.adwaita()
    return join(report.problems), report.counts.done, report.counts.partial, report.counts.missing,
      join(check.adwaita_lines(report))
  end
  morf.ipc.planted = function()
    local row = adwaita.find("window_title")
    row.name = "window_tittle"
    local problems = check.adwaita().problems
    row.name = "window_title"
    return join(problems)
  end
  morf.ipc.bare = function()
    return join(check.kit({ tokens = {}, skins = {} })), contract.locate("window_title")
  end
]]

local function load() test.load { source = HOST } end

test.it("gives libadwaita's version and installs the kit as adw_init", function()
  test.load { source = [[
    local adwaita = require("lib.kit.adwaita")
    local app = require("lib.kit.app")
    morf.ipc.version = function() return adwaita.major_version(), adwaita.minor_version(), adwaita.micro_version() end
    morf.ipc.initialized = function() return app.is_initialized() end
    morf.ipc.parse = function(text)
      local saved = adwaita.reference.version
      adwaita.reference.version = text
      local v = { adwaita.major_version(), adwaita.minor_version(), adwaita.micro_version() }
      adwaita.reference.version = saved
      return table.concat(v, " ")
    end
    morf.ipc.kit_first = function() app.kit() return app.is_initialized() end
    morf.ipc.init = function() local kit = app.init() return type(kit.skins), kit == require("kit") end
  ]] }
  local major, minor, micro = test.ipc("version")
  test.eq(major, 1)
  test.eq(minor, 11)
  test.eq(micro, 0)
  test.falsy(test.ipc("initialized"))
  test.eq(test.ipc("parse", "1.10.2"), "1 10 2")
  test.eq(test.ipc("parse", "1.11.beta"), "1 11 0")
  test.eq(test.ipc("parse", "1.11"), "1 11 0")
  test.falsy(test.ipc("kit_first"), "a kit installed without init")
  local skins, installed = test.ipc("init")
  test.eq(skins, "table")
  test.truthy(installed)
  test.truthy(test.ipc("initialized"))
end)

test.it("keeps one row of the right shape per class", function()
  load()
  test.eq(test.ipc("shapes"), "")
end)

test.it("inventories every Adw class the contract names", function()
  load()
  test.eq(test.ipc("contract"), "")
end)

test.it("finds every done row in the contract and the default kit", function()
  load()
  local problems, done, partial, missing, lines = test.ipc("report")
  test.eq(problems, "")
  test.truthy(done > 0 and partial >= 0 and missing >= 0)
  test.contains(lines, "adwaita: " .. done .. " done, " .. partial .. " partial")
  test.note(lines:match("^[^\n]+"))
end)

test.it("fails a done row whose name the contract lacks", function()
  load()
  test.contains(test.ipc("planted"), "AdwWindowTitle (window_tittle): not in the contract")
end)

test.it("holds a kit to every entry of every section", function()
  load()
  local problems, group = test.ipc("bare")
  test.eq(group, "display")
  test.contains(problems, "display window_title: kit.skins.window_title is missing")
  test.contains(problems, "shell shell_tabs: kit.skins.shell_tabs is missing")
  test.contains(problems, "windows about_dialog: lib.kit.composites.about_dialog is missing")
end)
