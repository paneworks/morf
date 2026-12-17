-- Skin packages (lib.kit.skin_package): found on the module roots, loaded
-- along their chain, refused with a reason when broken, base standing in.
local test = morf.test

local ROOT = "/tmp/morf-skin-package-spec-" .. tostring(morf.process_id)
local FIRST, SECOND = ROOT .. "/first", ROOT .. "/second"

local function write(path, text) assert(morf.fs.write(path, text, { parents = true })) end

local function package(root, id, manifest, files)
  write(root .. "/skins/" .. id .. "/skin.lua", "return " .. manifest)
  for name, text in pairs(files or {}) do write(root .. "/skins/" .. id .. "/" .. name, text) end
end

local HOST = [==[
  local packages = require("lib.kit.skin_package")
  local skin = require("lib.kit.skin")
  require("morf.ui").Item { width = 1, height = 1 }
  morf.ipc.list = function()
    local out = {}
    for _, p in ipairs(packages.list()) do out[#out + 1] = p.id .. ":" .. p.name .. ":" .. tostring(p.problem) end
    return table.concat(out, "\n")
  end
  morf.ipc.make = function(id)
    local kit = packages.make(id, { variant = "light" })
    return kit.package.id, skin.current(), packages.refused(id) or ""
  end
  local function value(v) if type(v) == "function" then return v() end return v end
  morf.ipc.vocabulary = function(id)
    skin.vocabulary("desk", { widgets = { "desk_panel", "desk_dock" }, names = { panel_bg = "surface_raised" },
      draw = { function(S) S.desk_panel = function() return "default" end; S.desk_dock = function() return "default" end end } })
    local kit = packages.make(id, { variant = "light" })
    local tokens = require("lib.kit.tokens")
    package.loaded.kit = kit
    return kit.skins.desk_panel(), kit.skins.desk_dock(),
      table.concat(require("lib.kit.check").fallbacks(kit), ","),
      tostring(value(tokens.color("panel_bg"))) == tostring(value(tokens.role("surface_raised"))),
      kit.skins.list_view == nil
  end
  morf.ipc.host = function(id)
    local ink = morf.color("#123456")
    local P = setmetatable({}, { __index = function(_, name) if name == "dark" then return false end return ink end })
    local function mine() return { label = "host" } end
    local kit = packages.make(id, { use = false, P = function() return P end,
      after = { function(S) S.button = mine end } })
    return tostring(kit.tokens.colors.window_fg()) == tostring(ink), tostring(kit.tokens.roles.ink()) == tostring(ink),
      kit.skins.button == mine
  end
  morf.ipc.look = function(id)
    local kit = packages.make(id, { variant = "light" })
    local P = kit.theme.P()
    return kit.package.name, kit.theme.extra.probe, kit.theme.extra.icon_weight,
      tostring(P.headerbar_bg) == tostring(kit.tokens.roles.accent_fill()), kit.skins.probe_drawn ~= nil,
      kit.blend, table.concat(kit.package.chain, ">")
  end
]==]

local function load()
  test.load { source = HOST, size = { 10, 10 }, runtime_path = { FIRST, SECOND } }
  test.settle(10)
end

local GOOD = [[{ api = 1, id = "glass", name = "Glass", extends = "adwaita", tokens = "skins.glass.tokens",
  motion = "skins.glass.motion", draw = { "skins.glass.draw" }, names = { windows = { headerbar_bg = "accent_fill" } },
  blend = "linear" }]]

morf.fs.remove(ROOT, { recursive = true })
do
  package(FIRST, "glass", GOOD, {
    ["tokens.lua"] = "return { extra = { probe = 'glass' } }",
    ["motion.lua"] = "return { press = function(base, ...) return base(...) end }",
    ["draw.lua"] = "return function(S) S.probe_drawn = function() end end",
  })
  package(FIRST, "deskish", [[{ api = 1, id = "deskish", draw = { "skins.deskish.draw" } }]], {
    ["draw.lua"] = "return function(S) S.desk_panel = function() return 'deskish' end; S.Collection = function() end end",
  })
  package(FIRST, "twin", [[{ api = 1, id = "twin", name = "First" }]])
  package(SECOND, "twin", [[{ api = 1, id = "twin", name = "Second" }]])
  package(FIRST, "future_api", [[{ api = 2, id = "future_api" }]])
  package(FIRST, "future_morf", [[{ api = 1, id = "future_morf", morf = ">=99" }]])
  package(FIRST, "loop_a", [[{ api = 1, id = "loop_a", extends = "loop_b" }]])
  package(FIRST, "loop_b", [[{ api = 1, id = "loop_b", extends = "loop_a" }]])
  package(FIRST, "orphan", [[{ api = 1, id = "orphan", extends = "nowhere" }]])
  package(FIRST, "misnamed", [[{ api = 1, id = "elsewhere" }]])
  package(FIRST, "unchecked", [[{ api = 1, id = "unchecked", draw = { "skins.unchecked.draw" } }]], {
    ["draw.lua"] = "return function(S) S.label = nil end",
  })
end

test.it("lists the packages on every root, base and adwaita among them", function()
  load()
  local list = test.ipc("list")
  test.eq(list:find("base:Base:nil", 1, true) ~= nil, true)
  test.eq(list:find("adwaita:Adwaita:nil", 1, true) ~= nil, true)
  test.eq(list:find("glass:Glass:nil", 1, true) ~= nil, true)
  test.eq(list:find("future_api:future_api:it is written for skin api 2", 1, true) ~= nil, true)
end)

test.it("loads a package along its chain: tokens, names, verbs, drawings, blend", function()
  load()
  local name, probe, weight, renamed, drawn, blend, chain = test.ipc("look", "glass")
  test.eq(name, "Glass")
  test.eq(probe, "glass")
  test.eq(weight, 500)
  test.eq(renamed, true)
  test.eq(drawn, true)
  test.eq(blend, "linear")
  test.eq(chain, "glass>adwaita>base")
  local id, current, refused = test.ipc("make", "glass")
  test.eq(id, "glass")
  test.eq(current, "glass")
  test.eq(refused, "")
end)

test.it("loads base and adwaita as packages", function()
  load()
  test.eq(select(1, test.ipc("make", "base")), "base")
  local id, current = test.ipc("make", "adwaita")
  test.eq(id, "adwaita")
  test.eq(current, "adwaita")
end)

for _, case in ipairs {
  { "future_api", "skin api 2" },
  { "future_morf", "needs morf >=99" },
  { "loop_a", "loops at loop_a" },
  { "orphan", "its parent nowhere is refused" },
  { "misnamed", 'id "elsewhere" in the folder "misnamed"' },
  { "unchecked", "display label: kit.skins.label is missing" },
} do
  test.it("refuses " .. case[1] .. " with a reason and leaves base active", function()
    load()
    local id, current, refused = test.ipc("make", case[1])
    test.eq(id, "base")
    test.eq(current, "default")
    test.eq(refused:find(case[2], 1, true) ~= nil, true, refused)
  end)
end

test.it("draws a vocabulary's widgets with its defaults unless the chain does", function()
  load()
  local panel, dock, fallbacks, named, widget_dropped = test.ipc("vocabulary", "deskish")
  test.eq(panel, "deskish")
  test.eq(dock, "default")
  test.eq(fallbacks, "desk.desk_dock")
  test.eq(named, true)
  test.eq(widget_dropped, true)
  local base_panel, _, base_fallbacks, _, base_widget = test.ipc("vocabulary", "base")
  test.eq(base_panel, "default")
  test.eq(base_fallbacks, "desk.desk_panel,desk.desk_dock")
  test.eq(base_widget, false)
end)

test.it("paints in a host's palette and takes its drawings past the fade", function()
  load()
  local colors, roles, unwrapped = test.ipc("host", "pixel")
  test.eq(colors, true)
  test.eq(roles, true)
  test.eq(unwrapped, true)
end)

test.it("takes each id from the first root that has it", function()
  load()
  test.eq(test.ipc("list"):find("twin:First:nil", 1, true) ~= nil, true)
  test.eq(select(1, test.ipc("look", "twin")), "First")
end)

test.it("leaves no packages behind", function()
  morf.fs.remove(ROOT, { recursive = true })
  test.eq(morf.fs.exists(ROOT), false)
end)
