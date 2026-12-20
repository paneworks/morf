-- Tabs by libadwaita's rules (morf-kit's tabs.rs): pinned pages first and
-- narrow in the bar, a reorder kept within its part and passing every tab
-- it is dragged across, closing asked about
-- and answered, the TabViewShortcuts, pages moved to another view, a tab
-- dragged off its bar onto another or out to a new window, the bar hiding
-- itself with one tab, and the overview's search and new-tab button. No
-- compositor answers a drag here: `morf.drag.start` is stood in for, and
-- the drop is played through the bar's `drop`.
--
--     MORF_SPEC_FILTER=kit_tabs_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local log = {}
  local asked, other
  local pages, view = w.tab_view { id = "view", y = 40, width = 520, height = 200,
    tabs = { { title = "Notes", icon = "description" }, { title = "Todo" }, { title = "Mail", keyword = "inbox" } },
    on_add = function(n) return { title = "Tab " .. n } end,
    on_close_page = function(page) if page.title == "Todo" then asked = page return nil end return true end,
    on_closed = function(page) log[#log + 1] = "closed:" .. page.title end,
    on_create_window = function() return other end }
  local bar = c.tab_bar { id = "bar", view = view, width = 520 }
  local other_pages
  other_pages, other = w.tab_view { id = "other", y = 300, width = 300, height = 100, tabs = { { title = "Solo" } } }
  local started
  morf.drag.start = function(payload, done) started = { token = payload.data["application/x-morf-tab"], done = done } end
  local other_bar, other_handle = c.tab_bar { id = "obar", y = 260, view = other, width = 300 }
  morf.ipc.carried = function() return started and started.token or "" end
  morf.ipc.drop_on_other = function(x) local taken = other_handle.drop(started.token, x) started.done(taken) return taken end
  morf.ipc.drop_nowhere = function() started.done(false) end
  local overview, ov = c.tab_overview { id = "ov", view = view, width = 520, height = 200, y = 40, enable_new_tab = true }
  local button = w.tab_button { id = "tb", view = view, y = 450 }
  ui.Item { width = 600, height = 520, bar, pages, other_bar, other_pages, overview, button }
  morf.ipc.titles = function() return view.titles(), view.current(), view.n_pinned_pages() end
  morf.ipc.other = function() return other.titles(), other.current() end
  morf.ipc.pin = function(i, on) view.set_page_pinned(view.get_nth_page(i), on) end
  morf.ipc.close = function(i) view.close(i) end
  morf.ipc.answer = function(confirm) view.close_page_finish(asked, confirm) end
  morf.ipc.transfer = function(i) view.transfer_page(view.get_nth_page(i), other) end
  morf.ipc.window = function(i) view.create_window(view.get_nth_page(i)) end
  morf.ipc.attention = function(i, on) view.get_nth_page(i).set("needs_attention", on) end
  morf.ipc.attn = function() return view.needs_attention() end
  morf.ipc.overview = function() ov.open() end
  morf.ipc.search = function(q) ov.search(q) end
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
]]

local function load() test.load { source = HOST, size = { 600, 520 } } test.settle(100) end

test.it("a pinned tab moves to the front, narrow, and a reorder stays in its part", function()
  load()
  test.ipc("pin", 3, true) test.settle(50)
  test.eq(test.ipc("titles"), "Mail,Notes,Todo")
  test.eq(select(3, test.ipc("titles")), 1)
  local pinned, first = test.get("bar-tab-1"), test.get("bar-tab-2")
  test.truthy(pinned.width < first.width, "a pinned tab is narrow")
  test.falsy(test.find("bar-close-1"), "and has no close button")
  test.click(first.x + 20, first.y + 10) test.settle(50)
  test.key("Left", { "alt" }) test.settle(50)
  test.eq(test.ipc("titles"), "Mail,Notes,Todo", "not into the pinned part")
end)

test.it("a tab dragged across two others passes both, and its tab is its own after", function()
  load()
  local mail, notes = test.get("bar-tab-3"), test.get("bar-tab-1")
  test.drag({ mail.x + 20, mail.y + 10 }, { notes.x + 5, notes.y + 10 }, { steps = 10 }) test.settle(50)
  test.eq(test.ipc("titles"), "Mail,Notes,Todo")
  local close = test.get("bar-close-1")
  test.click(close.x + close.width / 2, close.y + close.height / 2) test.settle(50)
  test.eq(test.ipc("titles"), "Notes,Todo", "the first tab's close button closed another")
end)

-- Notes held by a mouse press and dragged past Todo, not yet let go.
local function hold_notes_past_todo()
  local notes, todo = test.get("bar-tab-1"), test.get("bar-tab-2")
  local x, y, step = notes.x + 20, notes.y + 10, todo.x - notes.x
  test.move(x, y) test.press(x, y)
  for i = 1, 8 do test.move(x + step * i / 8, y) end
  test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Notes,Mail", "the drag moved Notes past Todo")
  return x, y, step
end

test.it("a screen reader's click on another tab mid-drag chooses that tab", function()
  load()
  local x, y, step = hold_notes_past_todo()
  test.accessible_action(test.accessible({ role = "tab", name = "Todo" })[1], "click") test.settle(50)
  test.eq(select(2, test.ipc("titles")), 1, "the click chose the dragged tab")
  test.release(x + step, y) test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Notes,Mail")
  test.eq(select(2, test.ipc("titles")), 1)
end)

test.it("a second press mid-drag neither takes the drag nor ends it", function()
  load()
  local mail = test.get("bar-tab-3")
  local x, y, step = hold_notes_past_todo()
  test.touch("down", 0, mail.x + 20, mail.y + 10) test.advance(40)
  test.touch("up", 0, mail.x + 20, mail.y + 10) test.advance(200) test.settle(50)
  test.eq(select(2, test.ipc("titles")), 3, "the tap chose Mail")
  for i = 9, 16 do test.move(x + step * i / 8, y) end
  test.release(x + step * 2, y) test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Mail,Notes", "the drag went on past Mail")
  test.eq(select(2, test.ipc("titles")), 3)
end)

test.it("a tap on the dragged tab mid-drag leaves its drag to the mouse", function()
  load()
  local x, y, step = hold_notes_past_todo()
  local tab = test.get("bar-tab-2")
  local tx, ty = tab.x + 40, tab.y + 24
  test.touch("down", 0, tx, ty) test.advance(40)
  test.touch("up", 0, tx, ty) test.advance(200) test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Notes,Mail", "the tap moved no tab")
  for i = 9, 16 do test.move(x + step * i / 8, y) end
  test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Mail,Notes", "the mouse still drags Notes")
  test.release(x + step * 2, y) test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Mail,Notes")
  test.eq(select(2, test.ipc("titles")), 3, "Notes is the current tab")
end)

test.it("a finger held on the dragged tab and let go moves no tab", function()
  load()
  local x, y, step = hold_notes_past_todo()
  local tab = test.get("bar-tab-2")
  local tx, ty = tab.x + 40, tab.y + 24
  test.touch("down", 0, tx, ty) test.advance(600)
  for i = 1, 12 do test.touch("move", 0, tx + step * i / 8, ty) test.advance(16) end
  test.touch("up", 0, tx + step * 1.5, ty) test.advance(200) test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Notes,Mail", "the finger moved no tab")
  test.release(x + step, y) test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Notes,Mail")
  test.eq(select(2, test.ipc("titles")), 2, "Notes is the current tab")
end)

test.it("a close button tapped mid-drag is its own tab's, and closes that tab", function()
  load()
  local x, y, step = hold_notes_past_todo()
  local tab, close = test.get("bar-tab-1"), test.get("bar-close-1")
  test.truthy(close.x >= tab.x and close.x + close.width <= tab.x + tab.width, "the first tab's close button is in it")
  local cx, cy = close.x + close.width / 2, close.y + close.height / 2
  test.touch("down", 0, cx, cy) test.advance(40)
  test.touch("up", 0, cx, cy) test.advance(200) test.settle(50)
  test.eq(test.ipc("log"), "", "Todo is asked about, and Notes left open")
  test.release(x + step, y) test.settle(50)
  test.ipc("answer", true) test.settle(50)
  test.eq(test.ipc("titles"), "Notes,Mail")
  test.eq(test.ipc("log"), "closed:Todo")
end)

test.it("closing asks; the answer closes or keeps the page", function()
  load()
  test.ipc("close", 2) test.settle(50)
  test.eq(test.ipc("titles"), "Notes,Todo,Mail", "waiting for the answer")
  test.ipc("answer", false) test.settle(50)
  test.eq(test.ipc("titles"), "Notes,Todo,Mail", "kept")
  test.ipc("close", 2) test.ipc("answer", true) test.settle(50)
  test.eq(test.ipc("titles"), "Notes,Mail")
  local close = test.get("bar-close-2")
  test.click(close.x + close.width / 2, close.y + close.height / 2) test.settle(50)
  test.eq(test.ipc("titles"), "Notes")
  test.eq(test.ipc("log"), "closed:Todo closed:Mail")
  test.falsy(test.get("bar").visible, "one tab left: the bar hides")
end)

test.it("the shortcuts walk and move the tabs", function()
  load()
  local tab = test.get("bar-tab-1")
  test.click(tab.x + 20, tab.y + 10) test.settle(50)
  test.key("Tab", { "ctrl" }) test.settle(50)
  test.eq(select(2, test.ipc("titles")), 2)
  test.key("3", { "alt" }) test.settle(50)
  test.eq(select(2, test.ipc("titles")), 3)
  test.key("Tab", { "ctrl" }) test.settle(50)
  test.eq(select(2, test.ipc("titles")), 1, "round to the first")
  test.key("End", { "ctrl", "shift" }) test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Mail,Notes")
end)

test.it("a page moves to another view, and create_window asks for one", function()
  load()
  test.ipc("transfer", 2) test.settle(50)
  test.eq(test.ipc("titles"), "Notes,Mail")
  local titles, current = test.ipc("other")
  test.eq(titles, "Solo,Todo") test.eq(current, 2)
  test.ipc("window", 1) test.settle(50)
  test.eq(test.ipc("other"), "Solo,Todo,Notes")
end)

test.it("attention shows on the tab button; the overview searches and adds", function()
  load()
  test.falsy(test.ipc("attn"))
  test.ipc("attention", 2, true) test.settle(50)
  test.truthy(test.ipc("attn"))
  test.ipc("overview") test.settle(100)
  test.ipc("search", "inbox") test.settle(100)
  test.truthy(test.find("ov-card-3"), "Mail by its keyword")
  test.falsy(test.find("ov-card-1"))
  local new = test.get("ov-new")
  test.click(new.x + new.width / 2, new.y + new.height / 2) test.settle(100)
  test.eq(test.ipc("titles"), "Notes,Todo,Mail,Tab 4")
end)

test.it("a tab dragged off its bar lands on another, or asks for a window", function()
  load()
  local tab = test.get("bar-tab-1")
  test.drag({ tab.x + 30, tab.y + 10 }, { tab.x + 50, tab.y + 120 }, { steps = 8 }) test.settle(50)
  test.truthy(test.ipc("carried") ~= "", "the drag carries a token")
  test.truthy(test.ipc("drop_on_other", 200), "the other bar takes it")
  test.settle(50)
  test.eq(test.ipc("titles"), "Todo,Mail")
  test.eq(test.ipc("other"), "Solo,Notes", "after the tab it was dropped past")
  tab = test.get("bar-tab-1")
  test.drag({ tab.x + 30, tab.y + 10 }, { tab.x + 50, tab.y + 120 }, { steps = 8 }) test.settle(50)
  test.ipc("drop_nowhere") test.settle(50)
  test.eq(test.ipc("titles"), "Mail", "dropped where nothing takes it, a window takes it")
  test.eq(test.ipc("other"), "Solo,Notes,Todo")
end)

local MENU = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local log = {}
  local function note(s) log[#log + 1] = s end
  local pages, view = w.tab_view { id = "view", y = 40, width = 520, height = 200, default_icon = "tab",
    tabs = { { title = "One" }, { title = "Two" }, { title = "Three" } },
    on_page_attached = function(page, at) note("attached:" .. page.title .. "@" .. at) end,
    on_page_detached = function(page, at) note("detached:" .. page.title .. "@" .. at) end,
    on_page_reordered = function(page, at) note("reordered:" .. page.title .. "@" .. at) end,
    on_setup_menu = function(page) note("setup:" .. (page and page.title or "none")) end,
    menu_model = { { label = "Pin Tab", on_clicked = function(page) page.view.set_page_pinned(page, true) end },
      { label = "Close Tab", enabled = function(page) return page.title ~= "One" end } } }
  local _, other = w.tab_view { id = "other", y = 300, width = 300, height = 100, tabs = { { title = "Solo" } } }
  local bar, bh = c.tab_bar { id = "bar", view = view, width = 520 }
  ui.Item { width = 600, height = 520, bar, pages }
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  morf.ipc.move = function(i, step) view.move(i, step) end
  morf.ipc.transfer = function(i) view.transfer_page(view.get_nth_page(i), other) end
  morf.ipc.close = function(i) view.close(i) end
  morf.ipc.pinned = function() return view.n_pinned_pages() end
  morf.ipc.bar = function() return bh.tabs_revealed(), bh.is_overflowing() end
  morf.ipc.add = function(n) for i = 1, n do view.append { title = "More " .. i } end end
]]

test.it("a view says when pages attach, detach and move; a tab's menu sets itself up for its page", function()
  test.load { source = MENU, size = { 600, 520 } } test.settle(100)
  test.eq(test.ipc("log"), "attached:One@1 attached:Two@2 attached:Three@3")
  test.ipc("move", 1, 2) test.settle(50)
  test.eq(test.ipc("log"), "reordered:One@3")
  test.ipc("transfer", 1) test.settle(50)
  test.eq(test.ipc("log"), "detached:Two@1")
  local tab = test.get("bar-tab-2")
  test.click(tab.x + 30, tab.y + tab.height / 2, { button = "right" }) test.settle(300)
  test.eq(test.ipc("log"), "setup:One")
  test.click(test.get { text = "Pin Tab" }) test.settle(400)
  test.eq(test.ipc("pinned"), 1, "the item acted on the tab's page")
  test.eq(test.ipc("log"), "reordered:One@1 setup:none", "pinned, it moves to the front")
  test.eq(#test.logs("warn"), 0)
  local revealed, overflowing = test.ipc("bar")
  test.truthy(revealed) test.falsy(overflowing)
  test.ipc("add", 8) test.settle(100)
  revealed, overflowing = test.ipc("bar")
  test.truthy(overflowing, "ten tabs do not fit")
end)
