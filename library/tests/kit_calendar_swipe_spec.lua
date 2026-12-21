-- A calendar's month under a finger (lib.kit.composites.calendar): it
-- follows a drag across the days, turns to the next or the previous month
-- past a fifth of its width, and settles back short of it.
--
--     MORF_SPEC_FILTER=kit_calendar_swipe_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  packages.make("base", { variant = "light" })
  local asked = {}
  local node, cal = require("lib.kit.composites").calendar { id = "cal", width = 280, value = "2026-10-03",
    on_month_changed = function(month, delta) asked[#asked + 1] = month .. ":" .. delta end }
  ui.Item { width = 400, height = 400, node }
  morf.ipc.state = function()
    local s = table.concat(asked, ",")
    asked = {}
    return { month = cal.month(), asked = s }
  end
]]

local function load() test.load { source = HOST, size = { 400, 400 } } test.advance(300) end

-- A finger across the days by `dx`, held there unless `lift`.
local function across(dx, lift)
  local days = test.get("cal-months")
  local x, y = days.x + days.width / 2, days.y + days.height / 2
  test.touch("down", 0, x, y)
  for i = 1, 8 do test.advance(16) test.touch("move", 0, x + dx * i / 8, y) end
  test.advance(16)
  if lift then test.touch("up", 0, x + dx, y) test.advance(600) end
  return days, x, y
end

test.it("follows a finger across the days and turns the month past a fifth", function()
  load()
  local days, x, y = across(-110)
  test.near(test.get("cal-months").x, days.x - 110, 3, "the month did not follow the finger")
  test.touch("up", 0, x - 110, y) test.advance(600)
  local s = test.ipc("state")
  test.eq(s.month, "2026-11")
  test.eq(s.asked, "2026-11:1")
  test.near(test.get("cal-months").x, days.x, 1, "the month did not settle back")
  across(110, true)
  s = test.ipc("state")
  test.eq(s.month, "2026-10")
  test.eq(s.asked, "2026-10:-1")
  test.eq(test.logs("error"), {})
end)

test.it("settles back on the same month short of a fifth", function()
  load()
  local days = across(-40, true)
  local s = test.ipc("state")
  test.eq(s.month, "2026-10")
  test.eq(s.asked, "")
  test.near(test.get("cal-months").x, days.x, 1)
end)
