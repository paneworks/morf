-- The `arrive` and `text_morph` verbs (lib.kit.motion): parts of a
-- surface revealed one after another, or standing where a gesture has
-- them, and text whose outline melts into its next value; with motion
-- reduced, both land at once.
--
--     MORF_SPEC_FILTER=kit_arrive_morph_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local motion = require("lib.kit.motion")
  local gesture = require("lib.kit.gesture")
  local default = require("lib.kit.skins.default")
  local verbs = motion.current()
  local still = default.make { reduced_motion = true, use = false }.motion
  local word = morf.signal("spec.word", "Hello")
  local function said() return word:get() end
  local label = verbs.text_morph { id = "label", x = 10, y = 10, width = 200, height = 30, text = said }
  local plain = still.text_morph { id = "plain", x = 10, y = 50, width = 200, height = 30, text = said }
  local parts, nodes = {}, {}
  for i = 1, 3 do
    nodes[i] = ui.Rect { x = 10 + (i - 1) * 60, y = 100, width = 50, height = 50, color = "#336699" }
    parts[i] = { node = nodes[i], hidden = { opacity = 0, translate_y = 40 }, rest = { opacity = 1, translate_y = 0 } }
  end
  ui.Item { width = 400, height = 200, label, plain, nodes[1], nodes[2], nodes[3] }
  local landed = 0
  local function release(from, to) return gesture.release(from, to, 0, function() landed = landed + 1 end) end
  morf.ipc.say = function(text) word:set(text) end
  morf.ipc.label = function(id)
    local node = id == "plain" and plain or label
    return node.text, node.morph_to, node.morph_progress
  end
  morf.ipc.place = function(progress) verbs.arrive(parts, { progress = progress }) end
  morf.ipc.arrive = function() verbs.arrive(parts, { progress = 1, release = release(0, 1) }) end
  morf.ipc.back = function(from) verbs.arrive(parts, { progress = 0, stagger = 0, release = release(from, 0) }) end
  morf.ipc.land = function() still.arrive(parts, { progress = 1, release = release(0, 1) }) end
  morf.ipc.part = function(i) return nodes[i].translate_y, nodes[i].opacity end
  morf.ipc.landed = function() return landed end
]==]

local function load()
  test.load { source = HOST, size = { 400, 200 } }
  test.advance(100)
end

test.it("text morphs from the old words into the new ones", function()
  load()
  test.ipc("say", "World")
  local text, from, progress = test.ipc("label")
  test.eq({ text, from, progress }, { "World", "Hello", 1 })
  test.advance(125)
  local _, _, midway = test.ipc("label")
  test.truthy(midway > 0 and midway < 1, "midway: " .. midway)
  test.settle(1000)
  test.eq({ test.ipc("label") }, { "World", "", 0 })
end)

test.it("a change mid-morph starts again from the words it was turning into", function()
  load()
  test.ipc("say", "World")
  test.advance(100)
  test.ipc("say", "Again")
  test.eq({ test.ipc("label") }, { "Again", "World", 1 })
  test.advance(160)
  local _, from, progress = test.ipc("label")
  test.eq(from, "World")
  test.truthy(progress > 0, "still morphing: " .. progress)
  test.settle(1000)
  test.eq({ test.ipc("label") }, { "Again", "", 0 })
end)

test.it("with motion reduced, text only changes", function()
  load()
  test.ipc("say", "World")
  test.eq({ test.ipc("label", "plain") }, { "World", "", 0 })
end)

test.it("parts arrive from where they hide, one after another", function()
  load()
  test.ipc("place", 0)
  test.eq({ test.ipc("part", 3) }, { 40, 0 })
  test.ipc("arrive")
  test.advance(48)
  local first = test.ipc("part", 1)
  local last, hidden = test.ipc("part", 3)
  test.truthy(first < 40, "the first is on its way: " .. first)
  test.eq({ last, hidden }, { 40, 0 })
  test.advance(48)
  test.truthy(test.ipc("part", 3) < 40, "the last follows")
  test.eq(test.ipc("landed"), 0)
  test.settle(2000)
  for i = 1, 3 do test.eq({ test.ipc("part", i) }, { 0, 1 }) end
  test.eq(test.ipc("landed"), 1)
end)

test.it("parts stand where a gesture has them and its release takes them on", function()
  load()
  test.ipc("place", 0.5)
  for i = 1, 3 do test.eq({ test.ipc("part", i) }, { 20, 0.5 }) end
  test.ipc("back", 0.5)
  test.advance(48)
  local y = test.ipc("part", 2)
  test.truthy(y > 20 and y < 40, "on its way back: " .. y)
  test.settle(2000)
  for i = 1, 3 do test.eq({ test.ipc("part", i) }, { 40, 0 }) end
  test.eq(test.ipc("landed"), 1)
end)

test.it("with motion reduced, parts land at once", function()
  load()
  test.ipc("place", 0)
  test.ipc("land")
  for i = 1, 3 do test.eq({ test.ipc("part", i) }, { 0, 1 }) end
  test.eq(test.ipc("landed"), 1)
end)
