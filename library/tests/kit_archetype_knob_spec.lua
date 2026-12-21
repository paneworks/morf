-- A new archetype written in Lua (kit.archetype): a knob, a rotary range.
-- Its keys, drag and signals, what a screen reader is told and may do,
-- its spring back to rest on the engine's ticker, its dial drawn as a
-- field by the base skin, and check.skin's warning for every skin that
-- leaves the dial undrawn.
--
--     MORF_SPEC_FILTER=kit_archetype_knob_spec cargo test -p morf --test lua_specs

local test = morf.test

local ROOT = "/tmp/morf-knob-spec-" .. tostring(morf.process_id)
local SKINS = { "base", "adwaita", "material", "tsugumori", "pixel" }

local DRAW = [==[
-- A knob's dial: a disc with a notch where its value points.
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")

local function notch(t)
  local span = t.to - t.from
  local turn = math.rad(-135 + 270 * (span ~= 0 and (t.value - t.from) / span or 0))
  local r = math.min(t.width, t.height) / 2 - 10
  return t.width / 2 + r * math.sin(turn) - 4, t.height / 2 - r * math.cos(turn) - 4
end

return function(S)
  S.Knob = {
    dial = function(t, spec)
      return ui.Sdf { anchors = { fill = true }, fill_color = tokens.role("knob"),
        ui.SdfShape { shape = "circle", anchors = { fill = true } },
        ui.SdfShape { id = (spec.id or "knob") .. "-notch", shape = "circle", operation = "subtract",
          width = 8, height = 8, x = function() return (notch(t)) end, y = function() return select(2, notch(t)) end },
      }
    end,
  }
end
]==]

local HOST = [==[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local check = require("lib.kit.check")
  local contract = require("lib.kit.contract")
  local kit = packages.make("base", { variant = "light", extend = { require("skins.dialed.draw") } })

  -- Sets the value, held to the range and its steps; `how` the signal a
  -- person's move raises besides value_changed.
  local function turn(a, value, how)
    local s = a.state
    local step = s.step > 0 and s.step or 1
    value = math.max(s.from, math.min(s.to, s.from + math.floor((value - s.from) / step + 0.5) * step))
    if value == s.value then return end
    s.value = value
    if how then a:raise(how, value) end
    a:raise("value_changed", value)
  end
  local STEPS = { Up = 1, Right = 1, Down = -1, Left = -1, Page_Up = 10, Page_Down = -10 }

  kit.archetype("Knob", {
    settings = { "from", "to", "step", "value", "rest" },
    signals = { "moved", "value_changed" },
    keys = { "Up", "Down", "Left", "Right", "Page_Up", "Page_Down", "Home", "End" },
    slots = { "dial" },
    role = "slider",
    state = { from = 0, to = 100, step = 1, value = 0, turning = false },
    widgets = { "knob" },
    axis = "y",
    press = function(a, _, y)
      a.grab_y, a.grab_value, a.spring = y, a.state.value, nil
      a.state.turning = true
    end,
    drag = function(a, _, y)
      local s = a.state
      turn(a, a.grab_value + (a.grab_y - y) / 100 * (s.to - s.from), "moved")
    end,
    release = function(a)
      a.state.turning = false
      if a.settings.rest ~= nil then a:animate() end
    end,
    key = function(a, name, modifiers)
      if modifiers ~= "" then return false end
      local s = a.state
      if STEPS[name] then turn(a, s.value + STEPS[name] * s.step, "moved") return true end
      if name == "Home" or name == "End" then turn(a, name == "Home" and s.from or s.to, "moved") return true end
      return false
    end,
    tick = function(a, ms)
      local s, rest = a.state, a.settings.rest
      if s.turning then return false end
      local at, stride = a.spring or s.value, (s.to - s.from) * ms / 500
      if math.abs(rest - at) <= stride then
        a.spring = nil
        turn(a, rest)
        return false
      end
      a.spring = at + (rest > at and stride or -stride)
      turn(a, a.spring)
      return true
    end,
    actions = { set_value = function(a, v) turn(a, tonumber(v) or a.state.value, "moved") return true end },
  })

  local w = require("lib.kit.widgets")
  local log = {}
  local gain, t = w.knob { id = "gain", x = 20, y = 20, width = 80, height = 80, from = 0, to = 10, value = 5,
    accessible_name = "Gain",
    on_moved = function(v) log[#log + 1] = "moved " .. v end,
    on_value_changed = function(v) log[#log + 1] = "changed " .. v end }
  local jog, jt = w.knob { id = "jog", x = 140, y = 20, width = 80, height = 80, from = 0, to = 10, value = 5, rest = 5,
    accessible_name = "Jog" }
  ui.Item { width = 300, height = 200, gain, jog }

  morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
  morf.ipc.value = function() return t.value, jt.value end
  morf.ipc.press = function() return t.press_x, t.press_y, t.down end
  morf.ipc.contract = function()
    local entry = contract.archetypes().Knob
    local group, widget, owner = contract.locate("knob")
    local types = require("lib.kit.luals")()
    return table.concat(entry.slots, ","), table.concat(entry.roles, ","), group, widget.name, owner,
      types:match("%-%-%-@class Kit%.Spec%.Knob\n(.-)\n\n") or ""
  end
  morf.ipc.use = function(id) packages.make(id, { variant = "light" }) end
  morf.ipc.slots = function() return table.concat(check.slots(kit), "\n") end
  morf.ipc.skin = function(id)
    local problems, notes = check.skin(id)
    local warnings = {}
    for _, note in ipairs(notes) do
      if note:find("^warning ") then warnings[#warnings + 1] = note end
    end
    return table.concat(problems, "\n"), table.concat(warnings, "\n")
  end
]==]

local function write(path, text) assert(morf.fs.write(path, text, { parents = true })) end
morf.fs.remove(ROOT, { recursive = true })
write(ROOT .. "/skins/dialed/skin.lua",
  [[return { api = 1, id = "dialed", name = "Dialed", draw = { "skins.dialed.draw" } }]])
write(ROOT .. "/skins/dialed/draw.lua", DRAW)

local function load()
  test.load { source = HOST, size = { 300, 200 }, runtime_path = { ROOT } }
  test.settle(200)
end

test.it("joins the widgets section with its widget, slots and roles, and the kit's types", function()
  load()
  local slots, roles, group, widget, owner, spec = test.ipc("contract")
  test.eq(slots, "background,dial,content")
  test.eq(roles, "slider")
  test.eq(group, "archetypes")
  test.eq(widget, "knob")
  test.eq(owner, "Knob")
  test.contains(spec, "---@field rest? any")
  test.contains(spec, "---@field on_value_changed? fun(...)")
end)

test.it("draws its dial as a field in base, the notch following the value", function()
  load()
  local dial = test.get("gain-dial")
  test.eq(dial.element, "Sdf")
  test.truthy(dial.visible)
  local before = test.get("gain-notch").x
  test.click("gain") test.key("End") test.settle(50)
  test.truthy(test.get("gain-notch").x > before + 10, "the notch did not turn")
  test.eq(test.ipc("slots"), "")
end)

test.it("turns by its keys, and passes on the keys it does not list", function()
  load()
  test.click("gain") test.settle(20)
  test.ipc("log")
  test.key("Up") test.settle(20)
  test.eq(test.ipc("log"), "moved 6,changed 6")
  test.key("End") test.key("Page_Down") test.settle(20)
  test.eq((test.ipc("value")), 0)
  test.key("Home") test.settle(20)
  test.eq(test.ipc("log"), "moved 10,changed 10,moved 0,changed 0")
  test.key("Up", "ctrl") test.key("a") test.settle(20)
  test.eq(test.ipc("log"), "")
  test.eq((test.ipc("value")), 0)
end)

test.it("turns by a drag up and down, and tells the skin where it was pressed", function()
  load()
  test.press(60, 60) test.settle(20)
  local x, y, down = test.ipc("press")
  test.near(x, 40, 1) test.near(y, 40, 1) test.eq(down, true)
  test.release(60, 60) test.settle(20)
  test.eq((test.ipc("press")), -1)
  test.ipc("log")
  test.drag({ 60, 60 }, { 60, 30 }, { steps = 6 }) test.settle(20)
  test.eq((test.ipc("value")), 8)
  test.contains(test.ipc("log"), "moved 8")
  test.drag({ 60, 60 }, { 60, 150 }, { steps = 8 }) test.settle(20)
  test.eq((test.ipc("value")), 0)
end)

test.it("springs back to rest on the engine's ticker once let go, then stops", function()
  load()
  test.drag({ 180, 60 }, { 180, 10 }, { steps = 5 })
  test.eq(select(2, test.ipc("value")), 10)
  test.advance(100)
  local halfway = select(2, test.ipc("value"))
  test.truthy(halfway < 10 and halfway > 5, "after 100 ms: " .. tostring(halfway))
  test.settle(2000)
  test.eq(select(2, test.ipc("value")), 5)
  test.truthy(test.settle(1000) < 1000, "the ticker kept running")
end)

test.it("tells a screen reader its role and value, and takes its value and steps", function()
  load()
  local row = test.accessible({ id = "gain" })[1]
  test.eq(row.role, "slider") test.eq(row.name, "Gain")
  test.eq(row.value, 5) test.eq(row.minimum, 0) test.eq(row.maximum, 10)
  test.accessible_action(row, "set_value", 7) test.settle(20)
  test.eq((test.ipc("value")), 7)
  test.accessible_action(test.accessible({ id = "gain" })[1], "increment") test.settle(20)
  test.eq((test.ipc("value")), 8)
  test.eq(test.accessible({ id = "gain" })[1].value, 8)
end)

test.it("keeps turning in a skin that does not draw it", function()
  load()
  test.ipc("use", "adwaita") test.settle(50)
  test.falsy(test.find("gain-dial"), "adwaita drew a dial")
  test.click("gain") test.key("Down") test.settle(20)
  test.eq((test.ipc("value")), 4)
  test.eq(#test.logs("error"), 0)
end)

test.it("is warned of by check.skin in every skin that leaves its dial undrawn", function()
  load()
  for _, id in ipairs(SKINS) do
    local problems, warnings = test.ipc("skin", id)
    test.eq(problems, "", id)
    test.eq(warnings, "warning archetype Knob: slot dial is not drawn", id)
  end
  local problems, warnings = test.ipc("skin", "dialed")
  test.eq(problems, "")
  test.eq(warnings, "")
end)
