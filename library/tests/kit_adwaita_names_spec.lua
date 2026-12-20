-- Widgets built by their Adw names on the default kit (ADWAITA_PLAN.md
-- §2): a bin, a view switcher sidebar, a shortcuts section and item, and
-- a shortcuts dialog filled with Adw sections.
--
--     MORF_SPEC_FILTER=kit_adwaita_names_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make { variant = "light" }
  local w = require("lib.kit.widgets")
  local picked = {}
  local dialog_node, dialog = w.shortcuts_dialog { id = "keys", inline = true, x = 420, width = 360, height = 300,
    sections = { { title = "Files", items = { { title = "Open", accelerator = "Ctrl+O" },
      { title = "Save", accelerator = "Ctrl+S" } } } } }
  ui.Item { width = 800, height = 600,
    w.bin { id = "bin", width = 40, height = 40, ui.Rect { id = "inside", width = 10, height = 10 } },
    w.view_switcher_sidebar { id = "views", y = 50, items = { { label = "Inbox", icon = "inbox" },
      { label = "Sent", icon = "send" } }, current = 1, item_id = function(i) return "view-" .. i end,
      on_current_changed = function(i) picked[#picked + 1] = i end },
    (w.shortcuts_section { id = "section", x = 0, y = 200, title = "Edit", items = {
      { id = "undo", title = "Undo", accelerator = "Ctrl+Z" }, { id = "redo", title = "Redo", accelerator = "Ctrl+Shift+Z|Ctrl+Y" } } }),
    (w.shortcuts_item { id = "item", y = 360, title = "Save all", subtitle = "Every file", accelerator = "Ctrl+K Ctrl+S" }),
    dialog_node,
  }
  morf.ipc.picked = function() return table.concat(picked, ",") end
  morf.ipc.shown = function() return table.concat(dialog.shown(), ",") end
]]

local function load() test.load { source = HOST, size = { 800, 600 } } test.settle(100) end

test.it("holds a child in a bin", function()
  load()
  test.truthy(test.get("inside"))
  test.eq(test.get("bin").width, 40)
end)

test.it("switches views from a view switcher sidebar", function()
  load()
  test.click("view-2") test.settle(30)
  test.eq(test.ipc("picked"), "2")
end)

test.it("lays out a shortcuts section's items with their keycaps", function()
  load()
  local undo, redo = test.get("undo"), test.get("redo")
  test.truthy(undo and redo)
  test.truthy(redo.y > undo.y)
  local row = test.accessible("redo")[1]
  test.truthy(row, "the redo item is accessible")
  test.contains(row.name, "Ctrl+Y")
  test.eq(test.get("item").height, 52)
  test.eq(#test.logs("error"), 0)
end)

test.it("fills a shortcuts dialog from Adw sections", function()
  load()
  test.eq(test.ipc("shown"), "Open,Save")
end)
