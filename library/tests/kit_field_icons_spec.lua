-- Icons a skin draws as distance fields (`icon_mode = "field"`): pixel's
-- glyph runs, for the names it has no drawing of, on a pixel grid; tsugumori's drawings chamfered and traced on
-- request, and adwaita's left as pictures.
--
--     MORF_SPEC_FILTER=kit_field_icons cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local packages = require("lib.kit.skin_package")
  local kits, made = {}, {}
  local function kit(id)
    kits[id] = kits[id] or packages.try(id, { use = false })
    return kits[id]
  end
  morf.ipc.icon = function(skin, id, name, props)
    props = props or {}
    props.id = id
    made[id] = kit(skin).draw.icon(name, 16, nil, props)
    return true
  end
  morf.ipc.prop = function(id, key) return made[id][key] end
  morf.ipc.reink = function(skin, id, name)
    local draw = kit(skin).draw
    local node = draw.inked(draw.icon(name, 16, nil, { id = id }))
    draw.reink({ node }, function() return morf.color("#ff0000") end)
    return tostring(node.fill_color) == tostring(morf.color("#ff0000"))
  end
]==]

local function load()
  test.load { source = HOST, size = { 64, 64 } }
  test.settle(10)
end

test.it("draws a name pixel has no icon for as the glyph's outline on a pixel grid", function()
  load()
  test.ipc("icon", "pixel", "pixel-flute", "piano")
  test.eq(test.get("pixel-flute").element, "Sdf")
  test.eq(test.ipc("prop", "pixel-flute", "edge"), "pixel")
  test.eq(test.ipc("prop", "pixel-flute", "edge_grid"), 1)
  test.eq(test.get({ element = "SdfShape", text = "piano" }).visible, true)
end)

test.it("draws tsugumori's drawings as fields, and traces them on request", function()
  load()
  test.ipc("icon", "tsugumori", "cad-wifi", "wifi", { trace = 0.5 })
  test.eq(test.get("cad-wifi").element, "Sdf")
  test.eq(test.ipc("prop", "cad-wifi", "stroke_trim_end"), 0.5)
  test.eq(test.ipc("prop", "cad-wifi", "stroke_width"), 1)
  local layers = test.find_all({ element = "SdfShape", visible = true })
  test.truthy(#layers >= 1, "no drawing layer")
end)

test.it("falls back to a glyph run for a name tsugumori has not drawn", function()
  load()
  test.ipc("icon", "tsugumori", "cad-home", "home")
  test.eq(test.get("cad-home").element, "Sdf")
  test.eq(test.get({ element = "SdfShape", text = "home" }).visible, true)
end)

test.it("leaves adwaita's icons as pictures", function()
  load()
  test.ipc("icon", "adwaita", "plain-wifi", "wifi")
  test.truthy(test.get("plain-wifi").element ~= "Sdf")
end)

test.it("reinks a field icon's fill", function()
  load()
  test.eq(test.ipc("reink", "pixel", "pixel-ink", "piano"), true)
end)
