-- The composites a skin draws by name (the contract's `drawn`): in base,
-- material and tsugumori a range slider's handles follow the hand, a
-- rating's stars take a press, an accordion's headers carry their
-- titles, and none of the three draws nothing; tsugumori's blocks keep
-- their size while held.
--
--     MORF_SPEC_FILTER=kit_composite_skins_spec cargo test -p morf --test lua_specs

local test = morf.test

local function load(id)
  test.load { size = { 480, 360 }, source = ([==[
    local ui = require("morf.ui")
    local kit = assert(require("lib.kit.skin_package").try(%q, { variant = "dark" }))
    package.loaded.kit = kit
    local w = require("lib.kit.widgets")
    local root = ui.Item { width = 480, height = 360 }
    local stars, rating = w.rating { id = "stars", x = 20, y = 90, value = 2 }
    ui.reparent((w.range_slider { id = "rs", x = 20, y = 20, width = 320, height = 44, low = 20, high = 80 }), root)
    ui.reparent(stars, root)
    ui.reparent((w.accordion { id = "acc", x = 20, y = 140, width = 300, expanded = 1, items = {
      { title = "General", icon = "settings", content = w.label { text = "Body" } },
      { title = "Privacy", content = w.label { text = "Body 2" } } } }), root)
    morf.ipc.problems = function() return table.concat(require("lib.kit.check").kit(kit), "; ") end
    morf.ipc.rated = function() return rating.get_value() end
  ]==]):format(id) }
  test.settle(300)
end

local TITLE = { base = "General", material = "General", tsugumori = "01 | GENERAL" }

for _, id in ipairs { "base", "material", "tsugumori" } do
  test.it(id .. " draws a range slider whose held handle follows the hand", function()
    load(id)
    test.eq(test.ipc("problems"), "")
    local box, low, high = test.get("rs"), test.get("rs-low"), test.get("rs-high")
    test.truthy(high.x > low.x + 100, "the handles stand apart")
    local y = box.y + box.height / 2
    test.press(low.x + low.width / 2, y)
    test.move(box.x + 120, y) test.advance(16)
    local held = test.get("rs-low")
    test.near(held.x + held.width / 2, box.x + 120, 2, "the held handle trails the hand")
    test.near(test.get("rs-high").x, high.x, 0.01, "the other handle moved")
    test.release(box.x + 120, y) test.settle(400)
    test.eq(test.logs("error"), {})
  end)

  test.it(id .. " draws a rating's stars and an accordion's titled headers", function()
    load(id)
    test.click("stars-star-4") test.settle(100)
    test.eq(test.ipc("rated"), 4)
    test.truthy(test.find { text = TITLE[id], visible = true }, "the first header's title")
    test.click("acc-header-2") test.settle(400)
    test.truthy(test.find { text = "Body 2", visible = true }, "the second section opened")
    test.eq(test.logs("error"), {})
  end)
end

test.it("keeps tsugumori's range slider blocks whole while one is held", function()
  load("tsugumori")
  local box, low = test.get("rs"), test.get("rs-low")
  test.eq({ low.width, low.height }, { 10, 20 })
  local y = box.y + box.height / 2
  test.press(low.x + low.width / 2, y)
  test.move(box.x + 120, y) test.advance(16)
  local held = test.get("rs-low")
  test.eq({ held.width, held.height }, { 10, 20 })
  test.release(box.x + 120, y) test.settle(300)
  test.eq(test.logs("error"), {})
end)
