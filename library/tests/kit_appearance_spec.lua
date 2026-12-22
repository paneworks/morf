-- The appearance (lib.kit.appearance): the skin and its settings chosen
-- for every process in a file each watches, layered under the process's
-- own override and over the system's defaults.
--
--     MORF_SPEC_FILTER=kit_appearance_spec cargo test -p morf --test lua_specs

local test = morf.test

local ROOT = "/tmp/morf-appearance-spec-" .. tostring(morf.process_id)
local USER, SYSTEM = ROOT .. "/home", ROOT .. "/etc"

local HOST = [[
  local appearance = require("lib.kit.appearance")
  local style = require("lib.kit.style")
  local ui = require("morf.ui")
  local seen = {}
  appearance.on_change(function(changed) seen[#seen + 1] = table.concat(changed, ",") end)
  local probe = ui.Text { id = "skin", text = function() return appearance.get("skin") end }
  ui.Item { width = 200, height = 100, probe }
  morf.ipc.get = function(name) return appearance.get(name) end
  morf.ipc.scheme = function() return appearance.scheme(), appearance.system_scheme(), style.dark() end
  morf.ipc.contrast = function() return appearance.high_contrast(), style.high_contrast() end
  morf.ipc.reduced = function() return appearance.reduced(), style.enable_animations() end
  morf.ipc.accent = function() return style.accent() end
  morf.ipc.override = function(name, value) appearance.override(name, value) return appearance.get(name) end
  morf.ipc.clear = function() appearance.clear() return appearance.get("skin") end
  morf.ipc.save = function(name, value) return appearance.save { [name] = value } end
  morf.ipc.seen = function() return table.concat(seen, ";") end
  morf.ipc.bad = function() return pcall(appearance.override, "scheme", "sepia") end
  morf.ipc.collect = function() collectgarbage("collect") return true end
  morf.ipc.stated = function(name) return appearance.stated(name) end
]]

local function write(path, text) assert(morf.fs.write(path, text, { parents = true })) end

-- File changes arrive on the wall clock: wait for `field` to read `value`.
local function until_reads(field, value)
  test.wait(function() return test.ipc("get", field) == value end, 2000, field .. " never read " .. tostring(value))
end

local function load(env)
  local merged = { XDG_CONFIG_HOME = USER, XDG_CONFIG_DIRS = SYSTEM }
  for k, v in pairs(env or {}) do merged[k] = v end
  test.load { source = HOST, size = { 200, 100 }, env = merged }
  test.settle(50)
end

local function reset()
  morf.fs.remove(ROOT, { recursive = true })
  morf.fs.mkdir(USER .. "/morf", { parents = true })
  morf.fs.mkdir(SYSTEM .. "/morf", { parents = true })
end

test.it("takes its defaults with no file anywhere", function()
  reset()
  load()
  test.eq(test.ipc("get", "skin"), "adwaita")
  test.eq(test.ipc("get", "scheme"), "auto")
  test.eq(test.ipc("get", "corners"), 1)
end)

test.it("layers the user's file over the system's", function()
  reset()
  write(SYSTEM .. "/morf/appearance.json", '{ "skin": "adwaita", "density": "compact" }')
  write(USER .. "/morf/appearance.json", '{ "skin": "probe" }')
  load()
  test.eq(test.ipc("get", "skin"), "probe")
  test.eq(test.ipc("get", "density"), "compact")
end)

test.it("reads the file MORF_APPEARANCE names in place of the user's", function()
  reset()
  write(USER .. "/morf/appearance.json", '{ "skin": "probe" }')
  write(ROOT .. "/public.json", '{ "skin": "material" }')
  load { MORF_APPEARANCE = ROOT .. "/public.json" }
  test.eq(test.ipc("get", "skin"), "material")
end)

test.it("lets the environment override the files", function()
  reset()
  write(USER .. "/morf/appearance.json", '{ "skin": "probe", "scheme": "light" }')
  load { MORF_SKIN = "material", MORF_SCHEME = "dark" }
  test.eq(test.ipc("get", "skin"), "material")
  test.eq(test.ipc("scheme"), "dark")
end)

test.it("takes a skin whose name has a hyphen, and refuses one that is a path", function()
  reset()
  load { MORF_SKIN = "my-skin" }
  test.eq(test.ipc("get", "skin"), "my-skin")
  load { MORF_SKIN = "../skin" }
  test.eq(test.ipc("get", "skin"), "adwaita")
end)

test.it("follows a file rewritten, made or removed while it runs", function()
  reset()
  load()
  write(USER .. "/morf/appearance.json", '{ "skin": "probe" }')
  until_reads("skin", "probe")
  test.settle(50)
  test.eq(test.get({ id = "skin" }).text, "probe")
  test.eq(test.ipc("seen"), "skin")
  write(USER .. "/morf/appearance.json", '{ "skin": "material", "corners": 0 }')
  until_reads("skin", "material")
  test.eq(test.ipc("get", "corners"), 0)
  morf.fs.remove(USER .. "/morf/appearance.json")
  until_reads("skin", "adwaita")
end)

test.it("saves into a folder that is not there yet", function()
  morf.fs.remove(ROOT, { recursive = true })
  load()
  test.eq(test.ipc("save", "skin", "probe"), true)
  test.eq(morf.json.decode(morf.fs.read(USER .. "/morf/appearance.json")).skin, "probe")
end)

test.it("says which fields are stated rather than defaulted", function()
  reset()
  write(USER .. "/morf/appearance.json", '{ "scheme": "auto" }')
  load { MORF_SKIN = "adwaita" }
  test.eq(test.ipc("stated", "scheme"), true)
  test.eq(test.ipc("stated", "skin"), true)
  test.eq(test.ipc("stated", "density"), false)
  test.ipc("override", "density", "compact")
  test.eq(test.ipc("stated", "density"), true)
end)

test.it("follows the file after a garbage collection", function()
  reset()
  load()
  test.ipc("collect")
  write(USER .. "/morf/appearance.json", '{ "skin": "probe" }')
  until_reads("skin", "probe")
end)

test.it("ignores a value of the wrong kind and a file that is not JSON", function()
  reset()
  write(SYSTEM .. "/morf/appearance.json", '{ "skin": "material" }')
  write(USER .. "/morf/appearance.json", '{ "skin": "Not A Skin", "corners": "round", "scheme": "dark" }')
  load()
  test.eq(test.ipc("get", "skin"), "material")
  test.eq(test.ipc("get", "corners"), 1)
  test.eq(test.ipc("get", "scheme"), "dark")
  write(USER .. "/morf/appearance.json", "not json")
  until_reads("scheme", "auto")
end)

test.it("keeps an override to its own process, over every file", function()
  reset()
  write(USER .. "/morf/appearance.json", '{ "skin": "probe" }')
  load()
  test.eq(test.ipc("override", "skin", "adwaita"), "adwaita")
  write(USER .. "/morf/appearance.json", '{ "skin": "material", "density": "roomy" }')
  until_reads("density", "roomy")
  test.eq(test.ipc("get", "skin"), "adwaita")
  test.eq(test.ipc("clear"), "material")
  test.eq(test.ipc("bad"), false)
end)

test.it("saves into the user's file, keeping what else it holds", function()
  reset()
  write(USER .. "/morf/appearance.json", '{ "density": "roomy", "mine": 1 }')
  load()
  test.eq(test.ipc("save", "skin", "adwaita"), true)
  local saved = morf.json.decode(morf.fs.read(USER .. "/morf/appearance.json"))
  test.eq(saved.skin, "adwaita")
  test.eq(saved.density, "roomy")
  test.eq(saved.mine, 1)
  test.eq(test.ipc("get", "skin"), "adwaita")
end)

test.it("resolves auto through the desktop, and a stated field over it", function()
  reset()
  load()
  test.prefer("color_scheme", "dark")
  test.eq(test.ipc("scheme"), "dark")
  test.prefer("color_scheme", "none")
  local scheme, system = test.ipc("scheme")
  test.eq(scheme, "light")
  test.eq(system, "none")
  test.prefer("contrast", "high")
  test.eq(test.ipc("contrast"), true)
  test.prefer("reduced_motion", true)
  local reduced, animations = test.ipc("reduced")
  test.eq(reduced, true)
  test.eq(animations, false)
  write(USER .. "/morf/appearance.json", '{ "scheme": "dark", "contrast": "normal", "reduce_motion": false, "accent": "teal" }')
  until_reads("accent", "teal")
  local _, _, dark = test.ipc("scheme")
  test.eq(dark, true)
  test.eq(test.ipc("contrast"), false)
  test.eq(test.ipc("reduced"), false)
  test.eq(test.ipc("accent"), "teal")
  morf.fs.remove(ROOT, { recursive = true })
end)
