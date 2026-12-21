-- Split views and the sidebar by libadwaita's names: a navigation split
-- view sized by its fraction and collapsing into two pages across a
-- breakpoint, an overlay split view pinned, at the end, and swiped open,
-- and a sidebar whose arrows walk across its sections (morf-kit's
-- shell.rs and sidebar.rs).
--
--     MORF_SPEC_FILTER=kit_split_views_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local W = morf.signal("spec.W", 1000)
  local width = function() return W:get() end
  local nsv_node, nsv = w.navigation_split_view { id = "nsv", width = width, height = 200,
    sidebar = ui.Rect { id = "nsv-side", width = 40, height = 40, color = "#ff0000" },
    content = ui.Rect { id = "nsv-content", width = 40, height = 40, color = "#00ff00" },
    content_title = "Detail" }
  local header = w.header_bar { id = "hb", y = 210, width = 400, height = 40, navigation = nsv.navigation }
  local osv_node, osv = w.overlay_split_view { id = "osv", y = 260, width = width, height = 200, sidebar_width = 200,
    sidebar = ui.Rect { id = "osv-side", width = 40, height = 40, color = "#0000ff" },
    content = ui.Rect { id = "osv-content", width = 40, height = 40, color = "#ffff00" } }
  local end_node, ends = w.overlay_split_view { id = "end", y = 480, width = width, height = 100, sidebar_width = 200,
    sidebar_position = "end", pin_sidebar = true,
    sidebar = ui.Rect { id = "end-side", width = 40, height = 40, color = "#00ffff" },
    content = ui.Rect { id = "end-content", width = 40, height = 40 } }
  ui.Item { width = 1000, height = 600, nsv_node, header, osv_node, end_node }
  morf.ipc.width = function(v) W:set(v) end
  morf.ipc.nsv = function() return nsv.t.collapsed, nsv.t.show_content, nsv.t.sidebar_width end
  morf.ipc.show_content = function() nsv.show_content(true) end
  morf.ipc.osv = function() return osv.t.collapsed, osv.t.sidebar_open end
  morf.ipc.ends = function() return ends.t.collapsed, ends.t.sidebar_open end
]]

local function load() test.load { source = HOST, size = { 1000, 600 } } test.settle(100) end
local function width(v) test.ipc("width", v) test.settle(700) end

test.it("a navigation split view's sidebar takes its fraction of the window, within its limits", function()
  load()
  local collapsed, _, sw = test.ipc("nsv")
  test.falsy(collapsed)
  test.eq(sw, 250)
  test.eq(test.get("nsv-content").x, 250)
  width(800)
  test.eq(select(3, test.ipc("nsv")), 200)
  width(1600)
  test.eq(select(3, test.ipc("nsv")), 280)
end)

test.it("collapsed it is two pages: the sidebar, then the content over it and back", function()
  load()
  width(500)
  local collapsed, content = test.ipc("nsv")
  test.truthy(collapsed) test.falsy(content)
  test.eq(test.get("nsv-side").x, 0)
  test.truthy(test.get("nsv-content").x >= 500, "the content waits off to the side")
  test.falsy(test.get("hb-back").visible)
  test.ipc("show_content") test.settle(700)
  test.eq(test.get("nsv-content").x, 0)
  test.truthy(test.get("hb-back").visible)
  test.contains(test.text_of(test.get("hb-title")), "Detail")
  local b = test.get("hb-back")
  test.click(b.x + b.width / 2, b.y + b.height / 2) test.settle(700)
  test.falsy((select(2, test.ipc("nsv"))))
  test.ipc("show_content") test.settle(700)
  test.swipe({ 20, 100 }, { 420, 100 }, { duration = 120 }) test.settle(700)
  test.falsy((select(2, test.ipc("nsv"))), "swiped back")
  width(1000)
  test.eq(test.get("nsv-content").x, 250, "widened, both stand side by side")
end)

test.it("an overlay split view swipes its drawer open and shut", function()
  load()
  width(500)
  local collapsed, open = test.ipc("osv")
  test.truthy(collapsed) test.falsy(open)
  test.swipe({ 20, 360 }, { 260, 360 }, { duration = 120 }) test.settle(700)
  test.truthy((select(2, test.ipc("osv"))), "swiped open")
  test.eq(test.get("osv-side").x, 0)
  test.swipe({ 190, 360 }, { 10, 360 }, { duration = 120 }) test.settle(700)
  test.falsy((select(2, test.ipc("osv"))), "swiped shut")
end)

test.it("a sidebar at the end stands there, and pinned keeps its place across a collapse", function()
  load()
  test.eq(test.get("end-side").x, 800)
  test.eq(test.get("end-content").x, 0)
  width(500)
  local collapsed, open = test.ipc("ends")
  test.truthy(collapsed) test.truthy(open, "pinned, still shown")
  test.eq(test.get("end-side").x, 300)
end)

local BARE = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local nsv_node, nsv = w.navigation_split_view { x = 100, y = 0, width = 800, height = 200, sidebar_width = 200 }
  local osv_node, osv = w.overlay_split_view { x = 100, y = 220, width = 800, height = 200, sidebar_width = 200 }
  local toast_node, toasts = w.toast_overlay { x = 500, y = 440, width = 300, height = 100 }
  ui.Item { width = 1000, height = 600, nsv_node, osv_node, toast_node }
  morf.ipc.fill = function()
    nsv.set_sidebar(ui.Rect { id = "late-nsv-side", width = 40, height = 40, color = "#ff0000" })
    osv.set_sidebar(ui.Rect { id = "late-osv-side", width = 40, height = 40, color = "#00ff00" })
    toasts.set_child(ui.Rect { id = "late-child", width = 40, height = 40, color = "#0000ff" })
    return nsv.get_sidebar() ~= nil, osv.get_sidebar() ~= nil, toasts.get_child() ~= nil
  end
]]

test.it("split views and a toast overlay made bare show the sidebar and child set later", function()
  test.load { source = BARE, size = { 1000, 600 } } test.settle(100)
  local a, b, c = test.ipc("fill")
  test.truthy(a and b and c, "each reads back what was set")
  test.settle(100)
  for id, at in pairs { ["late-nsv-side"] = { 100, 0 }, ["late-osv-side"] = { 100, 220 }, ["late-child"] = { 500, 440 } } do
    local node = test.get(id)
    test.truthy(node.visible, id .. " shows")
    test.eq(node.x, at[1], id .. " x")
    test.eq(node.y, at[2], id .. " y")
  end
end)

local SIDEBAR = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local log = {}
  local function make(id, mode, y)
    return w.sidebar { id = id, y = y, width = 240, height = 300, mode = mode,
      sections = {
        { title = "Library", items = { { key = "inbox", label = "Inbox" }, { key = "sent", label = "Sent" },
          { key = "drafts", label = "Drafts", enabled = false } } },
        { title = "Labels", items = { { key = "hidden", label = "Hidden", visible = false },
          { key = "work", label = "Work" } } },
      },
      on_changed = function(key) log[#log + 1] = id .. ":" .. key end,
      on_activated = function(key) log[#log + 1] = id .. ">" .. key end }
  end
  local a, side = make("side", nil, 0)
  local b, rows = make("rows", "page", 310)
  ui.Item { width = 600, height = 620, a, b }
  morf.ipc.log = function() local s = table.concat(log, ",") log = {} return s end
  morf.ipc.current = function() return side.current(), rows.current() end
]]

test.it("a sidebar's arrows walk across its sections past what cannot be chosen", function()
  test.load { source = SIDEBAR, size = { 600, 620 } } test.settle(100)
  test.eq((test.ipc("current")), "inbox")
  test.falsy(test.find("side-item-hidden"), "a hidden item is left out")
  local sent = test.get("side-item-sent")
  test.click(sent.x + 20, sent.y + 10) test.settle(50)
  test.eq(test.ipc("log"), "side:sent")
  test.key("Down") test.settle(50)
  test.eq((test.ipc("current")), "work", "the disabled item and the section's end are passed")
  test.eq(test.ipc("log"), "side:work")
end)

test.it("a sidebar in page mode activates rows and keeps none chosen", function()
  test.load { source = SIDEBAR, size = { 600, 620 } } test.settle(100)
  test.eq(select(2, test.ipc("current")), "")
  local work = test.get("rows-item-work")
  test.click(work.x + 20, work.y + 10) test.settle(50)
  test.eq(test.ipc("log"), "rows>work")
  test.eq(select(2, test.ipc("current")), "")
end)
