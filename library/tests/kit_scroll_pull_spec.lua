-- A scrolled window under a finger (lib.kit.archetypes.scroll): pulled
-- past an end it runs on elastically and settles back; with `on_refresh`
-- a pull past the start holds it, its indicator showing, until `done()`;
-- a pull a taker has (gesture.yield_to), or one a larger view round it can
-- still scroll, goes on to them; a sideways view turns the wheel sideways.
--
--     MORF_SPEC_FILTER=kit_scroll_pull_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local scroll = require("lib.kit.archetypes.scroll")
  local gesture = require("lib.kit.gesture")
  packages.make("base", { variant = "light" })
  local function rows(n, prefix)
    local out = {}
    for i = 1, n do out[i] = ui.Text { text = prefix .. i, height = 20 } end
    return ui.Column(out)
  end
  local refreshes, finish, taken, outer = 0, nil, false, 0
  local list_node, list, list_t = scroll.make("scrolled_window", { id = "list", width = 200, height = 200, clip = true,
    on_refresh = function(done) refreshes = refreshes + 1 finish = done end, rows(40, "Row ") })
  local still_node, still = scroll.make("scrolled_window", { id = "still", x = 220, width = 160, height = 200,
    clip = true, overscroll = false, rows(40, "Still ") })
  local inner_node, inner = scroll.make("scrolled_window", { id = "inner", x = 20, y = 250, width = 120, height = 80,
    clip = true, rows(10, "Inner ") })
  local page_node, page = scroll.make("scrolled_window", { id = "page", x = 400, width = 180, height = 200, clip = true,
    ui.Item { width = 180, height = 600, inner_node } })
  local cells = {}
  for i = 1, 10 do cells[i] = ui.Rect { width = 100, height = 60, color = "#888888" } end
  local shelf_node, shelf = scroll.make("scrolled_window", { id = "shelf", y = 220, width = 300, height = 60,
    clip = true, sideways = true, item_size = 100, ui.Row(cells) })
  gesture.yield_to(function(way, x) return taken and way == "down" and x < 200 end)
  ui.Item { width = 600, height = 300,
    on_panned = function(phase) if phase == "begin" then outer = outer + 1 end return true end,
    list_node, still_node, page_node, shelf_node }
  morf.ipc.state = function()
    return { list = list.content_y or 0, still = still.content_y or 0, page = page.content_y or 0,
      inner = inner.content_y or 0, shelf = shelf.content_x or 0, refreshes = refreshes,
      refreshing = list_t.refreshing, pull = list_t.pull, outer = outer }
  end
  morf.ipc.done = function() if finish then finish() finish = nil end end
  morf.ipc.take = function() taken = true end
  morf.ipc.page_to = function(y) page.content_y = tonumber(y) end
]]

local function load() test.load { source = HOST, size = { 600, 300 } } test.advance(100) end

-- A finger from (x, y) moved `dy` down in steps, held there, then let go.
local function pull(x, y, dy, hold)
  test.touch("down", 0, x, y)
  for i = 1, 8 do test.advance(16) test.touch("move", 0, x, y + dy * i / 8) end
  test.advance(16)
  if hold then return end
  test.touch("up", 0, x, y + dy) test.advance(600)
end

test.it("a pull past the top runs on elastically and settles back", function()
  load()
  pull(100, 40, 100, true)
  local past = test.ipc("state").list
  test.truthy(past < -8, "it follows the finger, got " .. tostring(past))
  test.truthy(past > -120, "at less than the finger's pace, got " .. tostring(past))
  test.touch("up", 0, 100, 140) test.advance(600)
  test.near(test.ipc("state").list, 0, 1)
  test.eq(test.ipc("state").refreshes, 0, "a short pull refreshed")
end)

test.it("a long pull past the top refreshes, held until done", function()
  load()
  pull(100, 20, 260)
  local s = test.ipc("state")
  test.eq(s.refreshes, 1)
  test.truthy(s.refreshing, "it is not refreshing")
  test.truthy(s.list < -20, "the view is not held down, at " .. tostring(s.list))
  test.truthy(test.find { id = "list-scroll-refresh", visible = true }, "the indicator is not there")
  test.ipc("done") test.advance(600)
  s = test.ipc("state")
  test.falsy(s.refreshing)
  test.near(s.list, 0, 1)
  test.eq(test.logs("error"), {})
end)

test.it("a view told not to stays still, and the pull goes on", function()
  load()
  pull(300, 40, 160)
  test.near(test.ipc("state").still, 0, 0.5)
  test.eq(test.ipc("state").outer, 1)
end)

test.it("a pull a taker has goes on to what holds the view", function()
  load()
  test.ipc("take")
  pull(100, 40, 160, true)
  test.near(test.ipc("state").list, 0, 0.5)
  test.touch("up", 0, 100, 200) test.advance(300)
  test.eq(test.ipc("state").outer, 1)
end)

test.it("a view in a larger one that can still scroll leaves the pull to it", function()
  load()
  test.ipc("page_to", 200) test.advance(50)
  pull(460, 70, 100, true)
  test.near(test.ipc("state").inner, 0, 0.5)
  test.truthy(test.ipc("state").page < 190, "the larger view did not scroll")
  test.touch("up", 0, 460, 170) test.advance(600)
end)

test.it("the wheel turns a sideways view an item at a time", function()
  load()
  test.wheel(0, 1, { x = 150, y = 250 }) test.advance(400)
  test.near(test.ipc("state").shelf, 100, 1)
  test.wheel(0, 1, { x = 150, y = 250 }) test.advance(400)
  test.near(test.ipc("state").shelf, 200, 1)
  test.wheel(0, -1, { x = 150, y = 250 }) test.advance(400)
  test.near(test.ipc("state").shelf, 100, 1)
end)
