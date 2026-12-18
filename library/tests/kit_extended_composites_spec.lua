-- Extended composites: overlay, floating_button (and speed dial),
-- floating_toolbar, infinite_canvas, drawing_canvas, info_bar, breadcrumb,
-- and command_palette.
--
--     morf test --no-dbus library/tests/kit_extended_composites_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.adwaita").make { variant = "dark" }
  local w = require("lib.kit.widgets")
  local log = {}
  local function note(s) log[#log + 1] = s end

  local root
  local fab, fab_h = w.floating_button { id = "fab", icon = "add", actions = {
    { id = "fab-doc", icon = "description", label = "Doc", on_clicked = function() note("doc") end },
  } }
  local bar = w.floating_toolbar { id = "bar", pill = true, items = {
    { id = "bar-a", icon = "brush", on_clicked = function() note("brush") end },
    "separator",
    { id = "bar-b", icon = "share", on_clicked = function() note("share") end },
  } }
  local ov = w.overlay { id = "ov", width = 320, height = 220,
    child = ui.Rect { anchors = { fill = true }, color = "#222226" },
    overlays = { { node = bar, align = "top_center", margin = 8 }, { node = fab, align = "bottom_end", margin = 12 } } }

  local info, info_h = w.info_bar { id = "info", x = 340, y = 10, width = 300, tone = "success",
    title = "Saved", description = "All changes persisted.", closable = true,
    button_label = "View", on_button_clicked = function() note("view") end }

  local crumbs = w.breadcrumb { id = "crumbs", x = 340, y = 90, items = { "Root", "Dir", "File" },
    on_selected = function(i) note("crumb:" .. i) end }

  local inf, inf_h = w.infinite_canvas { id = "inf", x = 0, y = 230, width = 400, height = 220 }
  local draw_c, draw_h = w.drawing_canvas { id = "draw", x = 410, y = 230, width = 360, height = 220 }

  root = ui.Item { width = 800, height = 480, ov, info, crumbs, inf, draw_c }
  local _, pal = w.command_palette { id = "pal", root = root, commands = {
    { title = "Run Build", shortcut = "Ctrl+B", on_run = function() note("build") end },
    { title = "Open Settings", on_run = function() note("settings") end },
  } }

  morf.ipc.log = function() return table.concat(log, ",") end
  morf.ipc.add_card = function() inf_h.add_item("rect") return #inf_h.items() end
  morf.ipc.clear_draw = function() draw_h.clear() return #draw_h.items() end
  morf.ipc.open_pal = function() pal.open() return true end
  morf.ipc.info_visible = function() return info_h.is_visible() end
  return root
]]

local function load() test.load { source = HOST, size = { 800, 480 } } test.settle(200) end

test.it("expands speed dial FAB, triggers floating toolbar and breadcrumbs", function()
  load()
  test.click("fab") test.settle(250)
  test.truthy(test.find { id = "fab-doc", visible = true })
  test.click("fab-doc") test.settle(200)
  test.click("bar-a") test.settle(100)
  test.click("crumbs-crumb-1") test.settle(100)
  test.eq(test.ipc("log"), "doc,brush,crumb:1")
end)

test.it("runs info_bar action and dismisses it", function()
  load()
  test.click("info-action") test.settle(100)
  test.eq(test.ipc("info_visible"), true)
  test.click("info-close") test.settle(100)
  test.eq(test.ipc("info_visible"), false)
  test.eq(test.ipc("log"), "view")
end)

test.it("adds items to infinite canvas and clears drawing canvas", function()
  load()
  test.eq(test.ipc("add_card"), 5)
  test.eq(test.ipc("clear_draw"), 0)
end)

test.it("opens command palette and executes a command", function()
  load()
  test.ipc("open_pal") test.settle(250)
  test.truthy(test.find { id = "pal-search", visible = true })
  test.key("Return") test.settle(200)
  test.eq(test.ipc("log"), "build")
end)
