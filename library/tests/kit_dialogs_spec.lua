-- Dialogs by libadwaita's rules: a dialog floating on a wide window and a
-- bottom sheet on a narrow one (morf-kit's popup.rs), can_close and its
-- close attempt, an alert's responses (alert.rs) by press, Return, Escape
-- and choose, the preferences dialog's search, subpages and toasts, the
-- about dialog's pages, and the persistent bottom sheet.
--
--     morf test --no-dbus library/tests/kit_dialogs_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  morf.surface.width, morf.surface.height = 800, 600
  local log = {}
  local function note(s) log[#log + 1] = s end
  local W = morf.signal("spec.W", 800)
  local root = ui.Item { width = function() return W:get() end, height = 600 }
  local outer = ui.Item { width = 800, height = 600, root }
  local dialog = w.dialog { id = "dialog", root = root, width = 320, height = 160, title = "Rename",
    on_close_attempt = function() note("attempt") end }
  local alert = w.alert_dialog { id = "alert", root = root, heading = "Discard changes?", body = "Gone for good.",
    responses = { { id = "cancel", label = "Cancel" }, { id = "discard", label = "Discard", appearance = "destructive" },
      { id = "save", label = "Save", appearance = "suggested" } },
    default_response = "save", close_response = "cancel",
    on_response = function(id) note("response:" .. id) end }
  local _, prefs = c.preferences_dialog { id = "prefs", root = root, search_enabled = true,
    pages = { { name = "General", groups = { { title = "Look", rows = { { kind = "action_row", title = "Dark style", subtitle = "Night" } } } } },
      { name = "Sound", groups = { { title = "Output", rows = { { kind = "action_row", title = "Volume" } } } } } } }
  local _, about = c.about_dialog { id = "about", root = root, application_name = "Morf", developer_name = "The Morf authors",
    version = "1.0", release_notes = "<p>Faster</p>", debug_info = "morf 1.0", license_type = "mit_x11",
    issue_url = "https://example.org/issues" }
  local sheet_node, sheet = w.bottom_sheet { id = "bs", width = 400, height = 600,
    content = ui.Item { width = 400, height = 600 }, sheet = ui.Item { width = 400, height = 300 },
    bottom_bar = ui.Item { width = 400, height = 56 }, on_open_changed = function(open) note("sheet:" .. tostring(open)) end }
  ui.reparent(sheet_node, root)
  morf.ipc.width = function(v) W:set(v) end
  morf.ipc.open = function(which) ({ dialog = dialog, alert = alert, prefs = prefs, about = about })[which].open() end
  morf.ipc.presented = function() return dialog.presented() end
  morf.ipc.can_close = function(on) dialog.set_can_close(on) end
  morf.ipc.choose = function() alert.choose(function(id) note("chose:" .. id) end) end
  morf.ipc.disable = function(id) alert.set_response_enabled(id, false) end
  morf.ipc.search = function(q) prefs.search(q) end
  morf.ipc.sub = function() prefs.push_subpage { title = "Advanced", content = ui.Item { id = "adv", width = 100, height = 40 } } end
  morf.ipc.subs = function() return prefs.subpages() end
  morf.ipc.toast = function() prefs.add_toast { title = "Saved", key = "saved" } end
  morf.ipc.about_pages = function() return table.concat(about.pages(), ",") end
  morf.ipc.about_page = function() return about.page() end
  morf.ipc.sheet = function(open) if open then sheet.open() else sheet.close() end end
  morf.ipc.sheet_open = function() return sheet.is_open() end
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  morf.ipc.appdata = function(xml, version, lang)
    local f, err = require("lib.kit.archetypes.dialog").appdata(xml, version, lang and { lang } or {})
    if not f then return "error: " .. tostring(err) end
    return table.concat({ f.application_name, f.developer_name, f.comments, f.application_icon, f.license_type or "-",
      f.website, f.issue_url, f.version, f.release_notes_version, f.release_notes }, "|")
  end
  morf.ipc.from_appdata = function() local about, err = w.show_about_dialog_from_appdata(root, "/nonexistent/app.metainfo.xml") return err ~= nil and about == nil end
  return outer
]]

local function load() test.load { source = HOST, size = { 800, 600 } } test.settle(100) end
local function near(a, b, what) test.truthy(math.abs(a - b) < 1, (what or "") .. ": " .. a .. " vs " .. b) end

test.it("a dialog floats on a wide window and is a bottom sheet on a narrow one", function()
  load()
  test.ipc("open", "dialog") test.settle(400)
  test.eq(test.ipc("presented"), "floating")
  local box = test.get("dialog")
  near(box.width, 320, "its own width")
  test.key("Escape") test.settle(400)
  test.ipc("width", 400) test.settle(100)
  test.ipc("open", "dialog") test.settle(400)
  test.eq(test.ipc("presented"), "bottom_sheet")
  box = test.get("dialog")
  near(box.width, 400, "as wide as the window")
  test.truthy(box.y + box.height >= 590, "at its foot: " .. box.y .. "+" .. box.height)
end)

test.it("a dialog that cannot close says it was tried", function()
  load()
  test.ipc("open", "dialog") test.settle(300)
  test.ipc("can_close", false) test.settle(20)
  test.key("Escape") test.settle(300)
  test.eq(test.ipc("log"), "attempt")
  test.truthy(test.get("dialog").visible, "still open")
end)

test.it("an alert's responses: a press, Return, Escape, and choose", function()
  load()
  test.ipc("open", "alert") test.settle(300)
  local discard = test.get("alert-response-discard")
  test.click(discard.x + discard.width / 2, discard.y + discard.height / 2) test.settle(300)
  test.eq(test.ipc("log"), "response:discard")
  test.ipc("open", "alert") test.settle(300)
  test.key("Escape") test.settle(300)
  test.eq(test.ipc("log"), "response:cancel", "Escape gives the close response")
  test.ipc("choose") test.settle(300)
  test.key("Return") test.settle(300)
  test.eq(test.ipc("log"), "response:save chose:save")
  test.ipc("disable", "save")
  test.ipc("open", "alert") test.settle(300)
  test.key("Return") test.settle(300)
  test.falsy(test.ipc("log"):find("save"), "a disabled default is not given")
end)

test.it("preferences: search across pages, a subpage, a toast", function()
  load()
  test.ipc("open", "prefs") test.settle(300)
  test.ipc("search", "volume") test.settle(100)
  local result = test.get("prefs-result-1")
  test.contains(test.text_of(result), "Volume")
  test.click(result.x + 20, result.y + result.height / 2) test.settle(400)
  test.truthy(test.find("prefs-switcher"))
  test.ipc("sub") test.settle(400)
  test.eq(test.ipc("subs"), 1)
  test.truthy(test.find("adv"))
  local back = test.get("prefs-back")
  test.click(back.x + back.width / 2, back.y + back.height / 2) test.settle(400)
  test.eq(test.ipc("subs"), 0)
  test.ipc("toast") test.settle(300)
  test.truthy(test.find("prefs-toasts-toast-saved"))
end)

test.it("the about dialog's pages follow its fields", function()
  load()
  test.eq(test.ipc("about_pages"), "about,whats_new,legal,troubleshooting")
  test.ipc("open", "about") test.settle(400)
  local row = test.get("about-row-troubleshooting")
  test.click(row.x + 40, row.y + row.height / 2) test.settle(700)
  test.eq(test.ipc("about_page"), "troubleshooting")
  local back = test.get("about-back-troubleshooting")
  test.click(back.x + back.width / 2, back.y + back.height / 2) test.settle(700)
  test.eq(test.ipc("about_page"), "about")
end)

test.it("a persistent bottom sheet opens and closes, by call and by its scrim", function()
  load()
  test.falsy(test.ipc("sheet_open"))
  local bar = test.get("bs-bar")
  test.click(bar.x + 50, bar.y + 20) test.settle(800)
  test.truthy(test.ipc("sheet_open"))
  test.eq(test.ipc("log"), "sheet:true")
  test.click(200, 100) test.settle(800)
  test.falsy(test.ipc("sheet_open"), "the scrim shuts it")
  test.eq(test.ipc("log"), "sheet:false")
end)

test.it("an AppStream metainfo gives the about dialog its fields", function()
  load()
  local xml = [==[<?xml version="1.0"?>
<component type="desktop-application">
  <id>org.example.Morf</id>
  <name>Morf</name>
  <name xml:lang="de">Morf DE</name>
  <summary>Shells &amp; apps</summary>
  <developer id="org.example"><name>The Morf authors</name></developer>
  <project_license>MIT</project_license>
  <url type="homepage">https://example.org</url>
  <url type="bugtracker">https://example.org/issues</url>
  <releases>
    <release version="1.1" date="2026-12-01"><description><p>Faster</p></description></release>
    <release version="1.0" date="2026-11-01"><description><p>First</p></description></release>
  </releases>
</component>]==]
  test.eq(test.ipc("appdata", xml),
    "Morf|The Morf authors|Shells & apps|org.example.Morf|mit_x11|https://example.org|https://example.org/issues|1.1|1.1|<p>Faster</p>")
  test.truthy(test.ipc("from_appdata"), "a file it cannot read gives nil and a message")
  test.contains(test.ipc("appdata", xml, "1.0", "de"), "Morf DE|", "the translation asked for")
  test.contains(test.ipc("appdata", xml, "1.0"), "|1.0|<p>First</p>", "the notes of the release asked for")
  test.contains(test.ipc("appdata", "<svg/>"), "error: ", "no metainfo")
end)
