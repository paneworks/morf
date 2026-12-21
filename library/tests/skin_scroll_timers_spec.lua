-- The base skin's scroll bar: woken by a scroll, it naps and hides on
-- timers that leave a scroll view taken away while they run alone.
--
--     MORF_SPEC_FILTER=skin_scroll_timers_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local w = require("lib.kit.widgets")
  packages.make("base", { variant = "light" })
  local rows = {}
  for i = 1, 40 do rows[i] = ui.Text { text = "Row " .. i, height = 20 } end
  local holder = ui.Item { width = 400, height = 300 }
  local page_node, page = w.scrolled_window { id = "page", width = 300, height = 200, clip = true, ui.Column(rows) }
  ui.reparent(page_node, holder)
  morf.ipc.scroll = function() page.content_y = 120 end
  morf.ipc.drop = function() ui.destroy(page_node, true) end
  return holder
]]

test.it("lets a scroll view go while its bar is waiting to hide", function()
  test.load { source = HOST, size = { 400, 300 } }
  test.settle(100)
  test.ipc("scroll")
  test.advance(200)
  test.ipc("drop")
  test.advance(1600)
  test.eq(test.logs("warn"), {})
  test.eq(test.logs("error"), {})
end)
