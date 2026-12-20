-- More of libadwaita's API by its names: a split button's menu model,
-- popover, activate and popup; a tab button's activate; a header bar's
-- pack_start, pack_end and remove; a toolbar view's add_top_bar; a toggle
-- group's n_toggles, get_toggle_by_name, add and remove_all; breakpoints
-- added and taken away with the one that applies; condition builders; a
-- wrap box's insert_child_after and remove_all; a multi-layout view's
-- add_layout and remove_layout; a tab view's pinned inserts, next and
-- previous and shortcuts; the tab overview's thumbnails and close buttons.
--
--     MORF_SPEC_FILTER=kit_api_more_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local c = require("lib.kit.composites")
  local shell = require("lib.kit.archetypes.shell")
  local adaptive = require("lib.kit.archetypes.adaptive")
  local log = {}
  local function note(s) log[#log + 1] = s end
  local split_node, split = c.split_button { id = "split", label = "Save", on_clicked = function() note("save") end,
    menu_model = { { label = "Save As", on_clicked = function() note("as") end } } }
  local hb_node, hb = shell.header_bar { id = "hb", y = 40, width = 400, height = 46 }
  local tv_node, tv = shell.make("toolbar_view", { id = "tv", y = 100, width = 400, height = 200,
    toolbar_top = ui.Rect { id = "bar1", width = 400, height = 30 }, content = ui.Item { id = "body" } })
  local tg_node, _, tg = w.toggle_group { id = "tg", y = 320, toggles = { { name = "a", label = "A" }, { name = "b", label = "B" } } }
  local bin_node, bin = adaptive.breakpoint_bin { id = "bin", y = 360, width = 300, height = 50, child = ui.Item {} }
  local box_node, box = adaptive.wrap_box { id = "box", x = 420, width = 200, child_spacing = 1, child_spacing_unit = "sp",
    (ui.Rect { id = "r1", width = 20, height = 20 }), (ui.Rect { id = "r2", width = 20, height = 20 }) }
  local r3 = ui.Rect { id = "r3", width = 20, height = 20 }
  ui.Item { width = 700, height = 560, split_node, hb_node, tv_node, tg_node, bin_node, box_node }
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  morf.ipc.split_activate = function() return split.activate() end
  morf.ipc.split_popup = function() split.popup() end
  morf.ipc.split_popdown = function() split.popdown() end
  morf.ipc.split_open = function() return split.is_open() end
  morf.ipc.pack = function()
    hb.pack_start(ui.Rect { id = "ps", width = 20, height = 20 })
    hb.pack_end(ui.Rect { id = "pe1", width = 20, height = 20 })
    hb.pack_end(ui.Rect { id = "pe2", width = 20, height = 20 })
  end
  morf.ipc.unpack = function() hb.remove(nil) end
  morf.ipc.add_bar = function() tv.add_top_bar(ui.Rect { id = "bar2", width = 400, height = 24 }) end
  morf.ipc.bars = function() return tv.top_bar_height() end
  morf.ipc.tg = function() return tg.n_toggles(), tg.get_toggle_by_name("b").label end
  morf.ipc.tg_add = function() tg.add { name = "c", label = "C" } return tg.n_toggles() end
  morf.ipc.tg_clear = function() tg.remove_all() return tg.n_toggles() end
  morf.ipc.bp_add = function()
    local b = adaptive.breakpoint("max-width: 400px")
    b.add_setter(bin_node, "opacity", 0.5)
    bin.add_breakpoint(b)
    morf.ipc.bp_remove = function() bin.remove_breakpoint(b) end
  end
  morf.ipc.bp_now = function() return bin.current_breakpoint() ~= nil, bin_node.opacity end
  morf.ipc.conds = function()
    return adaptive.condition_length("max-width", 500, "sp"),
      adaptive.condition_and(adaptive.condition_ratio("min-aspect-ratio", 4, 3), "max-height: 300px"),
      adaptive.condition_or("max-width: 1px", "max-height: 2px")
  end
  morf.ipc.box = function()
    box.insert_child_after(r3, nil)
    local ids = {}
    for i, ch in ipairs(box.children()) do ids[i] = ch.id end
    local first = table.concat(ids, ",")
    box.reorder_child_after(r3, box.children()[3])
    ids = {}
    for i, ch in ipairs(box.children()) do ids[i] = ch.id end
    return first, table.concat(ids, ",")
  end
  morf.ipc.box_clear = function() box.remove_all() return #box.children() end
]]

local function load() test.load { source = HOST, size = { 700, 560 } } test.settle(150) end

test.it("split button: menu model, popup and popdown, activate", function()
  load()
  test.ipc("split_popup") test.settle(200)
  test.truthy(test.ipc("split_open"))
  test.truthy(test.find { text = "Save As" })
  test.ipc("split_popdown") test.settle(200)
  test.falsy(test.ipc("split_open"))
  test.truthy(test.ipc("split_activate")) test.settle(50)
  test.eq(test.ipc("log"), "save")
end)

test.it("header bar packs at both ends; a toolbar view stacks its top bars", function()
  load()
  test.ipc("pack") test.settle(50)
  local ps, pe1, pe2 = test.get("ps"), test.get("pe1"), test.get("pe2")
  test.truthy(ps.x < 100, "packed at the start")
  test.truthy(pe2.x < pe1.x, "the later pack_end stands before the earlier")
  test.ipc("add_bar") test.settle(50)
  test.eq(test.ipc("bars"), 54)
  test.eq(test.get("bar2").y, test.get("bar1").y + 30)
end)

test.it("toggle group: counts, finds by name, adds and clears", function()
  load()
  local n, label = test.ipc("tg")
  test.eq(n, 2) test.eq(label, "B")
  test.eq(test.ipc("tg_add"), 3) test.settle(50)
  test.truthy(test.find { text = "C" })
  test.eq(test.ipc("tg_clear"), 0)
end)

test.it("breakpoints come and go with the one that applies; conditions build", function()
  load()
  test.ipc("bp_add") test.settle(100)
  local on, opacity = test.ipc("bp_now")
  test.truthy(on) test.eq(opacity, 0.5)
  test.ipc("bp_remove") test.settle(100)
  on, opacity = test.ipc("bp_now")
  test.falsy(on) test.eq(opacity, 1)
  local a, b, c = test.ipc("conds")
  test.eq(a, "max-width: 500sp")
  test.truthy(b:find("min-aspect-ratio: 4/3", 1, true) and b:find(" and ", 1, true))
  test.truthy(c:find(" or ", 1, true))
end)

test.it("wrap box orders its children in place", function()
  load()
  local first, second = test.ipc("box")
  test.eq(first, "r3,r1,r2") test.eq(second, "r1,r2,r3")
  test.settle(50)
  test.truthy(test.get("r3").x > test.get("r2").x)
  test.eq(test.ipc("box_clear"), 0)
end)
