-- The default kit's display skins: an osd ground dark under either scheme,
-- as libadwaita's, and a window title centred in the width it is given.
--
--     morf test --no-dbus library/tests/kit_display_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local aligned = {}
  local Text = ui.Text
  ui.Text = function(props) aligned[props.text] = props.horizontal_alignment return Text(props) end
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local osd = w.box { id = "osd", variant = "osd", width = 80, height = 40 }
  ui.Item { width = 400, height = 200, osd,
    (w.window_title { id = "title", y = 100, title = "Files", subtitle = "~/Documents", width = 200 }) }
  morf.ipc.osd = function() local c = osd.color return c:hex():sub(1, 7), math.floor(c.a * 100 + 0.5) / 100 end
  morf.ipc.aligned = function(text) return aligned[text] end
]]

local function load() test.load { source = HOST, size = { 400, 200 } } test.settle(50) end

test.it("draws an osd ground dark under a light scheme and a dark one", function()
  load()
  local function ground(alpha)
    local hex, a = test.ipc("osd")
    test.eq(hex, "#000000")
    test.eq(a, alpha)
  end
  test.prefer("color_scheme", "light") test.settle(50)
  ground(0.7)
  test.prefer("color_scheme", "dark") test.settle(50)
  ground(0.7)
  test.prefer("contrast", "high") test.settle(50)
  ground(0.9)
end)

test.it("centres a window title and its subtitle in the width it is given", function()
  load()
  test.eq(test.get({ text = "Files" }).width, 200)
  test.eq(test.ipc("aligned", "Files"), "center")
  test.eq(test.ipc("aligned", "~/Documents"), "center")
end)
