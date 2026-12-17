-- halo's details on the pixel, tsugumori and material skins: a set's head
-- mark, numbered views, pixel sprites, a check's bloom, Material's popup
-- entry and pixel's stepped wipe.
local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local skin = require("lib.kit.skin")
  local root = ui.Item { width = 800, height = 600 }
  local built, scaled, play = nil, 0, morf.animation.play
  morf.animation.play = function(spec)
    for _, track in ipairs(spec) do if track.property == "scale" then scaled = scaled + 1 end end
    return play(spec)
  end
  morf.ipc.scaled = function() return scaled end
  morf.ipc.use = function(id)
    if built then ui.destroy(built, true) end
    package.loaded.kit = packages.make(id, { variant = "light" })
    local w = require("lib.kit.widgets")
    local group = require("lib.kit.composites").preferences_group { width = 360, title = "Network", caption = "設定",
      rows = { ui.Item { width = 360, height = 40 } } }
    group.y = 160
    built = ui.Item { width = 800, height = 600,
      w.check_button { id = "check", label = "Wi-Fi", y = 10 },
      w.inline_view_switcher { id = "nav", y = 60, item_width = 96, current = 2,
        items = { { label = "Hive" }, { label = "Theme" } } },
      w.image { id = "tick", y = 120, icon = "check", pixel_size = 24 },
      group }
    ui.reparent(built, root)
    return type(skin.find("section_mark")) == "function"
  end
  morf.ipc.appear = function()
    local shut = require("lib.kit.motion").current().appear("popover_menu", { placement = "bottom" },
      { open = function() return false end })
    local y = shut.scale_y
    if type(y) == "function" then y = y() end
    return y or 1
  end
  morf.ipc.wipe = function()
    require("lib.kit.motion").current().change_skin(root, { width = 800, height = 600 })
    return true
  end
]==]

local function load(id)
  test.load { source = HOST, size = { 800, 600 } }
  test.settle(10)
  local marked = test.ipc("use", id)
  test.settle(400)
  return marked
end

local function visible(text) return test.find { text = text, visible = true } ~= nil end

test.it("marks a set's head under pixel and tsugumori, not material", function()
  test.truthy(load("pixel"))
  test.falsy(visible("設定"))
  test.truthy(load("tsugumori"))
  test.truthy(visible("設定"))
  test.falsy(load("material"))
end)

test.it("numbers the views under tsugumori only", function()
  load("tsugumori")
  test.truthy(visible("01"))
  test.truthy(visible("02"))
  load("material")
  test.falsy(visible("01"))
end)

test.it("draws a pixel sprite for an icon it has one for", function()
  load("pixel")
  test.falsy(visible("check"))
  load("material")
  test.truthy(visible("check"))
end)

test.it("blooms a material check as it is checked, not a pixel one", function()
  for _, case in ipairs { { "material", 1 }, { "pixel", 0 } } do
    load(case[1])
    local before = test.ipc("scaled")
    test.click("check")
    test.settle(600)
    test.eq(test.ipc("scaled") - before, case[2], case[1])
  end
end)

test.it("opens a material menu squashed, a pixel one as the base skin has it", function()
  load("material")
  test.eq(test.ipc("appear"), 0.72)
  load("pixel")
  test.eq(test.ipc("appear"), 1)
end)

test.it("wipes the old look away under pixel and lets it go", function()
  load("pixel")
  test.truthy(test.ipc("wipe"))
  test.advance(100)
  test.truthy(test.get("kit-change-skin"))
  test.settle(1200)
  test.falsy(test.find { id = "kit-change-skin" })
  test.eq(#test.logs("error"), 0)
end)
