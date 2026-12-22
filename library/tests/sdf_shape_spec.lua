-- A shape registered with ui.sdf_shape, in WGSL or in Lua: its layers name
-- it in `shape`, take its parameters under their own names and animate them,
-- and an input region samples its `cpu` twin, or takes its box without one;
-- one in Lua is measured by itself, for a region and for a press.
--
--     MORF_SPEC_FILTER=sdf_shape_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  ui.sdf_shape("diamond", {
    wgsl = "abs(p.x) + abs(p.y) - (min(half.x, half.y) - inset)",
    params = { inset = 2 },
    cpu = function(x, y, params)
      return math.abs(x) + math.abs(y)
        - (math.min(params.half_width, params.half_height) - params.inset)
    end,
  })
  ui.sdf_shape("blob", { wgsl = "length(p) - min(half.x, half.y)" })
  ui.sdf_shape("gem", { params = { inset = 2 }, lua = [[
    function distance(p, half, inset)
      return abs(p.x) + abs(p.y) - (min(half.x, half.y) - inset)
    end
  ]] })
  local gem = ui.SdfShape {
    id = "gem", inset = 4, shape = "diamond", width = 40, height = 40,
    behavior = { inset = { duration = 200, easing = "linear" } },
  }
  ui.Sdf { width = 40, height = 40, fill_color = "#ffffff", gem }
  morf.ipc.inset = function(value)
    if value then gem.inset = value end
    return gem.inset
  end
  morf.ipc.refused = function(name, spec)
    local ok, message = pcall(ui.sdf_shape, name, spec)
    return ok, tostring(message)
  end
  morf.ipc.rows = function(inset, shape)
    local region = morf.window.region {
      x = 10, y = 20, width = 10, height = 10, shape = shape or "diamond", inset = inset,
    }
    local runs = {}
    for _, group in ipairs(region.regions[1].regions) do
      for _, run in ipairs(group.regions) do
        runs[#runs + 1] = run.x .. "," .. run.y .. "," .. run.width
      end
    end
    return table.concat(runs, " ")
  end
  morf.ipc.run = function(fit)
    local ok, message = pcall(function()
      ui.Sdf { width = 40, height = 20, ui.SdfShape { id = "word", text = "ab", fit = fit, axes = { wght = 700 } } }
    end)
    return ok, tostring(message)
  end
  morf.ipc.digit = function(id, to)
    local digit = ui.SdfShape { id = id, shape = "glyph", glyph = "1", width = 20, height = 20 }
    ui.Sdf { width = 20, height = 20, digit }
    if to then digit.morph_to, digit.glyph_morph_to, digit.morph_progress = "glyph", to, 1 end
    return true
  end
  morf.ipc.box = function()
    local region = morf.window.region { width = 8, height = 8, shape = "blob" }
    return region.shape, region.width, #region.regions
  end
]==]

-- An area hit by a shape in Lua.
local PRESSED = [==[
  local ui = require("morf.ui")
  ui.sdf_shape("pressed_gem", { params = { inset = 0 }, lua = [[
    function distance(p, half, inset) return abs(p.x) + abs(p.y) - (half.x - inset) end
  ]] })
  local pressed = 0
  local cut = ui.SdfShape { shape = "pressed_gem", inset = 4, anchors = { fill = true }, fill_color = "#ffffff" }
  ui.MouseArea { width = 40, height = 40, hit_shape = cut, on_clicked = function() pressed = pressed + 1 end,
    ui.Sdf { anchors = { fill = true }, cut } }
  morf.ipc.pressed = function() return pressed end
]==]

local function load()
  test.load { source = HOST, size = { 40, 40 } }
  test.settle(50)
end

test.it("takes and animates a parameter under its own name", function()
  load()
  test.eq(test.ipc("inset"), 4)
  test.ipc("inset", 12)
  test.advance(100)
  local halfway = test.ipc("inset")
  test.truthy(halfway > 6 and halfway < 10, "halfway at " .. halfway)
  test.advance(200)
  test.eq(test.ipc("inset"), 12)
end)

test.it("refuses a built-in name, a taken parameter and too many", function()
  load()
  local ok, message = test.ipc("refused", "circle", { wgsl = "1.0" })
  test.eq(ok, false)
  test.truthy(message:find("built%-in"), message)
  ok, message = test.ipc("refused", "bad", { wgsl = "1.0", params = { radius = 1 } })
  test.eq(ok, false)
  test.truthy(message:find("already"), message)
  ok, message = test.ipc("refused", "many", { wgsl = "1.0", params = { a = 1, b = 2, c = 3, d = 4, e = 5 } })
  test.eq(ok, false)
  test.truthy(message:find("at most 4"), message)
  ok, message = test.ipc("refused", "text", { wgsl = 3 })
  test.eq(ok, false)
  test.truthy(message:find("wgsl must be a string"), message)
end)

test.it("samples the cpu function into the rows of an input region", function()
  load()
  test.eq(test.ipc("rows", 0),
    "14,20,2 13,21,4 12,22,6 11,23,8 10,24,10 10,25,10 11,26,8 12,27,6 13,28,4 14,29,2")
  test.eq(test.ipc("rows"), "14,22,2 13,23,4 12,24,6 12,25,6 13,26,4 14,27,2")
end)

test.it("measures a shape in Lua by itself, for a region", function()
  load()
  for _, inset in ipairs { 0, 1, 3 } do
    test.eq(test.ipc("rows", inset, "gem"), test.ipc("rows", inset, "diamond"), "inset " .. inset)
  end
end)

test.it("hears a press only on a shape in Lua", function()
  test.load { source = PRESSED, size = { 40, 40 } }
  test.settle(50)
  test.click(4, 4)
  test.eq(test.ipc("pressed"), 0, "a corner off the shape")
  test.click(2, 20)
  test.eq(test.ipc("pressed"), 0, "past the point its parameter pulls in")
  test.click(20, 20)
  test.eq(test.ipc("pressed"), 1, "its middle")
end)

test.it("says what is wrong with a shape in Lua, by its line", function()
  load()
  local ok, message = test.ipc("refused", "bad", { lua = "function distance(p, half)\n  return wide\nend" })
  test.eq(ok, false)
  test.truthy(message:find("bad:2: `wide` is not defined", 1, true), message)
  ok, message = test.ipc("refused", "both", { lua = "function distance(p, half) return p.x end", wgsl = "1.0" })
  test.eq(ok, false)
  test.truthy(message:find("lua or wgsl, not both", 1, true), message)
end)

test.it("takes a run of text placed by its outline or its canvas", function()
  load()
  test.eq(test.ipc("run", "canvas"), true)
  test.eq(test.get("word").text, "ab")
  local ok, message = test.ipc("run", "page")
  test.eq(ok, false)
  test.truthy(message:find("not outline or canvas"), message)
end)

test.it("reads a glyph layer's text as the glyph its morph is nearer", function()
  load()
  test.ipc("digit", "still")
  test.eq(test.get("still").text, "1")
  test.ipc("digit", "rolled", "4")
  test.eq(test.get("rolled").text, "4")
end)

test.it("gives a shape with no cpu function its box", function()
  load()
  local shape, width, children = test.ipc("box")
  test.eq(shape, "rect")
  test.eq(width, 8)
  test.eq(children, 0)
end)
