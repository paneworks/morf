-- The date picker (lib.kit.composites.date_picker): a button that opens a
-- calendar in a popover, picked by the pointer and by the keys, its months
-- turned; a range picker's two picks either way round; and the calendar
-- alone, inline.
--
--     MORF_SPEC_FILTER=kit_date_picker_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local composites = require("lib.kit.composites")
  packages.make("base", { variant = "light" })
  local got = {}
  local function keep(name) return function(...) got[name] = table.concat({ ... }, " ") end end
  local date = composites.date_picker { id = "date", value = "2026-10-03", on_date_changed = keep("date") }
  local dates = composites.date_picker { id = "dates", range = true, on_date_changed = keep("dates") }
  local inline = composites.date_picker { id = "inline", inline = true, value = "2026-10-03",
    on_date_changed = keep("inline") }
  ui.Item { width = 900, height = 600,
    ui.Item { x = 20, y = 20, date }, ui.Item { x = 260, y = 20, dates }, ui.Item { x = 560, y = 20, inline } }
  morf.ipc.got = function(name) return got[name] or "" end
]]

local function load() test.load { source = HOST, size = { 900, 600 } } test.settle(400) end
local function got(name) return test.ipc("got", name) end

test.it("picks a date by the pointer and the keys, and turns months", function()
  load()
  test.click("date-field") test.settle(400)
  test.truthy(test.get("date-day-2026-10-14").visible)
  test.click("date-day-2026-10-14") test.settle(300)
  test.eq(got("date"), "2026-10-14")
  test.click("date-field") test.settle(400)
  test.key("Right") test.key("Down") test.key("Down") test.key("Down") test.settle(400)
  test.key("Return") test.settle(300)
  test.eq(got("date"), "2026-11-05")
  test.click("date-field") test.settle(400)
  test.click("date-next") test.settle(500)
  test.click("date-day-2026-12-24") test.settle(300)
  test.eq(got("date"), "2026-12-24")
  test.click("date-field") test.settle(400)
  test.key("Page_Down") test.settle(400) test.key("Home") test.key("Return") test.settle(300)
  test.eq(got("date"), "2027-01-01")
  test.eq(test.logs("error"), {})
end)

test.it("takes a range in two picks, either way round", function()
  load()
  test.click("dates-field") test.settle(400)
  test.click("dates-day-" .. morf.time.format("%Y-%m-") .. "12") test.settle(100)
  test.key("Left") test.key("Left") test.key("Return") test.settle(300)
  local from, to = got("dates"):match("(%S+) (%S+)")
  test.truthy(from and to and from < to, got("dates"))
  test.eq(test.logs("error"), {})
end)

test.it("picks in place when inline", function()
  load()
  test.click("inline-day-2026-10-20") test.settle(300)
  test.eq(got("inline"), "2026-10-20")
end)
