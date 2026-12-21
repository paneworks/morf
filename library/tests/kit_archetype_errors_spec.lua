-- kit.archetype's refusals: a name, an impl or a field it cannot take, a
-- widget another archetype has, a replacement short of the native's
-- contract; a refused one changes nothing. And, in a build that audits
-- them, a signal, key or state field its contract does not list, and a
-- popup's own keys.
--
--     MORF_SPEC_FILTER=kit_archetype_errors_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local archetype = require("lib.kit.archetype")
  local contract = require("lib.kit.contract")
  local native = require("morf.kit.native")
  local P = { settings = native.settings("Press"), signals = native.signals("Press"),
    keys = native.keys("Press"), slots = native.slots("Press") }
  local function without(list, drop)
    local out = {}
    for _, v in ipairs(list) do if v ~= drop then out[#out + 1] = v end end
    return out
  end
  local CASES = {
    name = { 42, {} },
    lowercase = { "knob", {} },
    impl = { "Knob", "spin" },
    field = { "Knob", { pres = function() end } },
    settings = { "Knob", { settings = { "value", 3 } } },
    handler = { "Knob", { press = true } },
    actions = { "Knob", { actions = { set_value = "yes" } } },
    widget = { "Knob", { widgets = { "button" } } },
    display = { "Knob", { widgets = { "label" } } },
    section = { "Knob", { section = "nowhere" } },
    policy = { "Knob", { focus_policy = "sometimes" } },
    short = { "Press", { settings = without(P.settings, "hold"), signals = without(P.signals, "toggled"),
      keys = without(P.keys, "KP_Enter"), slots = without(P.slots, "badge") } },
    moved = { "Press", { settings = P.settings, signals = P.signals, keys = P.keys, slots = P.slots,
      section = "windows" } },
  }
  morf.ipc.why = function(case)
    local c = CASES[case]
    local ok, problem = pcall(archetype.define, c[1], c[2])
    return ok and "accepted" or tostring(problem)
  end
  morf.ipc.untouched = function()
    return contract.archetypes().Knob == nil, archetype.is_lua("Press"), archetype.is_lua("Knob"),
      contract.locate("knob") == nil
  end
  morf.ipc.superset = function()
    local settings = {}
    for i, v in ipairs(P.settings) do settings[i] = v end
    settings[#settings + 1] = "wobble"
    archetype.define("Press", { settings = settings, signals = P.signals, keys = P.keys, slots = P.slots })
    local node = require("lib.kit.control").make("Press", "button", { wobble = true, label = "Wobbly" })
    return archetype.is_lua("Press"), table.concat(contract.archetypes().Press.settings, ","), node ~= nil
  end
  morf.ipc.audits = function()
    archetype.define("Loose", {
      signals = { "spun" }, keys = { "Up" }, state = { turns = 0 },
      key = function(a, name)
        if name == "x" then a:raise("flipped") end
        return true
      end,
      click = function(a) a.state.wobble = 1 end,
      press = function(a) a.state.turns = nil end,
      release = function(a) a:animate() end,
    })
    local N = archetype.native
    local id = N.new("Loose", {})
    local function try(...)
      local ok, problem = pcall(N.send, id, ...)
      return ok and "ok" or tostring(problem)
    end
    return select(3, native.base()), try("key", "Up", "", "", 0), try("key", "Down", "", "", 0),
      try("key", "x", "", "x", 0), try("clicked"), try("pressed", 1, 1, 10, 10, "left", ""), try("released")
  end
  morf.ipc.popup_keys = function()
    local function try(keys)
      local ok, problem = pcall(archetype.own_keys, "Popup", keys)
      return ok and "ok" or tostring(problem)
    end
    local noop = function() return true end
    return select(3, native.base()), try { Escape = noop, Down = noop, Home = noop, Return = noop, q = noop },
      try { Delete = noop }
  end
]==]

local function load() test.load { source = HOST } test.settle(50) end

test.it("refuses what it cannot take, saying why, and changes nothing", function()
  load()
  for case, want in pairs {
    name = "kit.archetype(42): an archetype's name is one capitalised word, as Press or Knob",
    lowercase = "kit.archetype(knob): an archetype's name is one capitalised word",
    impl = "kit.archetype(Knob): its impl is a table, not string",
    field = "kit.archetype(Knob): pres is no field of an archetype (settings, signals, keys, slots",
    settings = "its settings must be a list of names",
    handler = "its press must be a function",
    actions = "its actions must be a table of functions by name",
    widget = "widget button is already Press's",
    display = "widget label is already a display entry",
    section = "its section must be widgets, windows or editor",
    policy = "its focus_policy must be auto, tab, click, strong or none",
    short = "kit.archetype(Press): it replaces morf-kit's Press, so it takes at least its settings, signals, keys "
      .. "and slots; it lacks settings hold; signals toggled; keys KP_Enter; slots badge",
    moved = "a replacement keeps its archetype's section",
  } do
    test.contains(test.ipc("why", case), want, case)
  end
  local knob, press, lua_knob, no_widget = test.ipc("untouched")
  test.truthy(knob, "Knob joined the contract")
  test.falsy(press, "Press was replaced")
  test.falsy(lua_knob, "Knob was registered")
  test.truthy(no_widget, "knob joined the contract")
end)

test.it("takes a replacement that is a superset of the native's contract", function()
  load()
  local lua, settings, made = test.ipc("superset")
  test.truthy(lua)
  test.contains(settings, ",hold,wobble")
  test.truthy(made)
  test.eq(#test.logs("error"), 0)
end)

test.it("holds a Lua archetype to its contract as morf-kit's are", function()
  load()
  local audits, up, down, flipped, wobble, turns, animate = test.ipc("audits")
  test.eq(up, "ok")
  test.contains(turns, "Loose's state field `turns` takes a value, not nil")
  test.contains(wobble, "Loose has no state field `wobble`")
  test.contains(animate, "Loose has no tick to animate")
  if audits then
    test.contains(down, "Loose used the key Down, which its contract does not list")
    test.contains(flipped, "Loose raised `flipped`, which its contract does not list")
  else
    test.eq(down, "ok")
    test.eq(flipped, "ok")
  end
end)

test.it("holds a popup's own keys, a menu's and a dialog's, to its contract", function()
  load()
  local audits, menu, delete = test.ipc("popup_keys")
  test.eq(menu, "ok")
  if audits then
    test.contains(delete, "Popup answers the key Delete, which its contract does not list")
  else
    test.eq(delete, "ok")
  end
end)
