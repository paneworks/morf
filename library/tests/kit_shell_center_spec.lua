-- The notification centre grown for a list its caller keeps (the
-- NotificationList archetype): keyed rows that keep their cards, a group's
-- pages and the caller's more, sections that head, fold and act, a
-- dismissal or a clear brought back, each row's actions through its card,
-- and the new rows drawn in every shipped skin.
--
--     morf test --no-dbus library/tests/kit_shell_center_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local log = {}
  local function note(...)
    local parts = {}
    for i = 1, select("#", ...) do
      local v = select(i, ...)
      parts[i] = type(v) == "table" and table.concat(v, ",") or tostring(v)
    end
    log[#log + 1] = table.concat(parts, ":")
  end
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  local root = ui.Item { width = 1000, height = 1000 }
  local items = morf.signal("spec.items", {})
  local more = morf.signal("spec.more", false)
  local held = morf.signal("spec.held", 0)
  local built, nodes, centers = 0, {}, {}
  local function build()
    for _, node in ipairs(nodes) do ui.destroy(node, true) end
    local w = require("lib.kit.widgets")
    local node, c = w.notification_center { id = "center", width = 420, headers = "always", page = 2,
      items = function() return items:get() end,
      sections = { { key = "later", title = "Later", counted = false, actions = { { name = "wake", label = "Wake" } } } },
      has_more = function() return more:get() end,
      undo = function() return held:get() end, undo_label = "Cleared",
      card = function(_, item) built = built + 1 return { app = item.app, summary = item.summary } end,
      on_dismissed = function(k, r) note("dismissed", k, r) end,
      on_cleared = function(keys) note("cleared", keys) end,
      on_undo = function(keys) note("undo", keys) end,
      on_load_more = function(g) note("more", g) end,
      on_section_action = function(k, a) note("action", k, a) end,
      on_section_toggled = function(k, on) note("folded", k, on) end }
    local own_node, own = w.notification_center { id = "own", x = 480,
      on_undo = function(ns) note("own-undo", ns) end, on_dismissed = function(n, r) note("own-gone", n, r) end }
    nodes, centers = { node, own_node }, { center = c, own = own }
    ui.reparent(node, root)
    ui.reparent(own_node, root)
  end
  morf.ipc.skin = function(id)
    local kit, why = packages.try(id, { variant = "dark" })
    if not kit then return "refused: " .. tostring(why) end
    build()
    return "ok"
  end
  morf.ipc.items = function(list) items:set(list) end
  morf.ipc.more = function(on) more:set(on) end
  morf.ipc.held = function(n) held:set(n) end
  morf.ipc.built = function() return built end
  morf.ipc.call = function(which, method, ...) return centers[which][method](...) end
  morf.ipc.state = function(which, field) return centers[which].t[field] end
  morf.ipc.card = function(key) local card = centers.center.card(key) return card and card.id or false end
  return root
]]

local function load(skin)
  test.load { source = HOST, size = { 1000, 1000 } }
  test.settle(50)
  test.eq(test.ipc("skin", skin or "base"), "ok")
  test.settle(50)
end

local function mail(n)
  local list = {}
  for i = 1, n do list[i] = { key = "m" .. i, app = "Mail", summary = "Mail " .. i } end
  return list
end

test.it("keeps the card of each key that stays, under its group's header", function()
  load()
  test.ipc("items", { { key = "a", app = "Mail", summary = "One" }, { key = "b", app = "Mail", summary = "Two" },
    { key = "c", app = "Chat", summary = "Hi" } })
  test.settle(50)
  test.truthy(test.find("center-group-Mail"), "Mail is headed")
  test.truthy(test.find("center-group-Chat"), "a group of one is headed too")
  test.truthy(test.find("center-note-a"))
  test.falsy(test.find("center-note-b"), "a shut group shows its first")
  test.eq(test.ipc("card", "a"), "center-note-a", "a row's card by its key")
  test.eq(test.ipc("card", "b"), false, "none while it is not laid out")
  local made = test.ipc("built")
  test.ipc("items", { { key = "a", app = "Mail", summary = "One" }, { key = "d", app = "Chat", summary = "New" },
    { key = "c", app = "Chat", summary = "Hi" } })
  test.settle(50)
  test.eq(test.ipc("built"), made + 1, "only the new key made a card")
  test.eq(test.ipc("state", "center", "count"), 3)
  test.click("center-note-a-close") test.settle(30)
  test.eq(test.ipc("log"), "dismissed:a:dismissed", "the card's own close")
  test.truthy(test.find("center-note-a"), "the caller takes it out, not the centre")
end)

test.it("shows an expanded group a page at a time, and asks the caller for more", function()
  load()
  test.ipc("items", mail(5)) test.settle(50)
  test.click("center-group-Mail-expand") test.settle(50)
  test.truthy(test.find { id = "center-note-m2", visible = true })
  test.falsy(test.find("center-note-m3"), "a page of two")
  test.click("center-group-Mail-more") test.settle(50)
  test.truthy(test.find { id = "center-note-m4", visible = true })
  test.falsy(test.find("center-note-m5"))
  test.falsy(test.find { id = "center-more", visible = true }, "the caller has no more")
  test.ipc("more", true) test.settle(30)
  test.click("center-more-button") test.settle(30)
  test.eq(test.ipc("log"), "more:Mail more:nil")
end)

test.it("heads a section, folds it away and asks for its actions", function()
  load()
  test.ipc("items", { { key = "a", app = "Mail", summary = "Now" },
    { key = "z", app = "Mail", section = "later", summary = "Later" } })
  test.settle(50)
  test.truthy(test.find { id = "center-section-later", visible = true })
  test.truthy(test.find { id = "center-note-z", visible = true })
  test.eq(test.ipc("state", "center", "count"), 1, "what is held for later does not count")
  test.click("center-section-later-wake") test.settle(30)
  test.click("center-section-later-toggle") test.settle(50)
  test.falsy(test.find("center-note-z"), "folded away")
  test.truthy(test.find { id = "center-section-later", visible = true }, "its heading stays")
  test.eq(test.ipc("log"), "action:later:wake folded:later:true")
  test.ipc("items", { { key = "y", app = "Mail", section = "later", summary = "Later too" },
    { key = "z", app = "Mail", section = "later", summary = "Later" } })
  test.ipc("call", "center", "collapse", "later", false) test.settle(50)
  test.falsy(test.find("center-note-z"), "shut, the group shows its first")
  test.ipc("call", "center", "expand", "Mail", true) test.settle(50)
  test.truthy(test.find { id = "center-note-z", visible = true }, "the group as it stands now, not one it left")
  test.eq(test.ipc("log"), "folded:later:false")
end)

test.it("brings a clear back, the caller's or its own", function()
  load()
  test.ipc("items", { { key = "a", app = "Mail", summary = "One" }, { key = "b", app = "Chat", summary = "Two" } })
  test.settle(50)
  test.click("center-clear") test.settle(30)
  test.eq(test.ipc("log"), "dismissed:a:cleared dismissed:b:cleared cleared:a,b")
  test.falsy(test.find { id = "center-undo", visible = true }, "the caller says what can come back")
  test.ipc("held", 2) test.settle(30)
  test.truthy(test.find { id = "center-undo", visible = true })
  test.click("center-undo-button") test.settle(30)
  test.eq(test.ipc("log"), "undo:a,b", "the keys the clear took")
  test.falsy(test.find { id = "center-undo", visible = true })
  test.ipc("held", 3) test.settle(30)
  test.truthy(test.find { id = "center-undo", visible = true })
  test.ipc("call", "center", "restore") test.settle(30)
  test.eq(test.ipc("log"), "undo:")
  local one = test.ipc("call", "own", "add", { app = "Mail", summary = "One" })
  test.ipc("call", "own", "add", { app = "Chat", summary = "Two" })
  test.ipc("call", "own", "dismiss", one) test.settle(30)
  test.eq(test.ipc("state", "own", "count"), 1)
  test.click("own-undo-button") test.settle(30)
  test.eq(test.ipc("state", "own", "count"), 2)
  test.truthy(test.find("own-note-1"), "its card again")
  test.eq(test.ipc("log"), "own-gone:1:dismissed own-undo:1")
end)

test.it("draws the new rows in every shipped skin", function()
  for _, id in ipairs { "base", "adwaita", "material", "tsugumori", "pixel" } do
    load(id)
    test.ipc("items", { { key = "a", app = "Mail", summary = "One" },
      { key = "z", app = "Mail", section = "later", summary = "Later" } })
    test.ipc("more", true) test.ipc("held", 1)
    test.settle(50)
    for _, part in ipairs { "center-group-Mail", "center-section-later", "center-section-later-toggle",
      "center-group-later-Mail", "center-undo-button", "center-more-button" } do
      test.truthy(test.find { id = part, visible = true }, id .. " " .. part)
    end
    test.eq(#test.logs("error"), 0, id)
  end
end)
