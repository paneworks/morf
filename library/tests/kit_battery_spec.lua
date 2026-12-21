-- The battery widget (lib.kit.battery): every shipped skin draws it twice
-- its size across, its level follows the charge, charging, a low charge and
-- power saving show their marks and roles, a mark given replaces the
-- state's, and a plain one fills in the ink.
--
--     MORF_SPEC_FILTER=kit_battery_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local kit = packages.make(morf.env("SKIN"), { variant = "light", use = false })
  kit.use()
  package.loaded.kit = kit
  local fields, Sdf = {}, ui.Sdf
  ui.Sdf = function(props)
    local node = Sdf(props)
    if props.id then fields[props.id] = node end
    return node
  end
  local w = require("lib.kit.widgets")
  local signals = {}
  local function setting(key, value)
    signals[key] = morf.signal("spec.battery." .. key, value)
    return function() return signals[key]:get() end
  end
  local mark = setting("mark", "-")
  ui.Item { width = 200, height = 100,
    w.battery { id = "b", x = 10, y = 10, charge = setting("charge", 0.5), charging = setting("charging", false),
      plugged = setting("plugged", false), saver = setting("saver", false), plain = setting("plain", false),
      mark = function() local m = mark() if m ~= "-" then return m end end },
    w.battery { id = "big", x = 10, y = 40, size = 24, charge = 0.5 } }
  ui.Sdf = Sdf
  morf.ipc.set = function(key, value)
    if value == "true" or value == "false" then value = value == "true"
    elseif tonumber(value) then value = tonumber(value) end
    signals[key]:set(value)
  end
  local function hex(c) return c and morf.color(c):hex():sub(1, 7) or "none" end
  local ADWAITA = { ink = "window_fg", good = "success_bg", warn = "warning_bg", bad = "destructive_bg", info = "info_bg" }
  morf.ipc.fill = function() return hex(fields["b-fill"].fill_color) end
  morf.ipc.role = function(name) local p = kit.theme.P() return hex(p[name] or p[ADWAITA[name]]) end
]==]

local function load(skin)
  test.load { source = HOST, size = { 200, 100 }, env = { SKIN = skin } }
  test.settle(1500)
end
local function set(key, value) test.ipc("set", key, tostring(value)) test.settle(1500) end
local function level() return test.get("b-level").width end
local function shown(id) return test.get(id).opacity > 0.99 end
local function hidden(id) return test.get(id).opacity < 0.01 end

for _, skin in ipairs { "base", "adwaita", "material", "tsugumori", "pixel" } do
  test.it(skin .. " draws the battery twice its size across, its frame, fill and marks", function()
    load(skin)
    local b, big = test.get("b"), test.get("big")
    test.eq({ b.width, b.height }, { 32, 16 })
    test.eq({ big.width, big.height }, { 48, 24 })
    for _, part in ipairs { "b-frame", "b-fill", "b-marks" } do test.truthy(test.find(part), part) end
    test.eq(#test.logs("error"), 0)
  end)

  test.it(skin .. " fills to the charge", function()
    load(skin)
    set("charge", 1)
    local full = level()
    test.truthy(full > 10, "a full battery fills its body")
    set("charge", 0.5)
    test.near(level(), full / 2, 2)
    set("charge", 0.25)
    test.near(level(), full / 4, 2)
    set("charge", 0)
    test.eq(level(), 0)
    set("charge", 0.01)
    test.truthy(level() > 0, "a sliver shows")
  end)

  test.it(skin .. " shows the bolt while charging, the leaf while saving, and a mark given instead", function()
    load(skin)
    test.truthy(hidden("b-mark"), "no mark at half charge on battery")
    set("charging", true)
    test.truthy(shown("b-mark"), "charging shows its mark")
    test.truthy(hidden("b-leaf"))
    set("saver", true)
    test.truthy(shown("b-leaf"), "power saving shows the leaf")
    set("mark", "")
    test.truthy(hidden("b-mark"), "an empty mark given hides it")
    set("mark", "shield")
    test.truthy(shown("b-mark"))
    set("mark", "-") set("charging", false) set("saver", false) set("plugged", true)
    test.truthy(shown("b-mark"), "on mains shows the plug")
    set("plugged", false) set("charge", 0.05)
    test.truthy(shown("b-mark"), "a critical charge shows the alert")
    test.eq(#test.logs("error"), 0) test.eq(#test.logs("warn"), 0)
  end)

  test.it(skin .. " fills in the state's role, and in the ink when plain", function()
    load(skin)
    test.eq(test.ipc("fill"), test.ipc("role", "ink"))
    set("charging", true)
    test.eq(test.ipc("fill"), test.ipc("role", "good"))
    set("plain", true)
    test.eq(test.ipc("fill"), test.ipc("role", "ink"))
    set("plain", false) set("charging", false) set("charge", 0.15)
    test.eq(test.ipc("fill"), test.ipc("role", "warn"))
    set("charge", 0.05)
    test.eq(test.ipc("fill"), test.ipc("role", "bad"))
    set("plugged", true)
    test.eq(test.ipc("fill"), test.ipc("role", "ink"), "on mains a low charge is not a warning")
    set("plugged", false) set("charge", 0.6) set("saver", true)
    test.eq(test.ipc("fill"), test.ipc("role", "info"))
  end)
end
