-- Dialogs by libadwaita's rules: a dialog floating on a wide window and a
-- bottom sheet on a narrow one (morf-kit's popup.rs), can_close and its
-- close attempt, an alert's responses (alert.rs) by press, Return, Escape
-- and choose, the preferences dialog's search, subpages and toasts, the
-- about dialog's pages, and the persistent bottom sheet.
--
--     MORF_SPEC_FILTER=kit_dialogs_spec cargo test -p morf --test lua_specs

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

local FOCUS = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  morf.surface.width, morf.surface.height = 900, 600
  local log = {}
  local root = ui.Item { width = 900, height = 600 }
  local input = ui.TextInput { id = "name", x = 20, y = 60, width = 200, height = 30 }
  local dialog = w.dialog { id = "dlg", root = root, width = 320, height = 160, title = "Rename",
    content = ui.Item { width = 320, height = 160, input }, focus_widget = input,
    default_widget = function() log[#log + 1] = "default" end }
  local plain = w.dialog { id = "plain", root = root, width = 320, height = 160, title = "Plain",
    content = ui.Item { width = 320, height = 160 },
    default_widget = { activate = function() log[#log + 1] = "activate" end } }
  local function alert(id, body, wide)
    return w.alert_dialog { id = id, root = root, heading = "<b>Bold</b> move", heading_use_markup = true,
      body = body, prefer_wide_layout = wide,
      responses = { { id = "cancel", label = "Cancel" }, { id = "go", label = "A rather long caption" } } }
  end
  local dialogs = { dlg = dialog, plain = plain, short = alert("short", "Brief."),
    long = alert("long", string.rep("words ", 20)), wide = alert("wide", string.rep("words ", 20), true) }
  local c = require("lib.kit.composites")
  local _, about = c.about_dialog { id = "ab", root = root, application_name = "Morf", website = "https://morf.dev",
    on_activate_link = function(url) log[#log + 1] = "link:" .. url return true end }
  local _, plain_about = c.about_dialog { id = "ab2", root = root, application_name = "Morf", website = "https://morf.dev" }
  dialogs.about, dialogs.plain_about = about, plain_about
  local page = c.preferences_page { id = "pp", y = 300, width = 500, height = 280, description = "What these do",
    description_centered = true, groups = { { title = "Look", rows = { { kind = "action_row", title = "Dark" } } } } }
  morf.ipc.open = function(which) dialogs[which].open() end
  morf.ipc.close = function(which) dialogs[which].close() end
  morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
  return ui.Item { width = 900, height = 600, page, root }
]]

test.it("a dialog focuses its focus widget and Return activates its default widget", function()
  test.load { source = FOCUS, size = { 900, 600 } } test.settle(100)
  test.ipc("open", "dlg") test.settle(400)
  test.truthy(test.get("name").focused, "the focus widget has focus")
  test.ipc("close", "dlg") test.settle(400)
  test.ipc("open", "plain") test.settle(400)
  test.key("Return") test.settle(50)
  test.eq(test.ipc("log"), "activate", "a handle's activate")
end)

test.it("an alert is as wide as its words, reads markup and prefers a wide layout when asked", function()
  test.load { source = FOCUS, size = { 900, 600 } } test.settle(100)
  test.ipc("open", "short") test.settle(400)
  test.eq(math.floor(test.get("short").width), 300, "short words: the narrowest")
  local names = {}
  for _, row in ipairs(test.accessible("short")) do names[#names + 1] = tostring(row.name or "") end
  local words = table.concat(names, " ")
  test.contains(words, "Bold move") test.falsy(words:find("<b>", 1, true), "markup, not tags")
  local a, b = test.get("short-response-cancel"), test.get("short-response-go")
  test.truthy(math.abs(a.y - b.y) > 10, "a caption too long to share stacks them")
  test.ipc("close", "short") test.settle(400)
  test.ipc("open", "long") test.settle(400)
  test.eq(math.floor(test.get("long").width), 372, "long words: the widest of the narrow layout")
  test.ipc("close", "long") test.settle(400)
  test.ipc("open", "wide") test.settle(400)
  test.eq(math.floor(test.get("wide").width), 600)
  a, b = test.get("wide-response-cancel"), test.get("wide-response-go")
  test.truthy(math.abs(a.y - b.y) < 2, "side by side while they fit")
end)

test.it("an about dialog's link goes to on_activate_link, else the URI launcher; a page's description", function()
  test.load { source = FOCUS, size = { 900, 600 } } test.settle(100)
  local description = test.get("pp-description")
  test.contains(test.text_of(description), "What these do")
  local page = test.get("pp")
  test.truthy(math.abs((description.x + description.width / 2) - (page.x + page.width / 2)) < 2, "centred")
  test.ipc("open", "about") test.settle(400)
  local link = test.get("ab-link-1")
  test.click(link.x + 40, link.y + link.height / 2) test.settle(100)
  test.eq(test.ipc("log"), "link:https://morf.dev")
  test.ipc("close", "about") test.settle(400)
  test.ipc("open", "plain_about") test.settle(400)
  link = test.get("ab2-link-1")
  test.click(link.x + 40, link.y + link.height / 2) test.settle(100)
  test.eq(#test.logs("error"), 0, "with no bus the launcher says why and nothing breaks")
end)
