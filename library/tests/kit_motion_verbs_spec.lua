-- Motion verbs (lib.kit.motion): a skin that replaces one changes only
-- what that verb moves, a verb no skin brings is the kit's own (and a
-- switch rebuilds with the new one), and reduced, a travel lands at once.
--
--     MORF_SPEC_FILTER=kit_motion_verbs_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local skin = require("lib.kit.skin")
  local w = require("lib.kit.widgets")
  local default = require("lib.kit.skins.default")
  local kit = default.kit
  local calls = { travel = 0, press = 0 }
  skin.define("probe", { motion = {
    travel = function(base, ...) calls.travel = calls.travel + 1 return base(...) end,
  } }, { extends = "default" })
  skin.define("presses", { motion = {
    press = function(base, ...) calls.press = calls.press + 1 return base(...) end,
  } }, { extends = "default" })
  local current = morf.signal("test.current", 1)
  local moved = ui.Item { width = 10, height = 10 }
  ui.Item { width = 400, height = 200,
    w.toggle_group { id = "tg", x = 10, y = 10, items = { "A", "B", "C" }, item_width = 60, item_height = 30,
      current = function() return current:get() end },
    w.button { id = "go", x = 10, y = 100, label = "Go" },
    moved }
  morf.ipc.use = function(name) skin.use(name) return skin.current() end
  morf.ipc.pick = function(i) current:set(i) end
  morf.ipc.calls = function() local c = calls calls = { travel = 0, press = 0 } return c.travel, c.press end
  morf.ipc.travel = function(reduced)
    local k = reduced and default.make { reduced_motion = true, use = false } or kit
    moved.x, moved.y, moved.width, moved.height = 0, 0, 10, 10
    k.motion.travel(moved, { 0, 0, 10, 10 }, { 50, 60, 70, 80 }, 300)
    return moved.x, moved.width
  end
  morf.ipc.box = function() return moved.x, moved.y, moved.width, moved.height end
  morf.ipc.verb = function(name) return skin.verb(name) ~= nil end
]==]

local function load() test.load { source = HOST, size = { 400, 200 } } test.settle(300) end

test.it("a skin that replaces travel moves a selection with it and leaves a press alone", function()
  load()
  test.eq(test.ipc("use", "probe"), "probe")
  test.settle(100)
  test.ipc("calls")
  test.ipc("pick", 3)
  test.settle(700)
  local travels = test.ipc("calls")
  test.eq(travels > 0, true)
  test.click("go")
  test.settle(400)
  test.eq(test.ipc("calls"), 0)
end)

test.it("a verb no skin brings is the kit's own", function()
  load()
  test.ipc("calls")
  test.ipc("use", "presses")
  local _, presses = test.ipc("calls")
  test.eq(presses > 0, true)
  test.eq(test.ipc("verb", "travel"), false)
  test.eq(test.ipc("verb", "press"), true)
  local x = test.ipc("travel", false)
  test.eq(x < 50, true)
  test.settle(600)
  local bx, by, bw, bh = test.ipc("box")
  test.eq({ bx, by, bw, bh }, { 50, 60, 70, 80 })
end)

test.it("lands a travel at once with motion reduced, whichever skin brings it", function()
  load()
  test.ipc("use", "probe")
  test.ipc("calls")
  local x, width = test.ipc("travel", true)
  test.eq({ x, width }, { 50, 70 })
  test.eq(test.ipc("calls"), 0)
end)
