-- The material skin's optional readings: a gauge, a meter, a dial, an
-- emblem and a status banner, found by name and drawn as fields.
local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local skin = require("lib.kit.skin")
  local rects, made = 0, {}
  local make_rect = ui.Rect
  ui.Rect = function(props) rects = rects + 1 return make_rect(props) end
  local root = ui.Item { width = 800, height = 600 }
  local level = morf.signal("readings.level", 0.5)
  local NAMES = { "gauge", "meter", "dial", "emblem", "status_banner" }
  morf.ipc.use = function(id)
    package.loaded.kit = packages.make(id, { variant = "light" })
    local found = {}
    for _, name in ipairs(NAMES) do
      if type(skin.find(name)) == "function" then found[#found + 1] = name end
    end
    return table.concat(found, " ")
  end
  morf.ipc.draw = function()
    local draw = package.loaded.kit.draw
    local surface = draw.surface
    draw.surface = function(props)
      local node = surface(props)
      made[#made + 1] = node
      return node
    end
    rects = 0
    local function value() return level:get() end
    local find = skin.find
    local built = ui.Item { width = 800, height = 600,
      find("meter") { id = "meter", width = 200, height = 8, value = value },
      find("meter") { id = "column", x = 300, width = 10, height = 100, value = value, vertical = true, gap = 3,
        dot = false },
      find("gauge") { id = "gauge", y = 120, size = 120, value = value, sweep = 300, from = -150, wave = 3,
        disc = "#dddddd" },
      find("dial") { id = "dial", x = 300, y = 120, size = 120, value = value },
      find("emblem") { id = "emblem", x = 500, y = 120, size = 48, kind = "warn" },
      find("status_banner") { id = "banner", y = 300, width = 400, kind = "ok", title = "Normal",
        subtitle = "Running smoothly" },
      find("meter") { id = "wavy", y = 380, width = 200, height = 8, value = value, wave = 3 },
    }
    draw.surface = surface
    ui.reparent(built, root)
    return rects
  end
  morf.ipc.level = function(v) level:set(v) return true end
  -- Surface `i`'s box along with whether it shows.
  morf.ipc.box = function(i)
    local node = made[i]
    local function get(v) if type(v) == "function" then return v() end return v end
    return { x = get(node.x), y = get(node.y), width = get(node.width), height = get(node.height),
      visible = get(node.visible) ~= false }
  end
]==]

local function load()
  test.load { source = HOST, size = { 800, 600 } }
  test.settle(10)
  return test.ipc("use", "material")
end

test.it("material draws its readings by name", function()
  test.eq(load(), "gauge meter dial emblem status_banner")
end)

test.it("draws their plates, dots and pills as fields", function()
  load()
  test.eq(test.ipc("draw"), 0, "a reading drew a Rect")
  test.settle(800)
  test.truthy(test.find { id = "banner", visible = true }, "the banner is not shown")
  test.truthy(test.find { text = "Normal", visible = true }, "the banner has no title")
  test.eq(#test.logs("error"), 0)
end)

test.it("a meter given a wave draws its value as one swinging line", function()
  load()
  test.ipc("draw")
  test.settle(800)
  local wavy, line = test.get("wavy"), nil
  for _, node in ipairs(test.nodes()) do
    if node.element == "Path" and node.parent == wavy.handle then line = node end
  end
  test.truthy(line, "the value is not a line")
  test.near(line.width, 200, 0.01)
  test.near(line.height, 8 + 2 * 3, 0.01)
end)

test.it("a meter's value, its gap and the rest of its track", function()
  load()
  test.ipc("draw")
  test.settle(800)
  local track, value, dot = test.ipc("box", 1), test.ipc("box", 2), test.ipc("box", 3)
  test.near(value.width, 100, 0.5)
  test.near(track.x, 104, 0.5)
  test.near(track.width, 96, 0.5)
  test.near(dot.x, 200 - 8 * 0.7, 0.01)
  local rest, lit = test.ipc("box", 4), test.ipc("box", 5)
  test.near(lit.height, 50, 0.5)
  test.near(lit.y, 50, 0.5)
  test.near(rest.y, 0, 0.01)
  test.near(rest.height, 47, 0.5)
  test.ipc("level", 1)
  test.settle(800)
  test.falsy(test.ipc("box", 1).visible, "a full meter still shows its track")
  test.near(test.ipc("box", 2).width, 200, 0.5)
  test.falsy(test.ipc("box", 4).visible, "a full column still shows its track")
end)
