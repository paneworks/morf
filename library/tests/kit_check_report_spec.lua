-- The skin checker's report (lib.kit.check_report): timing written inline
-- and rectangles counted in a drawing's text, flat apart from shaped, and
-- the report on the base
-- package -- its sections' slots, its verbs, its contrast, its controls'
-- cost -- as data, as JSON and as a readable table.
--
--     MORF_SPEC_FILTER=kit_check_report_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local report = require("lib.kit.check_report")
  ui.Item { width = 10, height = 10 }
  morf.ipc.timing = function(text)
    local out = {}
    for _, hit in ipairs(report.timing_in(text)) do out[#out + 1] = hit.line .. ":" .. hit.what end
    return table.concat(out, ",")
  end
  morf.ipc.rects = function(text)
    local out = {}
    for _, row in ipairs(report.rects_in(text)) do out[#out + 1] = ("%s=%d/%d"):format(row.drawing, row.flat, row.shaped) end
    return table.concat(out, ",")
  end
]]

-- The report is made as the configuration loads, on loading's budget.
local REPORT = [[
  local ui = require("morf.ui")
  local report = require("lib.kit.check_report")
  local made = report.report("base")
  local json, lines = report.json(made), report.lines(made)
  morf.log("info", table.concat(lines, "\n"))
  ui.Item { width = 10, height = 10 }
  morf.ipc.report = function() return json, #lines end
]]

local DRAWING = [==[
return function(S, theme, draw)
  S.Press = function(t)
    local tone = draw.motion.press(t, 6)                    -- duration = 300 in a comment
    return { background = ui.Rect { color = "#000000", ui.Rect(box({ radius = 4 })) }, label = ui.Rect {},
      ring = ui.Item { behavior = { opacity = { duration = 120, easing = "out_cubic" } } } }
  end
  local function shade() return ui.Rect { opacity = 0.5, behavior = { shadow_blur = 2 } } end
  S.Range = { trough = function() return draw.flat { color = "#ffffff" } end,
    knob = function() return ui.Item { behavior = { x = ui.spring { stiffness = 300 } }, delay = 0 } end }
  S.Popup = { background = function() return draw.surface { motion = theme.motion.spring, duration = 0 } end }
end
]==]

test.it("finds timing written inline, comments and zero aside", function()
  test.load { source = HOST, size = { 10, 10 } }
  test.eq(test.ipc("timing", DRAWING), "5:a duration,9:a spring")
end)

test.it("counts each drawing's rectangles, flat apart from shaped, a draw.flat fill aside", function()
  test.load { source = HOST, size = { 10, 10 } }
  test.eq(test.ipc("rects", DRAWING), "S.Press=2/1,shade()=1/0")
end)

test.it("reports on the base package by section, verb, contrast and cost", function()
  test.load { source = REPORT, size = { 10, 10 } }
  local json, lines = test.ipc("report")
  local r = morf.json.decode(json)
  test.eq(r.id, "base")
  test.eq(r.chain[1], "base")
  local names = {}
  for i, s in ipairs(r.sections) do
    names[i] = s.name
    test.truthy(s.slots > 0 and s.drawn <= s.slots, s.name .. ": " .. s.drawn .. "/" .. s.slots)
    test.eq(#s.missing, s.slots - s.drawn)
  end
  test.eq(table.concat(names, ","), "widgets,windows,shell")
  test.eq(#r.verbs, 0)
  test.eq(type(r.contrast), "table")
  test.eq(#r.timing >= 0, true)
  local built, button = 0, nil
  for _, row in ipairs(r.costs) do
    if row.fuel then built = built + 1 end
    if row.control == "button" then button = row end
  end
  test.truthy(built > 50, "controls built: " .. built)
  test.truthy(button and button.fuel > 0 and button.first >= button.fuel, "a button costs fuel")
  test.truthy(lines > 10, "a table of " .. lines .. " lines")
end)
