-- lib.kit.actions (GAction by name) and what reaches it: a button's
-- `action_name`, a toast's action, a shortcuts item's accelerators; an
-- alert dialog's response labels, removal and formatted words; an about
-- dialog's other apps.
--
--     MORF_SPEC_FILTER=kit_actions_alert_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local actions = require("lib.kit.actions")
  local dialog = require("lib.kit.archetypes.dialog")
  local log = {}
  actions.add("win.say", function(target) log[#log + 1] = "say:" .. tostring(target) end)
  actions.set_accels_for_action("win.say", { "<Control>s" })
  local page = ui.Item { width = 800, height = 600 }
  local btn = w.button { id = "btn", label = "Say", action_name = "win.say::hi" }
  local item = c.shortcuts_item { id = "item", title = "Say", action_name = "win.say", y = 60 }
  local overlay_node, overlay = c.toast_overlay { id = "toasts", width = 800, height = 600 }
  local alert = dialog.alert_dialog { id = "al", root = page, heading = "Delete?",
    responses = { { id = "cancel", label = "Cancel" }, { id = "delete", label = "Delete", appearance = "destructive" } } }
  local about_node, about = c.about_dialog { id = "ab", root = page, app_name = "Gallery", developer_name = "Morf",
    other_apps = { { appid = "dev.morf.Notes", name = "Notes", summary = "Write things down" } } }
  ui.Item { width = 800, height = 600, page, btn, item, overlay_node }
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  morf.ipc.disable = function() actions.set_enabled("win.say", false) end
  morf.ipc.toast = function()
    local t = w.toast { title = "Saved", button_label = "Undo" }
    t.set_detailed_action_name("win.say('undo')")
    overlay.add_toast(t)
  end
  morf.ipc.alert = function()
    alert.set_response_label("cancel", "Keep")
    alert.remove_response("delete")
    alert.format_body("%d files", 3)
    alert.open()
  end
  morf.ipc.alert_info = function() return alert.get_response_label("cancel"), alert.has_response("delete"), alert.get_body() end
  morf.ipc.about = function() about.open() end
]]

local function load() test.load { source = HOST, size = { 800, 600 } } test.settle(100) end

test.it("a button's action runs with its target, and follows the action's enabled", function()
  load()
  test.click("btn") test.settle(50)
  test.eq(test.ipc("log"), "say:hi")
  test.ipc("disable") test.settle(50)
  test.click("btn") test.settle(50)
  test.eq(test.ipc("log"), "")
  test.truthy(test.find { text = "Ctrl" } or test.find { text = "S" }, "the item shows the action's keys")
end)

test.it("a toast's button activates its detailed action", function()
  load()
  test.ipc("toast") test.settle(400)
  test.click(test.get { text = "Undo" }) test.settle(100)
  test.eq(test.ipc("log"), "say:undo")
end)

test.it("an alert's responses relabel and go; its body formats", function()
  load()
  test.ipc("alert") test.settle(400)
  local label, has, body = test.ipc("alert_info")
  test.eq(label, "Keep") test.falsy(has) test.eq(body, "3 files")
  test.truthy(test.find { text = "Keep" }) test.falsy(test.find { text = "Delete" })
  test.truthy(test.find { text = "3 files" })
end)

test.it("an about dialog lists the developer's other apps", function()
  load()
  test.ipc("about") test.settle(400)
  test.truthy(test.find { text = "Other Apps by Morf" })
  test.truthy(test.find { text = "Notes" })
end)
