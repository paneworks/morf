-- The shell archetypes (morf-kit's desktop/, lib.kit.archetypes): each
-- one's keys, role and signals, its build in every shipped skin with every
-- slot drawn, and what each does when pressed, typed at and timed.
--
--     morf test --no-dbus library/tests/kit_shell_archetypes_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local contract = require("lib.kit.contract")
  local control = require("lib.kit.control")
  local packages = require("lib.kit.skin_package")
  local log = {}
  local function note(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    log[#log + 1] = table.concat(parts, ":")
  end
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end

  local function join(list) return table.concat(list or {}, ",") end
  morf.ipc.contract = function(name)
    local a = contract.shell.archetypes[name]
    return join(a.keys), join(a.signals), join(a.slots), join(a.settings)
  end
  morf.ipc.role = function(name, widget)
    local role, item = control.roles(name, widget)
    return role, item or ""
  end
  morf.ipc.located = function(widget)
    local group, _, archetype = contract.locate(widget)
    return group, archetype
  end

  local root = ui.Item { width = 1400, height = 1000 }
  local revealed
  morf.ipc.revealed = function() return revealed end
  local built, made = {}, {}
  local function add(name, node, ...)
    built[#built + 1] = node
    made[name] = { node, ... }
    ui.reparent(node, root)
  end
  local function build_all()
    for _, node in ipairs(built) do ui.destroy(node, true) end
    built, made = {}, {}
    local w = require("lib.kit.widgets")
    add("panel", w.panel { id = "panel", edge = "top", size = 32, autohide = true, hide_delay = 300,
      start = { ui.Item { width = 20, height = 20 } },
      on_revealed = function(v) revealed = v end })
    add("dock", w.app_dock { id = "dock", y = 60, edge = "bottom", magnify = 1,
      items = { { name = "Files", icon = "folder", running = true }, { name = "Web", icon = "public" } },
      on_activated = function(i) note("activated", i) end, on_launched = function(i) note("launched", i) end,
      on_context = function(i) note("context", i) end })
    local results = morf.signal("spec.results", {})
    add("launcher", w.launcher { id = "launcher", x = 500, y = 0, rows = 4, results = function() return results:get() end,
      on_query_changed = function(q)
        note("query", q)
        local out = {}
        if q ~= "" then for i = 1, 3 do out[i] = { title = q .. i } end end
        results:set(out)
      end,
      on_activated = function(i) note("open", i) end, on_dismissed = function() note("dismissed") end })
    add("ws", w.workspace_indicator { id = "ws", x = 0, y = 140, count = 4, current = 1, occupied = { 2 },
      on_activated = function(i) note("workspace", i) end })
    add("tray", w.tray_icon { id = "tray", x = 200, y = 140, icon = "wifi", title = "Network", has_menu = true,
      on_activated = function() note("tray") end, on_menu_requested = function() note("menu") end,
      on_secondary_activated = function() note("secondary") end })
    add("card", w.notification_card { id = "card", x = 0, y = 200, summary = "Mail", body = "Three new", timeout = 1000,
      actions = { { key = "open", label = "Open" } },
      on_dismissed = function(r) note("card", r) end, on_action_invoked = function(k) note("action", k) end })
    add("center", w.notification_center { id = "center", x = 0, y = 320, on_dismissed = function(n, r) note("gone", n, r) end })
    add("osd", w.level_osd { id = "osd", x = 400, y = 600, kind = "volume", timeout = 500,
      on_hidden = function() note("hidden") end })
    add("tile", w.quick_tile { id = "tile", x = 600, y = 600, icon = "wifi", title = "Wi-Fi", has_detail = true,
      on_toggled = function(on) note("toggled", on) end, on_detail_toggled = function(on) note("detail", on) end,
      on_long_pressed = function() note("long") end })
    add("lock", w.lock_form { id = "lock", x = 800, y = 600, fingerprint = true, max_attempts = 2, lockout = 1000,
      on_submitted = function(p) note("submitted", p) end, on_rejected = function(m) note("rejected", m) end,
      on_locked = function(ms) note("locked", ms) end, on_accepted = function() note("accepted") end })
    local typed = morf.signal("spec.held.length", 0)
    morf.ipc.held = function(n) typed:set(n) end
    add("held", w.lock_form { id = "held", x = 800, y = 760, font_size = 19, length = function() return typed:get() end,
      on_submitted = function() note("held", typed:get()) end, on_rejected = function(m) note("refused", m) end })
    add("greeter", w.greeter { id = "greeter", x = 900, y = 120, users = { { name = "Ada" }, { name = "Grace" } },
      sessions = { "GNOME", "Sway" }, on_user_changed = function(i) note("user", i) end,
      on_user_activated = function(i) note("activated", i) end,
      on_session_changed = function(i) note("session", i) end })
    add("osk", w.osk { id = "osk", y = 720, width = 600, send = function(e)
      local mods = {}
      for name in pairs(e.mods or {}) do mods[#mods + 1] = name end
      table.sort(mods)
      note("typed", e.text or e.key, table.concat(mods, "+"))
    end })
    local order = morf.signal("spec.pin.order", require("lib.shell.osk").PIN)
    morf.ipc.scramble = function(keys) order:set(keys) end
    add("pin", w.osk { id = "pin", mode = "pin", x = 1100, y = 800, width = 300, names = { enter = "Unlock" },
      order = function() return order:get() end, send = function(e) note("pin", e.text or e.key) end })
    add("switcher", w.window_switcher { id = "switcher", x = 700, y = 300,
      windows = { { title = "One" }, { title = "Two" }, { title = "Three" } },
      on_activated = function(i) note("switched", i) end, on_canceled = function() note("canceled") end })
    add("wallpaper", w.wallpaper { id = "wallpaper", z = -10, fit = "fill", dim = 0.25 })
    return "ok"
  end

  morf.ipc.skin = function(id)
    local kit, why = packages.try(id, { variant = "dark" })
    if not kit then return "refused: " .. tostring(why) end
    local problems, coverage = require("lib.kit.check").shell(kit)
    local status = build_all()
    return status, join(problems), coverage.drawn .. "/" .. coverage.slots, coverage.own
  end

  morf.ipc.call = function(name, method, ...)
    local entry = made[name]
    local handle = entry[3] or entry[2]
    if name == "center" or name == "lock" or name == "held" or name == "osk" then handle = entry[2] end
    return handle[method](...)
  end
  morf.ipc.state = function(name, field)
    local entry = made[name]
    local t = entry[2]
    if name == "launcher" then t = entry[3] end
    if name == "center" or name == "lock" or name == "held" then t = entry[2].t end
    if name == "osk" then t = entry[3] end
    return t[field]
  end
  morf.ipc.focus = function(name) morf.focus.set(made[name][1], true) end
  morf.ipc.type_size = function(name) return made[name][2].input.font_size end
  morf.ipc.touch_board = function()
    local heard = {}
    local function hear(kind) return function(id) heard[#heard + 1] = kind .. ":" .. tostring(id) end end
    add("touched", require("lib.kit.widgets").osk { id = "touched", y = 560, width = 600,
      touch = { down = hear("down"), move = hear("move"), up = hear("up"), cancel = hear("cancel"),
        blocked = function() return false end } })
    morf.ipc.heard = function() return table.concat(heard, " ") end
  end
  -- The shell group's composites, rebuilt on the archetypes.
  local composites = {}
  morf.ipc.composites = function()
    local c = require("lib.kit.composites")
    local placed, stack = c.notification { id = "notes", x = 900, y = 400, inline = true, timeout = 1000,
      on_dismissed = function(_, reason) note("note", reason) end }
    ui.reparent(placed, root)
    composites.stack = stack
    local _, osd = c.osd { id = "vol", root = root, value = 0.5, timeout = 500 }
    composites.osd = osd
    local tray = c.tray_item { id = "item", x = 300, y = 140, title = "Item", icon = "", status = "needs_attention",
      child = ui.Item { id = "item-picture", anchors = { center_in = true }, width = 16, height = 16 },
      on_activated = function() note("item") end }
    ui.reparent(tray, root)
    return "ok"
  end
  morf.ipc.notify = function(n) return composites.stack.notify(n) end
  morf.ipc.stack = function(verb, ...) return composites.stack[verb](...) end
  morf.ipc.osd = function(verb) return composites.osd[verb]() end
  morf.ipc.build = build_all
]]

local function load(skin)
  test.load { source = HOST, size = { 1400, 1000 } }
  test.settle(100)
  return test.ipc("skin", skin or "base")
end

test.it("lists each archetype's keys, signals and slots from morf-kit", function()
  test.load { source = HOST, size = { 1400, 1000 } }
  local keys, signals, slots = test.ipc("contract", "Launcher")
  test.contains(keys, "Return") test.contains(keys, "Escape") test.contains(keys, "ctrl+n")
  test.contains(signals, "query_changed") test.contains(signals, "dismissed")
  test.eq(slots, "background,caption,field,filters,highlight,result,empty,content")
  keys, signals = test.ipc("contract", "WindowSwitcher")
  test.contains(keys, "ISO_Left_Tab") test.contains(signals, "canceled")
  keys, signals = test.ipc("contract", "AuthForm")
  test.eq(keys, "Return,KP_Enter,Escape") test.contains(signals, "locked")
  keys, signals = test.ipc("contract", "Greeter")
  test.contains(keys, "alt+Up") test.contains(signals, "session_changed")
  keys, signals = test.ipc("contract", "Keyboard")
  test.eq(keys, "") test.contains(signals, "struck")
  keys, signals = test.ipc("contract", "Panel")
  test.contains(signals, "revealed") test.contains(signals, "zone_changed")
  keys, signals = test.ipc("contract", "AppDock")
  test.contains(keys, "shift+F10") test.contains(signals, "launched")
  keys, signals = test.ipc("contract", "TrayItem")
  test.contains(signals, "secondary_activated") test.contains(signals, "menu_requested")
  keys, signals = test.ipc("contract", "Notification")
  test.contains(keys, "Delete") test.contains(signals, "action_invoked")
  keys, signals = test.ipc("contract", "NotificationList")
  test.contains(signals, "group_toggled")
  keys, signals = test.ipc("contract", "Osd")
  test.contains(signals, "shown") test.contains(signals, "hidden")
  keys, signals = test.ipc("contract", "QuickTile")
  test.contains(signals, "detail_toggled")
  keys, signals = test.ipc("contract", "Workspaces")
  test.contains(signals, "activated")
  keys, signals = test.ipc("contract", "Backdrop")
  test.contains(signals, "changed")
end)

test.it("gives each archetype a role, and its items theirs", function()
  test.load { source = HOST, size = { 1400, 1000 } }
  local function role(name, widget) return table.concat({ test.ipc("role", name, widget) }, "/") end
  test.eq(role("Panel", "panel"), "toolbar/")
  test.eq(role("AppDock", "app_dock"), "toolbar/button")
  test.eq(role("Launcher", "launcher"), "dialog/list_box_option")
  test.eq(role("Workspaces", "workspace_indicator"), "tab_list/tab")
  test.eq(role("TrayItem", "tray_icon"), "button/")
  test.eq(role("Notification", "notification_card"), "status/")
  test.eq(role("NotificationList", "notification_center"), "list/list_item")
  test.eq(role("Osd", "level_osd"), "meter/")
  test.eq(role("QuickTile", "quick_tile"), "toggle_button/")
  test.eq(role("AuthForm", "lock_form"), "form/")
  test.eq(role("Greeter", "greeter"), "radio_group/radio_button")
  test.eq(role("Keyboard", "osk"), "group/button")
  test.eq(role("WindowSwitcher", "window_switcher"), "list_box/list_box_option")
  test.eq(role("Backdrop", "wallpaper"), "image/")
  test.eq({ test.ipc("located", "app_dock") }, { "shell", "AppDock" })
end)

test.it("builds every shell archetype in every shipped skin, every slot drawn", function()
  for _, id in ipairs { "base", "adwaita", "material", "tsugumori", "pixel" } do
    local status, problems, coverage, own = load(id)
    test.eq(status, "ok", id)
    test.eq(problems, "", id)
    test.eq(coverage, "76/76", id)
    if id ~= "base" and id ~= "pixel" then test.truthy(own > 0, id .. " draws its own") end
    test.settle(100)
    for _, part in ipairs { "panel", "dock-item-1", "launcher-result-1", "ws-1", "tray", "card-close", "center-clear",
      "tile-detail", "lock", "greeter-user-2", "switcher-window-1", "wallpaper" } do
      if part ~= "launcher-result-1" and part ~= "center-clear" and part ~= "switcher-window-1" then
        test.truthy(test.find(part), id .. " " .. part)
      end
    end
  end
end)

test.it("a panel's sections take shell archetypes straight from their constructors", function()
  test.load { size = { 800, 120 }, source = [[
    local ui = require("morf.ui")
    require("lib.kit.app").kit()
    local w = require("lib.kit.widgets")
    local picked = 0
    morf.ipc.picked = function() return picked end
    local root = ui.Item { width = 800, height = 120 }
    ui.reparent(w.panel { id = "bar", edge = "top", size = 38,
      start = { w.workspace_indicator { id = "ws", count = 4, current = 1, on_activated = function(i) picked = i end } },
      ["end"] = { w.tray_icon { id = "tray", icon = "wifi", title = "Network" } } }, root)
    return root
  ]] }
  test.settle(100)
  test.truthy(test.find("tray"), "the tray icon sits in the end section")
  test.click("ws-3")
  test.settle(30)
  test.eq(test.ipc("picked"), 3)
end)

test.it("a panel hides after the pointer leaves and shows when it comes back", function()
  load()
  test.move(100, 10) test.settle(50)
  test.move(100, 500) test.settle(50)
  test.advance(400) test.settle(100)
  test.eq(test.ipc("revealed"), false)
  test.near(test.ipc("state", "panel", "offset"), 30, 0.01)
end)

test.it("a dock activates an app, opens another with the middle button, asks for a menu", function()
  load()
  test.click("dock-item-2") test.settle(50)
  test.click("dock-item-1", { button = "middle" }) test.settle(50)
  test.click("dock-item-1", { button = "right" }) test.settle(50)
  test.eq(test.ipc("log"), "activated:2 launched:1 context:1")
end)

test.it("a launcher finds as it is typed at and opens the current result", function()
  load()
  test.click("launcher-query") test.settle(30)
  test.type("ab") test.settle(50)
  test.eq(test.ipc("state", "launcher", "count"), 3)
  test.key("Down") test.key("Return") test.settle(50)
  test.contains(test.ipc("log"), "open:2")
  test.key("Escape") test.settle(30)
  test.key("Escape") test.settle(30)
  test.contains(test.ipc("log"), "dismissed")
end)

test.it("a workspace indicator asks for the workspace pressed", function()
  load()
  test.click("ws-3") test.settle(50)
  test.eq(test.ipc("log"), "workspace:3")
end)

test.it("a workspace indicator's item size and names may be bindings", function()
  test.load { size = { 200, 200 }, source = [[
    local ui = require("morf.ui")
    require("lib.kit.app").kit()
    local w = require("lib.kit.widgets")
    local long, group = morf.signal("spec.long", 20), morf.signal("spec.group", 0)
    morf.ipc.grow = function() long:set(30) group:set(10) end
    local root = ui.Item { width = 200, height = 200 }
    local node, t = w.workspace_indicator { id = "ws", count = 3, current = 2, orientation = "vertical",
      spacing = 0, padding = 0, item_width = 40, item_height = function() return long:get() end,
      names = function(i) return "Desk " .. (group:get() + i) end }
    morf.ipc.current = function() return t.current_y, t.current_height end
    ui.reparent(node, root)
    return root
  ]] }
  test.settle(100)
  test.eq(test.get("ws").height, 60)
  test.eq({ test.get("ws-2").y, test.get("ws-2").height }, { 20, 20 })
  test.eq({ test.ipc("current") }, { 20, 20 })
  test.eq(test.accessible({ id = "ws-3" })[1].name, "Desk 3")
  test.ipc("grow") test.settle(400)
  test.eq(test.get("ws").height, 90)
  test.eq({ test.get("ws-2").y, test.get("ws-2").height }, { 30, 30 })
  test.eq({ test.ipc("current") }, { 30, 30 })
  test.eq(test.accessible({ id = "ws-3" })[1].name, "Desk 13")
end)

test.it("a tray icon activates, and asks for its menu on a secondary press", function()
  load()
  test.click("tray") test.settle(30)
  test.click("tray", { button = "right" }) test.settle(30)
  test.click("tray", { button = "middle" }) test.settle(30)
  test.eq(test.ipc("log"), "tray menu secondary")
end)

test.it("a notification goes when its time is up, held while the pointer is on it", function()
  load()
  test.move("card") test.settle(30)
  test.advance(1500) test.settle(50)
  test.eq(test.ipc("log"), "", "held")
  test.move(1300, 900) test.settle(30)
  test.advance(1100) test.settle(50)
  test.eq(test.ipc("log"), "card:timeout")
end)

test.it("a notification's action and close button dismiss it", function()
  load()
  test.click("card-action-1") test.settle(50)
  test.eq(test.ipc("log"), "action:open card:action")
end)

test.it("a notification centre groups by app and dismisses a group at once", function()
  load()
  local a = test.ipc("call", "center", "add", { app = "Mail", summary = "One" })
  test.ipc("call", "center", "add", { app = "Mail", summary = "Two" })
  test.ipc("call", "center", "add", { app = "Chat", summary = "Hi" })
  test.settle(100)
  test.eq(test.ipc("state", "center", "count"), 3)
  test.truthy(test.find("center-group-1"), "a header for Mail's two")
  test.click("center-group-1-dismiss") test.settle(50)
  local gone = test.ipc("log")
  test.contains(gone, "gone:" .. a .. ":dismissed")
  test.eq(test.ipc("state", "center", "count"), 1)
  test.click("center-clear") test.settle(50)
  test.contains(test.ipc("log"), "cleared")
end)

test.it("an osd shows a level, then hides", function()
  load()
  test.ipc("call", "osd", "show", "volume", 0.4, false) test.settle(30)
  test.eq(test.ipc("state", "osd", "visible"), true)
  test.advance(600) test.settle(50)
  test.eq(test.ipc("state", "osd", "visible"), false)
  test.eq(test.ipc("log"), "hidden")
end)

test.it("a quick tile toggles, and its arrow opens the details", function()
  load()
  test.click("tile") test.settle(30)
  test.click("tile-detail") test.settle(30)
  test.eq(test.ipc("log"), "toggled:true detail:true")
end)

test.it("a quick tile's long press is told, and does not toggle it", function()
  load()
  local tile = test.get("tile")
  local x, y = tile.x + 30, tile.y + tile.height / 2
  test.move(x, y) test.press(x, y) test.advance(700) test.release(x, y) test.settle(30)
  test.eq(test.ipc("log"), "long")
  test.eq(test.ipc("state", "tile", "active"), false)
end)

test.it("a notification card holds content of its own, and keeps its keys", function()
  test.load { size = { 600, 400 }, source = [[
    local ui = require("morf.ui")
    require("lib.kit.app").kit()
    local w = require("lib.kit.widgets")
    local log = {}
    morf.ipc.log = function() return table.concat(log, " ") end
    local root = ui.Item { width = 600, height = 400 }
    local own = ui.Item { id = "own", width = 300, height = 90 }
    local card = w.notification_card { id = "card", x = 20, y = 20, content = own, timeout = 0,
      on_dismissed = function(r) log[#log + 1] = "dismissed:" .. r end,
      on_long_pressed = function() log[#log + 1] = "long" end }
    morf.ipc.focus = function() morf.focus.set(card, true) end
    ui.reparent(card, root)
    return root
  ]] }
  test.settle(100)
  test.near(test.get("card").height, 90, 0.5)
  test.truthy(test.find("own"))
  test.falsy(test.find("card-summary"), "its own text is not built")
  test.falsy(test.find { id = "card-close", element = "MouseArea" }, "nor its close button")
  local card = test.get("card")
  local x, y = card.x + 40, card.y + 40
  test.move(x, y) test.press(x, y) test.advance(700) test.release(x, y) test.settle(30)
  test.ipc("focus") test.key("Delete") test.settle(30)
  test.eq(test.ipc("log"), "long dismissed:dismissed")
end)

test.it("an osd carries nodes of its own over its drawing", function()
  test.load { size = { 600, 400 }, source = [[
    local ui = require("morf.ui")
    require("lib.kit.app").kit()
    local w = require("lib.kit.widgets")
    local root = ui.Item { width = 600, height = 400 }
    local node, _, ctl = w.level_osd { id = "osd", x = 100, y = 100, timeout = 1000,
      ui.Item { id = "face", width = 40, height = 20 } }
    morf.ipc.show = function() ctl.show("volume", 0.5) end
    ui.reparent(node, root)
    return root
  ]] }
  test.settle(50)
  test.falsy(test.find { id = "face", visible = true }, "hidden until shown")
  test.ipc("show") test.settle(50)
  test.truthy(test.find { id = "face", visible = true })
end)

test.it("a password form waits for its answer and locks after too many", function()
  load()
  test.click("lock-input") test.settle(30)
  test.type("hunter2") test.settle(30)
  test.eq(test.ipc("state", "lock", "length"), 7)
  test.truthy(test.get("lock-dot-7").visible, "a mark for each character")
  test.falsy(test.get("lock-dot-8").visible)
  test.key("Return") test.settle(30)
  test.eq(test.ipc("log"), "submitted:hunter2")
  test.eq(test.ipc("state", "lock", "phase"), "pending")
  test.ipc("call", "lock", "result", false, "Wrong") test.settle(30)
  test.eq(test.ipc("log"), "rejected:Wrong")
  test.key("Return") test.settle(30)
  test.ipc("call", "lock", "result", false, "Wrong") test.settle(30)
  test.contains(test.ipc("log"), "locked:1000")
  test.eq(test.ipc("state", "lock", "phase"), "locked")
  test.advance(1100) test.settle(50)
  test.eq(test.ipc("state", "lock", "phase"), "idle")
end)

test.it("a password form stands still until it waits", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local form = require("lib.kit.widgets").lock_form { id = "still", width = 300 }
    return ui.Item { width = 400, height = 200, form }
  ]==], size = { 400, 200 } }
  test.settle(1000)
  test.truthy(test.settle(1000) < 100, "its spinner turns unseen")
end)

test.it("a password form empties at once, even while it waits", function()
  load()
  test.click("lock-input") test.type("abc") test.key("Return") test.settle(30)
  test.eq(test.ipc("state", "lock", "phase"), "pending")
  test.ipc("call", "lock", "clear") test.settle(30)
  test.eq(test.get("lock-input").text, "")
  test.eq(test.ipc("state", "lock", "length"), 0, "the length goes with the text")
  test.eq(test.ipc("state", "lock", "phase"), "pending", "the answer is still awaited")
end)

test.it("a password form held by its host follows its length and submits for it", function()
  load()
  test.eq(test.ipc("type_size", "held"), 19, "its type the size it was given")
  test.ipc("held", 3) test.settle(30)
  test.eq(test.ipc("state", "held", "length"), 3)
  test.truthy(test.get("held-dot-3").visible)
  test.falsy(test.get("held-dot-4").visible)
  test.click("held-input") test.type("x") test.settle(30)
  test.eq(test.ipc("state", "held", "length"), 3, "its input takes nothing")
  test.ipc("call", "held", "submit") test.settle(30)
  test.eq(test.ipc("state", "held", "phase"), "pending")
  test.ipc("call", "held", "result", false, "No") test.settle(30)
  test.eq(test.ipc("log"), "held:3 refused:No")
  test.ipc("held", 0) test.settle(30)
  test.eq(test.ipc("state", "held", "phase"), "idle")
  test.falsy(test.get("held-dot-1").visible)
  test.ipc("call", "held", "submit", 2) test.settle(30)
  test.ipc("call", "held", "ask") test.settle(30)
  test.eq(test.ipc("state", "held", "phase"), "idle", "another question, nothing refused")
  test.eq(test.ipc("state", "held", "shake"), 1)
end)

test.it("a greeter chooses a user and a session by press", function()
  load()
  test.click("greeter-user-2") test.settle(30)
  test.click("greeter-session") test.settle(30)
  test.click("greeter-user-2") test.settle(30)
  test.eq(test.ipc("log"), "user:2 session:2 activated:2")
end)

test.it("an on-screen keyboard's shift types once in capitals", function()
  load()
  test.click("osk.key.full.letters.shift") test.settle(30)
  test.click("osk.key.full.letters.q") test.settle(30)
  test.click("osk.key.full.letters.q") test.settle(30)
  test.eq(test.ipc("log"), "typed:Q: typed:q:")
  test.eq(test.ipc("state", "osk", "shift"), "off")
end)

test.it("an on-screen keyboard with touch hears contacts between its keys", function()
  load()
  test.ipc("touch_board") test.settle(30)
  local q, w = test.get("touched.key.full.letters.q"), test.get("touched.key.full.letters.w")
  local x, y = (q.x + q.width + w.x) / 2, q.y + q.height / 2
  test.truthy(w.x - (q.x + q.width) >= 2, "the keys have a gap")
  test.touch("down", 3, x, y) test.touch("move", 3, x, y + 40) test.touch("up", 3, x, y + 40)
  test.settle(30)
  test.eq(test.ipc("heard"), "down:3 move:3 up:3")
end)

test.it("a PIN pad types the key at each place, and the keys move where its order puts them", function()
  load()
  local spoken = {}
  for _, row in ipairs(test.accessible()) do spoken[row.id or ""] = row.name end
  test.eq({ spoken["pin.key.pin.letters.5"], spoken["pin.key.pin.letters.10"], spoken["pin.key.pin.letters.12"] },
    { "5", "Backspace", "Unlock" })
  for _, place in ipairs { 1, 11, 10, 12 } do test.click("pin.key.pin.letters." .. place) test.settle(30) end
  test.eq(test.ipc("log"), "pin:1 pin:0 pin:backspace pin:enter")
  test.ipc("scramble", { "9", "8", "7", "6", "5", "4", "3", "2", "1", "enter", "0", "backspace" }) test.settle(30)
  for _, place in ipairs { 1, 10 } do test.click("pin.key.pin.letters." .. place) test.settle(30) end
  test.eq(test.ipc("log"), "pin:9 pin:enter")
  local one, three = test.get("pin.key.pin.letters.1"), test.get("pin.key.pin.letters.3")
  test.truthy(three.x + three.width - one.x > 280, "the keys do not span the pad")
end)

test.it("a window switcher opens on the window before, steps, and commits", function()
  load()
  test.ipc("call", "switcher", "open", 1) test.settle(30)
  test.eq(test.ipc("state", "switcher", "current"), 2)
  test.key("Tab", "alt") test.settle(30)
  test.ipc("call", "switcher", "release") test.settle(30)
  test.eq(test.ipc("log"), "switched:3")
  test.ipc("call", "switcher", "open", -1) test.settle(30)
  test.key("Escape") test.settle(30)
  test.eq(test.ipc("log"), "canceled")
end)

test.it("a window switcher stands each window where it is placed, its highlight on the current one's box", function()
  test.load { size = { 800, 600 }, source = [[
    local ui = require("morf.ui")
    local boxes = { { 10, 10, 200, 100 }, { 220, 10, 80, 100 }, { 10, 120, 290, 60 } }
    local node, t, ctl = require("lib.kit.widgets").window_switcher { id = "sw", width = 320, height = 200,
      windows = { { title = "A" }, { title = "B" }, { title = "C" } },
      place = function(i) local b = boxes[i] or { 0, 0, 0, 0 } return b[1], b[2], b[3], b[4] end }
    morf.ipc.open = function() ctl.open(1) end
    morf.ipc.box = function() return { t.current_x, t.current_y, t.current_width, t.current_height } end
    return ui.Item { width = 800, height = 600, node }
  ]] }
  test.ipc("open") test.settle(30)
  test.eq(test.ipc("box"), { 220, 10, 80, 100 })
  local third = test.get("sw-window-3")
  test.eq({ third.x, third.y, third.width, third.height }, { 10, 120, 290, 60 })
  test.key("Tab") test.settle(30)
  test.eq(test.ipc("box"), { 10, 120, 290, 60 })
end)

test.it("a window switcher not held stays when Alt comes up, and goes when canceled", function()
  test.load { size = { 800, 600 }, source = [[
    local ui = require("morf.ui")
    local log = {}
    local node, t, ctl = require("lib.kit.widgets").window_switcher { id = "sw", hold = false,
      windows = { { title = "A" }, { title = "B" } },
      on_activated = function(i) log[#log + 1] = "activated:" .. i end,
      on_canceled = function() log[#log + 1] = "canceled" end }
    morf.ipc.open = function() ctl.open(1) end
    morf.ipc.cancel = function() ctl.cancel() end
    morf.ipc.is_open = function() return t.open end
    morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
    return ui.Item { width = 800, height = 600, node }
  ]] }
  test.ipc("open") test.settle(30)
  test.key("Alt_L", { phase = "up" }) test.settle(30)
  test.truthy(test.ipc("is_open"), "letting go of Alt committed it")
  test.ipc("cancel") test.settle(30)
  test.eq(test.ipc("log"), "canceled")
  test.falsy(test.ipc("is_open"))
end)

test.it("a workspace indicator places its items, hears more presses and marks a drop target", function()
  test.load { size = { 800, 400 }, source = [[
    local ui = require("morf.ui")
    local log = {}
    local function note(s) log[#log + 1] = s end
    local node, t, ctl = require("lib.kit.widgets").workspace_indicator { id = "ws", count = 3, current = 1,
      width = 600, height = 200,
      place = function(i) return 10 + (i - 1) * 200, 20, 180, 120 end,
      item_content = function(i) return ui.Item { id = "ws-own-" .. i, anchors = { fill = true } } end,
      on_activated = function(i) note("activated:" .. i) end,
      on_reactivated = function(i) note("again:" .. i) end,
      on_secondary_pressed = function(i, x, y) note("menu:" .. i .. ":" .. math.floor(x) .. ":" .. math.floor(y)) end,
      on_rename_requested = function(i) note("rename:" .. i) end,
      on_reorder_requested = function(a, b) note("reorder:" .. a .. ":" .. b) end }
    morf.ipc.target = function(i) ctl.configure("target", i) end
    morf.ipc.state = function(f) return t[f] end
    morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
    return ui.Item { width = 800, height = 400, node }
  ]] }
  test.settle(50)
  local b = test.get("ws-2")
  test.eq({ b.x, b.y, b.width, b.height }, { 210, 20, 180, 120 })
  test.truthy(test.find("ws-own-2"), "the configuration's content rides in the item")
  test.eq({ test.ipc("state", "current_x"), test.ipc("state", "current_width") }, { 10, 180 })
  test.click("ws-1") test.settle(30)
  test.eq(test.ipc("log"), "again:1")
  test.click(250, 60, { button = "right" }) test.settle(30)
  test.eq(test.ipc("log"), "menu:2:250:60")
  test.advance(500)
  test.click("ws-3") test.click("ws-3") test.settle(30)
  test.eq(test.ipc("log"), "activated:3 activated:3 rename:3")
  test.advance(500)
  test.drag({ 60, 60 }, { 460, 60 }, { steps = 8 }) test.settle(30)
  test.eq(test.ipc("log"), "reorder:1:3")
  test.eq(test.ipc("state", "dragged"), 0)
  test.ipc("target", 2) test.settle(30)
  test.eq(test.ipc("state", "target"), 2)
end)

test.it("a launcher keeps the rows whose keys stay, sizes rows by kind and passes over headings", function()
  test.load { size = { 800, 600 }, source = [[
    local ui = require("morf.ui")
    local list = morf.signal("spec.list", {
      { key = "h", kind = "heading", title = "Apps" }, { key = "a", title = "Alpha" },
      { key = "b", title = "Beta", height = 60 }, { key = "s", kind = "heading", title = "More" },
      { key = "c", title = "Gamma" } })
    local log = {}
    local node, _, t, ctl = require("lib.kit.widgets").launcher { id = "l", width = 400,
      results = function() return list:get() end, row_heights = { heading = 20 }, skip_kinds = { "heading" },
      on_activated = function(i) log[#log + 1] = "open:" .. i end }
    local kept
    morf.ipc.mark = function() for _, r in ipairs(ctl.rows()) do if r.index == 2 then kept = r.node end end end
    morf.ipc.kept = function()
      for _, r in ipairs(ctl.rows()) do if r.node == kept then return r.index end end
      return 0
    end
    morf.ipc.narrow = function()
      list:set { { key = "x", title = "New" }, { key = "y", title = "Newer" }, { key = "a", title = "Alpha again" } }
    end
    morf.ipc.state = function(f) return t[f] end
    morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
    return ui.Item { width = 800, height = 600, node }
  ]] }
  test.settle(50)
  test.eq(test.ipc("state", "current"), 2, "a heading is never current")
  test.eq(test.get("l-result-3").height, 60, "a result's own height")
  test.eq(test.get("l-result-5").y - test.get("l-result-4").y, 20, "a heading as tall as its kind")
  test.click("l-query") test.settle(30)
  test.key("Down") test.key("Down") test.settle(30)
  test.eq(test.ipc("state", "current"), 5, "past the second heading")
  test.eq(test.ipc("state", "current_height"), 44)
  test.key("Return") test.settle(30)
  test.eq(test.ipc("log"), "open:5")
  test.ipc("mark") test.ipc("narrow") test.settle(50)
  test.eq(test.ipc("kept"), 3, "the row keyed a stayed, now third")
  test.truthy(test.find { text = "Alpha again", visible = true }, "it shows what it is now")
end)

test.it("a launcher builds only the rows in sight", function()
  test.load { size = { 800, 600 }, source = [[
    local ui = require("morf.ui")
    local results = {}
    for i = 1, 100 do results[i] = { key = i, title = "Row " .. i } end
    local node = require("lib.kit.widgets").launcher { id = "l", width = 400, rows = 5, results = results }
    return ui.Item { width = 800, height = 600, node }
  ]] }
  test.settle(50)
  test.truthy(test.find { id = "l-result-5" })
  test.falsy(test.find { id = "l-result-40" }, "a row far out of sight was built")
  test.click("l-query")
  for _ = 1, 5 do test.key("Page_Down") end
  test.settle(50)
  test.truthy(test.find { id = "l-result-41" }, "the current row was not built")
  test.falsy(test.find { id = "l-result-2" }, "a row scrolled far away stayed")
end)

test.it("a launcher keeps a bound current while its results change under it", function()
  test.load { size = { 800, 600 }, source = [[
    local ui = require("morf.ui")
    local list = morf.signal("spec.list", { { title = "A" }, { title = "B" } })
    local at = morf.signal("spec.at", 2)
    local heard = {}
    local node, _, t = require("lib.kit.widgets").launcher { id = "l", width = 400, wrap = true,
      results = function() return list:get() end, current = function() return at:get() end,
      on_current_changed = function(i) heard[#heard + 1] = i at:set(i) end }
    morf.ipc.swap = function()
      list:set { { title = "C" }, { title = "D" }, { title = "E" }, { title = "F" } }
      at:set(4)
    end
    morf.ipc.current = function() return t.current end
    morf.ipc.heard = function() return table.concat(heard, " ") end
    return ui.Item { width = 800, height = 600, node }
  ]] }
  test.settle(50)
  test.eq(test.ipc("current"), 2)
  test.ipc("swap") test.settle(50)
  test.eq(test.ipc("current"), 4, "the caller's, not the first")
  test.eq(test.ipc("heard"), "", "nothing told back")
  test.click("l-query") test.key("Down") test.settle(30)
  test.eq(test.ipc("heard"), "1")
end)

test.it("a launcher hears the configuration's keys first, asks where a step goes and lays out its caption and filters", function()
  test.load { size = { 800, 600 }, source = [[
    local ui = require("morf.ui")
    local log = {}
    local results = {}
    for i = 1, 6 do results[i] = { title = "Result " .. i } end
    local node, _, t = require("lib.kit.widgets").launcher { id = "l", width = 400, rows = 3,
      results = results, caption_height = 30, filters_height = 40,
      caption = ui.Item { id = "spec-caption", anchors = { fill = true } },
      filters = ui.Item { id = "spec-filters", anchors = { fill = true } },
      fit = function(total) return math.min(total, 100) end,
      on_key = function(_, _, modifiers, _, name)
        if name == "Tab" then log[#log + 1] = "tab" return true end
        return false
      end,
      step = function(current, step) if step < 0 and current == 1 then log[#log + 1] = "history" return current end end,
      on_dismissed = function() log[#log + 1] = "dismissed" end }
    morf.ipc.state = function(f) return t[f] end
    morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
    return ui.Item { width = 800, height = 600, node }
  ]] }
  test.settle(50)
  test.eq(test.get("spec-caption").y, 12)
  test.eq(test.get("spec-caption").height, 30)
  test.eq(test.ipc("state", "field_y"), 50)
  test.eq(test.get("spec-filters").y, 102)
  test.eq(test.ipc("state", "list_y"), 150)
  test.eq(test.ipc("state", "list_height"), 100, "the list fits what it is given")
  test.click("l-query") test.settle(30)
  test.key("Tab") test.settle(30)
  test.eq(test.ipc("state", "current"), 1, "Tab was the configuration's")
  test.key("Up") test.settle(30)
  test.eq(test.ipc("state", "current"), 1)
  test.eq(test.ipc("log"), "tab history")
  test.key("Down") test.key("Down") test.key("Down") test.settle(30)
  test.eq(test.ipc("state", "current"), 4, "the usual step where the hook says nothing")
  test.eq(test.ipc("state", "scroll_y"), 76, "scrolled to keep it in view")
end)

test.it("the shell composites keep their handles on the archetypes", function()
  load()
  test.eq(test.ipc("composites"), "ok")
  local key = test.ipc("notify", { title = "Mail", body = "Three new", actions = { { label = "Open" } } })
  test.settle(100)
  test.truthy(test.find("notes-note-" .. key))
  test.truthy(test.find("notes-close-" .. key))
  test.truthy(test.find("notes-action-" .. key .. "-1"))
  test.eq(test.ipc("stack", "count"), 1)
  test.ipc("stack", "expand", key) test.settle(50)
  test.advance(1100) test.settle(100)
  test.contains(test.ipc("log"), "note:timeout")
  test.eq(test.ipc("stack", "count"), 0)
  key = test.ipc("notify", { title = "Again" }) test.settle(100)
  test.click("notes-close-" .. key) test.settle(50)
  test.eq(test.ipc("log"), "note:closed")
  test.ipc("osd", "show") test.settle(50)
  test.eq(test.ipc("osd", "is_open"), true)
  test.truthy(test.find("vol-level"))
  test.advance(600) test.settle(50)
  test.eq(test.ipc("osd", "is_open"), false)
  local item, picture = test.get("item"), test.get("item-picture")
  test.truthy(picture.x >= item.x and picture.x + picture.width <= item.x + item.width, "the picture rides in the item")
  test.click("item") test.settle(30)
  test.eq(test.ipc("log"), "item")
end)

test.it("a notification swiped sideways goes through the dismiss verb, one let go short springs back", function()
  load()
  test.eq(test.ipc("composites"), "ok")
  local key = test.ipc("notify", { title = "Short" }) test.settle(100)
  local card = test.get("notes-note-" .. key)
  local x, y = card.x + 40, card.y + 20
  test.press(x, y)
  for i = 1, 8 do test.advance(40) test.move(x + i * 5, y) end
  test.advance(200)
  test.truthy(test.get("notes-note-" .. key).x > card.x + 20, "it follows the drag")
  test.release(x + 40, y)
  test.settle(1500)
  test.near(test.get("notes-note-" .. key).x, card.x, 0.5, "springs back")
  test.eq(test.ipc("stack", "count"), 1)
  test.drag({ x, y }, { x + 160, y }, { steps = 8 })
  test.settle(1500)
  test.eq(test.ipc("stack", "count"), 0)
  test.contains(test.ipc("log"), "note:swiped")
end)
