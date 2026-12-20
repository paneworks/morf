-- AdwCarousel by libadwaita's rules (morf-kit's carousel.rs): a fractional
-- position the indicator follows, a spring that carries it to rest on a
-- page, a swipe, the wheel with its pause, the arrows and keys, and pages
-- added and removed with the shown one kept in view.
--
--     MORF_SPEC_FILTER=kit_carousel_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local log = {}
  local function page(name)
    return function(width, height) return ui.Rect { id = "page-" .. name, width = width, height = height, color = "#336699" } end
  end
  local node, car = w.carousel { id = "car", width = 400, height = 228, indicator = "lines",
    pages = { page("a"), page("b"), page("c") },
    on_page_changed = function(i) log[#log + 1] = "rest:" .. i end,
    on_changed = function(i) log[#log + 1] = "changed:" .. i end }
  ui.Item { width = 600, height = 400, node }
  morf.ipc.state = function() return car.position(), car.current(), car.n_pages() end
  morf.ipc.go = function(i, animate) car.scroll_to(i, animate) end
  morf.ipc.add = function(at, name) car.insert(page(name), at) end
  morf.ipc.remove = function(at) car.remove(at) end
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
]]

local function load() test.load { source = HOST, size = { 600, 400 } } test.settle(100) end
local function near(a, b, what) test.truthy(math.abs(a - b) < 1e-6, (what or "") .. ": expected " .. b .. ", got " .. a) end

test.it("a spring carries it to rest on a page; the indicator follows on the way", function()
  load()
  test.eq(test.ipc("state"), 0)
  test.ipc("go", 3, true)
  test.advance(48) test.settle(0)
  local p = test.ipc("state")
  test.truthy(p > 0 and p < 2, "between pages on the way: " .. tostring(p))
  local bar = test.get("car-indicator")
  test.truthy(bar)
  test.advance(1200) test.settle(100)
  local pos, current = test.ipc("state")
  near(pos, 2, "position") test.eq(current, 3)
  test.eq(test.ipc("log"), "rest:3 changed:3")
  test.truthy(test.find("page-c"), "built as it came near")
  test.eq(test.get("page-c").x, 0, "the page it rests on in the view")
end)

test.it("a swipe turns to the next page", function()
  load()
  test.swipe({ 300, 100 }, { 100, 100 }, { duration = 120 }) test.advance(600) test.settle(50)
  local pos, current = test.ipc("state")
  near(pos, 1, "position") test.eq(current, 2)
  test.contains(test.ipc("log"), "changed:2")
end)

test.it("the wheel turns a page a step, then waits", function()
  load()
  local area = test.get("car-swipe")
  test.wheel(0, 1, { x = area.x + 50, y = area.y + 50 }) test.settle(20)
  test.wheel(0, 1, { x = area.x + 50, y = area.y + 50 }) test.settle(1200)
  near((test.ipc("state")), 1, "the second step came in the pause")
  test.wheel(0, 1, { x = area.x + 50, y = area.y + 50 }) test.settle(1200)
  near((test.ipc("state")), 2, "position")
end)

test.it("the arrows and the keys walk it", function()
  load()
  local next = test.get("car-next")
  test.click(next.x + next.width / 2, next.y + next.height / 2) test.settle(1200)
  test.eq(select(2, test.ipc("state")), 2)
  test.key("End") test.settle(1200)
  test.eq(select(2, test.ipc("state")), 3)
  test.key("Left") test.settle(1200)
  test.eq(select(2, test.ipc("state")), 2)
end)

test.it("a page added before the shown one keeps it in view", function()
  load()
  test.ipc("go", 2, false) test.settle(50)
  test.ipc("add", 1, "z") test.settle(50)
  local pos, current, n = test.ipc("state")
  test.eq(n, 4) near(pos, 2, "position") test.eq(current, 3)
  test.eq(test.get("page-b").x, 0, "still the one shown")
  test.ipc("remove", 1) test.settle(50)
  pos, current, n = test.ipc("state")
  test.eq(n, 3) near(pos, 1, "position")
  test.eq(test.get("page-b").x, 0)
end)
