-- Surfaces (lib.kit.surface) read the shape tokens: `stroke` dashes and
-- trims every outline a surface draws, a border or a focus ring alike, and
-- the `depth` tokens a surface names give its drop shadow, a glow round it
-- and a shadow within it, alone or together, a field of the token's
-- replaced where the surface gives one. In every skin a plate's radius is
-- free for a claim to move.
--
--     MORF_SPEC_FILTER=kit_surface_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local tokens = require("skins.base.tokens")
  local base = require("skins.base.kit")
  local shape = setmetatable({ flat = false, stroke = { width = 2, dash = { 4, 2 }, dash_offset = 1, trim_end = 0.5 },
    depth = { shadow = tokens.depth(3, 8, 1, 0.5), glow = tokens.depth(0, 6, 0, 0.6),
      inner = tokens.depth(2, 3, 1, 0.4) } }, { __index = tokens.shape })
  local kit = base.make { variant = "light", name = "surface_spec", use = false,
    tokens = setmetatable({ shape = shape }, { __index = tokens }) }
  local plain = base.make { variant = "light", name = "surface_spec_plain", use = false }
  local draw = kit.draw
  local focused = morf.signal("spec.focused", false)
  local made = {
    edged = draw.surface { width = 40, height = 20, border = {} },
    ringed = draw.surface { width = 40, height = 20, focus = function() return focused:get() end },
    deep = draw.surface { width = 40, height = 20, depth = { "glow", "inner" } },
    lifted = draw.surface { width = 40, height = 20, depth = "shadow" },
    over = draw.surface { width = 40, height = 20, depth = { "glow", blur = 10, falloff = 2 } },
    plain = plain.draw.surface { width = 40, height = 20, border = {} },
  }
  ui.sdf_shape("spec_gem", { params = { inset = 0 }, lua = "function distance(p, half, inset) return abs(p.x) + abs(p.y) - half.x + inset end" })
  made.shaped = draw.surface { width = 40, height = 20, fill = "#0000ff", shape = { "spec_gem", inset = 3 },
    states = { hover = "#ffffff" }, on = { hover = function() return false end } }
  morf.ipc.shape_of = function(layer)
    local l = draw.surface_of(made.shaped).layers[layer]
    return l.shape, l.inset
  end
  local checked = morf.signal("spec.checked", false)
  local function never() return false end
  local function toned(fill, hover, press)
    return draw.surface { width = 40, height = 20, fill = fill, on = { hover = never, checked = function() return checked:get() end,
      press = never }, states = { hover = hover, checked = "#00ff00", press = press } }
  end
  local toned_ones = {
    solid = toned("#0000ff", "#ffffff40", "#ffffff40"),
    clear = toned("#00000000", "#ffffff40"),
    wash = toned("#ffffff1a", "#ffffff40"),
  }
  for _, node in pairs(toned_ones) do made[#made + 1] = node end
  morf.ipc.tone = function(name, state)
    return tostring(morf.color(draw.surface_of(toned_ones[name]).layers[state].fill_color))
  end
  morf.ipc.check = function(on) checked:set(on) end
  local root = ui.Item { width = 400, height = 100 }
  for _, node in pairs(made) do ui.reparent(node, root) end
  morf.ipc.prop = function(name, key)
    local v = made[name][key]
    if type(v) == "table" then
      local out = {}
      for i, x in ipairs(v) do out[i] = ("%g"):format(x) end
      return table.concat(out, ",")
    end
    return v
  end
  morf.ipc.alpha = function(name, key) return morf.color(made[name][key]).a end
  morf.ipc.focus = function(on) focused:set(on) end
]]

local function load() test.load { source = HOST, size = { 400, 100 } } test.settle(50) end

test.it("cuts every layer to a registered shape by its name", function()
  load()
  for _, layer in ipairs { "plate", "hover" } do
    local shape, inset = test.ipc("shape_of", layer)
    test.eq(shape, "spec_gem", layer)
    test.eq(inset, 3, layer .. "'s parameter")
  end
end)

test.it("keeps the plate under a see-through state", function()
  load()
  test.eq(test.ipc("tone", "solid", "hover"), "#4040ff", "a quarter of white over the plate")
  test.eq(test.ipc("tone", "clear", "hover"), "#ffffff40", "nothing under a flat control's tone")
  test.eq(test.ipc("tone", "wash", "hover"), "#ffffff40", "a stronger tone takes a weaker plate's place")
  test.eq(test.ipc("tone", "solid", "press"), "#4040ff", "pressed, over the plate")
  test.ipc("check", true)
  test.settle(50)
  test.eq(test.ipc("tone", "solid", "press"), "#40ff40", "pressed, over the checked tone")
end)

test.it("dashes and trims a border as the stroke token says", function()
  load()
  test.eq(test.ipc("prop", "edged", "stroke_width"), 2, "the token's width")
  test.eq(test.ipc("prop", "edged", "stroke_dash"), "4,2", "the token's dashes")
  test.eq(test.ipc("prop", "edged", "stroke_dash_offset"), 1, "the token's dash offset")
  test.eq(test.ipc("prop", "edged", "stroke_trim_end"), 0.5, "the token's trim")
  test.eq(test.ipc("prop", "plain", "stroke_dash"), "", "base draws whole lines")
  test.eq(test.ipc("prop", "plain", "stroke_trim_end"), 1, "base draws all of the outline")
end)

test.it("draws a focus ring alone, dashed as the border would be", function()
  load()
  test.eq(test.ipc("prop", "ringed", "stroke_width"), 0, "no outline at rest without a border")
  test.ipc("focus", true)
  test.settle(50)
  test.eq(test.ipc("prop", "ringed", "stroke_width"), 2, "the focus ring's width")
  test.eq(test.ipc("prop", "ringed", "stroke_dash"), "4,2", "the ring takes the token's dashes")
end)

test.it("lights and shades a surface from its depth tokens", function()
  load()
  test.eq(test.ipc("prop", "deep", "glow_radius"), 6, "the glow token's reach")
  test.near(test.ipc("alpha", "deep", "glow_color"), 0.6, 0.01, "the glow token's opacity")
  test.eq(test.ipc("prop", "deep", "inner_shadow_blur"), 3, "the inner token's blur")
  test.eq(test.ipc("prop", "deep", "inner_shadow_spread"), 1, "the inner token's spread")
  test.eq(test.ipc("prop", "deep", "inner_shadow_offset_y"), 2, "the inner token's offset")
  test.truthy(test.ipc("alpha", "deep", "inner_shadow_color") > 0, "a shade within")
  test.eq(test.ipc("prop", "deep", "shadow_blur"), 0, "no drop shadow unless named")
  test.eq(test.ipc("prop", "lifted", "shadow_blur"), 8, "the shadow token's blur")
  test.eq(test.ipc("prop", "lifted", "shadow_offset_y"), 3, "the shadow token's offset")
  test.eq(test.ipc("prop", "lifted", "glow_radius"), 0, "no glow unless named")
  test.eq(test.ipc("prop", "over", "glow_radius"), 10, "a field the surface gives over the token's")
  test.eq(test.ipc("prop", "over", "glow_falloff"), 2, "and the glow's falloff")
end)

for _, id in ipairs { "adwaita", "material", "tsugumori", "pixel" } do
  test.it("leaves a plate's radius to whoever moves it, in " .. id, function()
    test.load { size = { 200, 100 }, source = ([==[
      local ui = require("morf.ui")
      local kit = require("lib.kit.skin_package").make(%q, { variant = "light" })
      local down = morf.signal("spec.down", false)
      local node = kit.draw.surface { width = 120, height = 60, radius = 12, fill = "#ffffff" }
      local plate = kit.draw.surface_of(node).layers.plate
      ui.claims(plate, { rest = { motion = { duration = 0 },
        set = { radius = function() return down:get() and 4 or 12 end } } })
      ui.reparent(node, ui.Item { width = 200, height = 100 })
      morf.ipc.press = function(on) down:set(on) end
      morf.ipc.radius = function() return plate.radius end
    ]==]):format(id) }
    test.eq(test.ipc("radius"), 12)
    test.ipc("press", true)
    test.settle(50)
    test.eq(test.ipc("radius"), 4)
    test.eq(test.logs("error"), {})
  end)
end

test.it("cuts a stepped pill and a dot no deeper than a third of their side", function()
  test.load { size = { 200, 100 }, source = [==[
    local ui = require("morf.ui")
    local draw = require("lib.kit.skin_package").make("pixel", {}).draw
    local plates = {}
    local function make(name, w, h, radius)
      local node = draw.surface { width = w, height = h, size = "full", radius = radius, fill = "#ffffff" }
      plates[name] = draw.surface_of(node).layers.plate
      return node
    end
    morf.ipc.radius = function(name) return plates[name].radius end
    return ui.Item { width = 200, height = 100, make("pill", 120, 48, 24), make("dot", 8, 8, 4),
      make("bound", 8, 8, function() return 4 end), make("card", 120, 48, function() return 3 end) }
  ]==] }
  test.settle(50)
  test.eq({ test.ipc("radius", "pill"), test.ipc("radius", "dot"), test.ipc("radius", "bound"), test.ipc("radius", "card") },
    { 6, 2, 2, 3 })
end)
