-- Extended composites: overlay, floating_button (and speed dial),
-- floating_toolbar, infinite_canvas, drawing_canvas, info_bar, breadcrumb,
-- command_palette, badge, chip, tag_input, context_menu, menu_bar,
-- side_sheet, range_slider, progress_ring, skeleton, rating, stepper,
-- pagination, bar_chart, donut_chart, sparkline, code_view, pin_input,
-- time_picker, drop_zone, accordion, activity_timeline, and kanban.
--
--     MORF_SPEC_FILTER=kit_extended_composites_spec cargo test -p morf --test lua_specs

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

local STUDIO_HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.adwaita").make { variant = "dark" }
  local w = require("lib.kit.widgets")
  local log = {}
  local function note(s) log[#log + 1] = s end

  local root
  local bdg = w.badge { id = "bdg", x = 10, y = 10, count = 12,
    child = w.button { icon = "mail", width = 36, height = 36 } }
  local chp, chp_h = w.chip { id = "chp", x = 70, y = 12, label = "Filter", selected = false,
    on_toggled = function(v) note("chip:" .. tostring(v)) end }
  local tags, tags_h = w.tag_input { id = "tags", x = 180, y = 10, width = 280, tags = { "lua", "ui" } }
  local stars, stars_h = w.rating { id = "stars", x = 10, y = 110, value = 2, max = 5,
    on_changed = function(v) note("rate:" .. v) end }
  local step, step_h = w.stepper { id = "step", x = 10, y = 155, width = 340, current = 1,
    steps = { "One", "Two", "Three" }, on_changed = function(i) note("step:" .. i) end }
  local pager, pager_h = w.pagination { id = "pager", x = 10, y = 235, total = 10, page = 1,
    on_changed = function(p) note("page:" .. p) end }
  local rng, rng_h = w.range_slider { id = "rng", x = 10, y = 280, width = 240, from = 0, to = 100, low = 20, high = 80 }
  local ring = w.progress_ring { id = "ring", x = 270, y = 270, size = 56, value = 0.75 }
  local skel = w.skeleton { id = "skel", x = 340, y = 270, kind = "card", width = 180, height = 80 }

  local pin, pin_h = w.pin_input { id = "pin", x = 480, y = 10, length = 4, value = "12",
    on_completed = function(v) note("pin:" .. v) end }
  local tp, tp_h = w.time_picker { id = "tp", x = 480, y = 70, hour = 9, minute = 30 }
  local dz, dz_h = w.drop_zone { id = "dz", x = 480, y = 250, width = 280, height = 110, files = { "a.lua" },
    on_browse = function(add) add("b.lua") end }

  local acc, acc_h = w.accordion { id = "acc", x = 10, y = 370, width = 260, expanded = 1, items = {
    { title = "First", content = w.label { text = "Body 1" } },
    { title = "Second", content = w.label { text = "Body 2" } },
  } }
  local code = w.code_view { id = "code", x = 280, y = 370, width = 260, language = "Lua", code = "return 42",
    on_copied = function() note("copied") end }
  local tl = w.activity_timeline { id = "tl", x = 550, y = 370, width = 240, items = {
    { title = "Done", time = "now", tone = "success" },
  } }

  local bc = w.bar_chart { id = "bc", x = 10, y = 510, width = 220, height = 120,
    data = { { label = "A", value = 10 }, { label = "B", value = 20 } } }
  local dc = w.donut_chart { id = "dc", x = 240, y = 510, width = 260, height = 120,
    data = { { label = "X", value = 60 }, { label = "Y", value = 40 } } }
  local sp = w.sparkline { id = "sp", x = 510, y = 510, width = 120, height = 40, values = { 1, 3, 2, 5 } }
  local kb, kb_h = w.kanban { id = "kb", x = 510, y = 560, width = 380, height = 130, columns = {
    { id = "a", title = "Todo", cards = { { id = "c1", title = "Ship" } } },
    { id = "b", title = "Done", cards = {} },
  } }

  local mbar, mbar_h = w.menu_bar { id = "mbar", x = 780, y = 10, width = 160, menus = {
    { label = "File", items = { { label = "New", on_clicked = function() note("file:new") end } } },
  } }
  local ctx, ctx_h = w.context_menu { id = "ctx", x = 780, y = 60, width = 140, height = 60,
    child = ui.Rect { anchors = { fill = true }, color = "#333338" },
    items = { { label = "Inspect", on_clicked = function() note("ctx:inspect") end } } }

  root = ui.Item { width = 960, height = 720,
    bdg, chp, tags, stars, step, pager, rng, ring, skel, pin, tp, dz, acc, code, tl, bc, dc, sp, kb, mbar, ctx }
  local _, sheet = w.side_sheet { id = "sheet", root = root, title = "Details",
    content = w.label { x = 16, y = 16, text = "Inspector Body" } }

  morf.ipc.log = function() return table.concat(log, ",") end
  morf.ipc.tags_count = function() return #tags_h.tags() end
  morf.ipc.add_tag = function(t) tags_h.add(t) return #tags_h.tags() end
  morf.ipc.time = function() return tp_h.formatted() end
  morf.ipc.pin_set = function(v) pin_h.set_value(v) return pin_h.get_value() end
  morf.ipc.range_set = function() rng_h.set_range(30, 70) return rng_h.get_low() .. "-" .. rng_h.get_high() end
  morf.ipc.dz_count = function() return #dz_h.get_files() end
  morf.ipc.acc_open = function(i) return acc_h.is_open(i) end
  morf.ipc.kb_counts = function() local c = kb_h.columns() return #c[1].cards .. ":" .. #c[2].cards end
  morf.ipc.open_sheet = function() sheet.open() return sheet.is_open() end
  morf.ipc.sheet_open = function() return sheet.is_open() end
  morf.ipc.open_ctx = function() ctx_h.open_at(20, 20) return ctx_h.is_open() end
  return root
]]

local function load() test.load { source = HOST, size = { 800, 480 } } test.settle(200) end
local function load_studio() test.load { source = STUDIO_HOST, size = { 960, 720 } } test.settle(200) end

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

test.it("interacts with chip, tag_input, rating, stepper, pagination, and range_slider", function()
  load_studio()
  test.click("chp") test.settle(80)
  test.click("stars-star-4") test.settle(80)
  test.click("step-step-3") test.settle(80)
  test.click("pager-next") test.settle(80)
  test.eq(test.ipc("add_tag", "adwaita"), 3)
  test.eq(test.ipc("range_set"), "30-70")
  test.eq(test.ipc("log"), "chip:true,rate:4,step:3,page:2")
end)

test.it("operates pin_input, time_picker, drop_zone, accordion, code_view, and kanban", function()
  load_studio()
  test.eq(test.ipc("pin_set", "9876"), "9876")
  test.click("tp-hour-up") test.settle(80)
  test.eq(test.ipc("time"), "10:30")
  test.click("dz") test.settle(80)
  test.eq(test.ipc("dz_count"), 2)
  test.eq(test.ipc("acc_open", 1), true)
  test.click("acc-header-2") test.settle(80)
  test.eq(test.ipc("acc_open", 1), false)
  test.eq(test.ipc("acc_open", 2), true)
  test.click("code-copy") test.settle(80)
  test.eq(test.ipc("kb_counts"), "1:0")
  test.click("kb-right-1-1") test.settle(100)
  test.eq(test.ipc("kb_counts"), "0:1")
  test.eq(test.ipc("log"), "pin:9876,copied")
end)

test.it("opens side_sheet, menu_bar, and context_menu and closes on Escape", function()
  load_studio()
  test.eq(test.ipc("open_sheet"), true) test.settle(150)
  test.truthy(test.find { id = "sheet-panel", visible = true })
  test.key("Escape") test.settle(150)
  test.eq(test.ipc("sheet_open"), false)
  test.click("mbar-item-1") test.settle(150)
  test.truthy(test.find { text = "New", visible = true })
  test.key("Escape") test.settle(150)
  test.eq(test.ipc("open_ctx"), true) test.settle(150)
  test.truthy(test.find { text = "Inspect", visible = true })
end)
