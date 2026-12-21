-- A Press written in Lua (kit.archetype) replacing morf-kit's for the
-- process: the kit's switch, check button and button keep their keys,
-- roles, states and signals in every shipped skin, and no native press is
-- made.
--
--     MORF_SPEC_FILTER=kit_archetype_toggle_spec cargo test -p morf --test lua_specs

local test = morf.test

local SKINS = { "base", "adwaita", "material", "tsugumori", "pixel" }

local HOST = [==[
  local ui = require("morf.ui")
  local native = require("morf.kit.native")
  local kit = require("lib.kit.skin_package").make(SKIN, { variant = "light" })

  -- A click checks a checkable press (a partial one fully), then clicks.
  local acted = 0
  local function activate(a)
    acted = acted + 1
    local s = a.state
    if s.checkable then
      local checked = s.partial or not s.checked
      s.partial = false
      if checked ~= s.checked then
        s.checked = checked
        a:raise("toggled", checked)
      end
    end
    a:raise("clicked")
  end
  kit.archetype("Press", {
    settings = native.settings("Press"), signals = native.signals("Press"),
    keys = native.keys("Press"), slots = native.slots("Press"),
    state = { checkable = false, checked = false, partial = false, holding = false, hold = 0 },
    click = activate,
    key = function(a, name, modifiers)
      if (name == "space" or name == "Return" or name == "KP_Enter") and (modifiers == "" or modifiers == "shift") then
        activate(a)
        return true
      end
      return false
    end,
  })

  local w = require("lib.kit.widgets")
  local log = {}
  local function note(what) return function(on) log[#log + 1] = what .. ":" .. tostring(on) end end
  local sw = w.switch { id = "sw", x = 10, y = 10, accessible_name = "Wi-Fi", on_toggled = note("sw") }
  local cb = w.check_button { id = "cb", x = 100, y = 10, label = "Agree", on_toggled = note("cb") }
  local push = w.button { id = "push", x = 10, y = 70, width = 90, height = 34, label = "Go",
    on_clicked = function() log[#log + 1] = "push" end }
  ui.Item { width = 400, height = 200, sw, cb, push }
  morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
  morf.ipc.acted = function() return acted end
  morf.ipc.native = function() return native.count() end
]==]

local function row(id) return test.accessible({ id = id })[1] end

for _, id in ipairs(SKINS) do
  test.it("keeps the switch, check button and button working in " .. id, function()
    test.load { source = HOST:gsub("SKIN", ("%q"):format(id)), size = { 400, 200 } }
    test.settle(200)
    test.truthy(test.get("sw").visible)
    test.eq(row("sw").role, "switch") test.eq(row("sw").name, "Wi-Fi") test.eq(row("sw").checked, false)
    test.eq(row("cb").role, "check_box") test.eq(row("cb").name, "Agree")
    test.eq(row("push").role, "button")

    test.click("sw") test.settle(50)
    test.eq(test.ipc("log"), "sw:true")
    test.eq(row("sw").checked, true)

    test.accessible_action(row("cb"), "focus") test.settle(20)
    test.key("space") test.settle(20)
    test.eq(row("cb").checked, true)
    test.key("Return") test.settle(20)
    test.key("a") test.settle(20)
    test.eq(test.ipc("log"), "cb:true,cb:false")
    test.eq(row("cb").checked, false)

    test.accessible_action(row("push"), "click") test.settle(20)
    test.eq(test.ipc("log"), "push")
    test.eq(test.ipc("acted"), 4)
    test.eq(test.ipc("native"), 0, "a native press was made")
    test.eq(#test.logs("error"), 0)
  end)
end
