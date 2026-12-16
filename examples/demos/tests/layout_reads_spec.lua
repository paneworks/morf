-- A `ui.Layout` whose functions read other nodes: the container is placed
-- again when what it read changes, with nothing else written.
--
--     morf test examples/demos/tests/layout_reads_spec.lua

local test = morf.test

-- A square the pointer can go into, a gauge, and a container whose `place`
-- puts its one child by the square's `contains_pointer` and sizes it by
-- the gauge's width. An area behind everything puts the surface in the
-- input region.
local CONFIG = [[
local morf = require("morf")
local ui = require("morf.ui")

morf.surface.namespace = "layout-reads"
morf.surface.anchors = {}
morf.surface.width = 400
morf.surface.height = 300

local hot = ui.Rect { id = "hot", x = 0, y = 0, width = 100, height = 100, color = "#333333" }
local gauge = ui.Rect { id = "gauge", x = 0, y = 200, width = 40, height = 20, color = "#555555" }
ui.Item {
  anchors = { fill = true },
  ui.MouseArea { anchors = { fill = true } },
  hot,
  gauge,
  ui.Layout {
    id = "row", x = 200, y = 0, width = 200, height = 100,
    measure = function() return 200, 100 end,
    place = function()
      return { { x = hot.contains_pointer and 100 or 0, y = 0, width = gauge.width } }
    end,
    ui.Rect { id = "slider", width = 20, height = 20, color = "#999999" },
  },
}
morf.ipc.widen = function() gauge.width = 80 end
]]

local function slider() return test.get({ id = "slider" }) end

test.describe("a ui.Layout reading other nodes", function()
  test.before_each(function()
    test.source(CONFIG)
    test.settle()
  end)

  test.it("places again as the pointer goes into and out of a node it read", function()
    test.eq(slider().x, 200)
    test.move(50, 50)
    test.eq(slider().x, 300)
    test.move(50, 250)
    test.eq(slider().x, 200)
  end)

  test.it("places again when a property it read is written", function()
    test.eq(slider().width, 40)
    test.ipc("widen")
    test.eq(slider().width, 80)
  end)
end)
