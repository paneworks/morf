-- The default kit's display skins: an osd ground dark under either scheme,
-- as libadwaita's, with its labels and icons light, also inside the kit's
-- plain containers in it and dim ones at the dim opacity, and a window
-- title centred in the width it is given.
--
--     MORF_SPEC_FILTER=kit_display_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local aligned = {}
  local Text = ui.Text
  ui.Text = function(props) aligned[props.text] = props.horizontal_alignment return Text(props) end
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local ink = { label = w.label { text = "Volume" }, icon = w.image { icon = "volume_up" },
    own = w.label { text = "Muted", color = "#ff0000" },
    boxed = w.label { text = "Boxed" }, row = w.label { text = "Row" }, framed = w.label { text = "Framed" },
    nested_own = w.label { text = "Red", color = "#ff0000" },
    dim = w.label { text = "Dim", variant = "dim" }, dim_icon = w.image { icon = "volume_off", variant = "dim" } }
  local osd = w.box { id = "osd", variant = "osd", width = 80, height = 40, ink.label, ink.icon, ink.own,
    ink.dim_icon, w.box { ink.boxed, ink.dim },
    w.box { orientation = "vertical", w.box { orientation = "horizontal", ink.row, ink.nested_own } },
    w.frame { ink.framed } }
  ui.Item { width = 400, height = 200, osd,
    (w.window_title { id = "title", y = 100, title = "Files", subtitle = "~/Documents", width = 200 }) }
  local function hex(c) c = morf.color(c) return c:hex():sub(1, 7), math.floor(c.a * 100 + 0.5) / 100 end
  morf.ipc.osd = function() return hex(kit.draw.surface_of(osd).layers.plate.fill_color) end
  morf.ipc.ink = function(name) return hex(ink[name].color) end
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

test.it("draws the labels and icons in an osd box light under a light scheme", function()
  load()
  test.prefer("color_scheme", "light") test.settle(50)
  for _, name in ipairs { "label", "icon" } do
    local hex, a = test.ipc("ink", name)
    test.eq(hex, "#ffffff")
    test.eq(a, 0.9)
  end
  test.eq(test.ipc("ink", "own"), "#ff0000")
end)

test.it("draws the labels in the kit's containers inside an osd box light", function()
  load()
  test.prefer("color_scheme", "light") test.settle(50)
  for _, name in ipairs { "boxed", "row", "framed" } do
    local hex, a = test.ipc("ink", name)
    test.eq(hex, "#ffffff")
    test.eq(a, 0.9)
  end
  test.eq(test.ipc("ink", "nested_own"), "#ff0000")
end)

test.it("draws the dim labels and icons in an osd box white at the dim opacity", function()
  load()
  test.prefer("color_scheme", "light") test.settle(50)
  for _, name in ipairs { "dim", "dim_icon" } do
    local hex, a = test.ipc("ink", name)
    test.eq(hex, "#ffffff")
    test.near(a, 0.9 * 0.55, 0.01)
  end
end)

test.it("centres a window title and its subtitle in the width it is given", function()
  load()
  test.eq(test.get({ text = "Files" }).width, 200)
  test.eq(test.ipc("aligned", "Files"), "center")
  test.eq(test.ipc("aligned", "~/Documents"), "center")
end)
