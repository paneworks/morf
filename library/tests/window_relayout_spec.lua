-- A window's tree changed outside a paint -- a row a release adds, built by
-- the flush after the handler -- is laid out on the next turn, with no
-- frame, motion or later input to ask for one.
--
--     MORF_SPEC_FILTER=window_relayout_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local rows = morf.list_model({})
  local function row(r)
    return ui.Rect { id = r.id, x = r.x, y = r.y, width = 40, height = 30, color = "#ff0000" }
  end
  local root = ui.Item { anchors = { fill = true },
    ui.Item { anchors = { fill = true }, ui.Repeater { model = rows, delegate = row } },
    ui.MouseArea { id = "area", anchors = { fill = true }, on_pressed = function() end,
      on_released = function() rows:insert(rows:len() + 1, { id = "row", x = 100, y = 80 }) end },
  }
  morf.window.layer { root = root, namespace = "rows", layer = "overlay", visible = true,
    anchors = { top = true, bottom = true, left = true, right = true }, width = 0, height = 0 }
  return ui.Item { width = 1, height = 1 }
]]

local SURFACE = { surface = "layer:rows" }

local function load()
  test.load { source = HOST, size = { 400, 300 } }
  test.advance(32)
end

test.it("lays out a row a release adds, with no frame since the press", function()
  load()
  test.press(100, 100, SURFACE)
  test.release(100, 100, SURFACE)
  test.advance(16)
  local row = test.get("row")
  test.eq(row.x, 100)
  test.eq(row.width, 40)
end)

test.it("lays out a row a click adds", function()
  load()
  test.click(100, 100, SURFACE)
  test.advance(16)
  test.eq(test.get("row").width, 40)
end)
