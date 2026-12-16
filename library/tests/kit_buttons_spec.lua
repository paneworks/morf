-- Buttons by libadwaita's rules: the split button's two halves sharing
-- focus and keys (morf-kit's split.rs) and its direction; a button
-- content's mnemonic and its shrinking; a toggle group chosen by name, its
-- toggles' icons, labels, tooltips and enabled flags, and toggles as wide
-- as what they show.
--
--     morf test --no-dbus library/tests/kit_buttons_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  morf.surface.width, morf.surface.height = 800, 600
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local log = {}
  local function note(s) log[#log + 1] = s end
  local split_node, split = c.split_button { id = "split", x = 20, y = 20, width = 160, label = "Save",
    on_clicked = function() note("save") end, dropdown_tooltip = "More ways to save",
    items = { { label = "Save As…", on_clicked = function() note("save_as") end } },
    on_opened = function() note("opened") end, on_closed = function() note("closed") end }
  local up_node, up = c.split_button { id = "up", x = 20, y = 300, width = 160, label = "Up", direction = "up",
    items = { { label = "One" } } }
  local view = morf.signal("spec.view", "list")
  local group = w.toggle_group { id = "group", x = 20, y = 100, width = 300, height = 34,
    toggles = { w.toggle { name = "list", label = "List", icon_name = "list" },
      w.toggle { name = "grid", label = "Grid", tooltip = "Show a grid" },
      w.toggle { name = "off", label = "Off", enabled = false } },
    item_width = 100, item_id = function(i) return "toggle-" .. i end,
    active_name = function() return view:get() end,
    on_active_changed = function(i, name) view:set(name) note("active:" .. i .. ":" .. tostring(name)) end }
  local narrow = w.toggle_group { id = "narrow", x = 20, y = 160, height = 34, homogeneous = false,
    items = { { label = "A" }, { label = "A much longer one" } }, item_id = function(i) return "own-" .. i end }
  local content = w.button_content { id = "content", x = 20, y = 220, label = "_Save", use_underline = true,
    icon_name = "save" }
  local shrunk = w.button_content { id = "shrunk", x = 20, y = 260, width = 60, can_shrink = true,
    label = "A label far too long for sixty pixels" }
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  morf.ipc.view = function() return view:get() end
  morf.ipc.set_view = function(v) view:set(v) end
  morf.ipc.split = function(field) return split.t[field] end
  morf.ipc.up = function(field) return up.t[field] end
  morf.ipc.focus_main = function() split.focus("main") end
  morf.ipc.mnemonic = function(label)
    local out = {}
    for _, run in ipairs(require("lib.kit.archetypes.press").mnemonic(label)) do
      out[#out + 1] = type(run) == "table" and ("[" .. run.text .. "]") or run
    end
    return table.concat(out)
  end
  morf.ipc.focused = function() local n = morf.focus.get() return n and n.id or "none" end
  return ui.Item { width = 800, height = 600, split_node, up_node, group, narrow, content, shrunk }
]]

local function load() test.load { source = HOST, size = { 800, 600 } } test.settle(100) end
local function centre(id) local b = test.get(id) return b.x + b.width / 2, b.y + b.height / 2 end

test.it("a split button: the action, the arrow's menu, and the keys between them", function()
  load()
  test.click(centre("split")) test.settle(50)
  test.eq(test.ipc("log"), "save")
  test.click(centre("split-arrow")) test.settle(300)
  test.eq(test.ipc("log"), "opened")
  test.key("Escape") test.settle(300)
  test.eq(test.ipc("log"), "closed")
  test.ipc("focus_main") test.settle(30)
  test.key("Right") test.settle(30)
  test.eq(test.ipc("split", "focus"), "arrow")
  test.key("Down") test.settle(300)
  test.eq(test.ipc("log"), "opened", "Down on the arrow opens")
  test.key("Escape") test.settle(300)
  test.eq(test.ipc("log") .. "|" .. test.ipc("focused") .. "|" .. tostring(test.ipc("split", "open")), "closed|split-arrow|false")
  test.key("Left") test.settle(30)
  test.eq(test.ipc("split", "focus"), "main")
  test.key("Return") test.settle(50)
  test.eq(test.ipc("log"), "save")
end)

test.it("a split button's direction turns its arrow and where the menu opens", function()
  load()
  test.eq(test.ipc("up", "arrow_icon"), "expand_less")
  test.eq(test.ipc("up", "placement"), "top-end")
  test.eq(test.ipc("split", "arrow_icon"), "expand_more")
end)

test.it("a toggle group by name: chosen, followed, and its disabled toggle left alone", function()
  load()
  test.click(centre("toggle-2")) test.settle(50)
  test.eq(test.ipc("log"), "active:2:grid")
  test.eq(test.ipc("view"), "grid")
  test.click(centre("toggle-3")) test.settle(50)
  test.eq(test.ipc("view"), "grid", "a disabled toggle is not chosen")
  test.ipc("set_view", "list") test.settle(50)
  test.truthy(test.get("group").visible)
end)

test.it("toggles that are not homogeneous are as wide as what they show", function()
  load()
  local a, b = test.get("own-1"), test.get("own-2")
  test.truthy(b.width > a.width * 2, ("%g vs %g"):format(a.width, b.width))
end)

test.it("a button content's mnemonic and its shrinking", function()
  load()
  test.truthy(test.find("content"))
  test.eq(test.ipc("mnemonic", "_Save"), "[S]ave")
  test.eq(test.ipc("mnemonic", "Save _As__x"), "Save [A]s_x")
  test.truthy(test.get("shrunk").width <= 62, "shrunk to its width: " .. test.get("shrunk").width)
end)
