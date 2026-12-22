-- An app's own picture and its words, in every skin's launcher, dock,
-- window switcher and quick tile: a picture that is found is drawn as one,
-- a name no icon has never as letters, and a line too long for its row
-- ends within it, from its first frame.
--
--     MORF_SPEC_FILTER=kit_app_icons_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skin_package").make(%q, { variant = "dark" })
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local LONG = ("A very long description of what it does "):rep(6)
  local PICTURE = %q
  local entries = {
    { title = "Drawn", subtitle = LONG, picture = PICTURE, name = "Drawn", app = "Drawn" },
    { title = "Missing", subtitle = "Short", icon = "org.example.Missing", name = "Missing", app = "Missing" },
    { title = "Lost", subtitle = "Short", icon = "morf_no_such_app", picture = "morf_no_such_app", name = "Lost", app = "Lost" },
    { title = "Symbol", subtitle = "Short", icon = "folder", name = "Symbol", app = "Symbol" },
  }
  local root = ui.Item { width = 700, height = 700 }
  ui.reparent((w.launcher { id = "run", x = 0, y = 0, width = 360, results = entries, current = 1 }), root)
  ui.reparent((w.app_dock { id = "dock", x = 0, y = 500, width = 300, height = 64, items = entries }), root)
  ui.reparent((w.quick_tile { id = "tile", x = 400, y = 20, width = 184, height = 56, icon = "wifi", title = "Mesh",
    subtitle = LONG, has_detail = true }), root)
  local node, _, ctl = w.window_switcher { id = "alt", x = 0, y = 540, windows = entries }
  ui.reparent(node, root)
  morf.ipc.open = function() ctl.open(1) end
]==]

local PATH = "/tmp/morf-app-icon-" .. tostring(morf.process_id) .. ".svg"
local SVG = "<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16'><rect width='16' height='16' fill='#f00'/></svg>"

for _, id in ipairs { "base", "adwaita", "material", "tsugumori", "pixel" } do
  test.it("draws apps by their pictures and keeps their words in the row, in " .. id, function()
    assert(morf.fs.write(PATH, SVG))
    test.load { size = { 700, 700 }, source = HOST:format(id, PATH) }
    test.advance(16)
    local first = test.get(function(n)
      return n.element == "Text" and n.visible and tostring(n.text):upper() == "DRAWN" and n.x < 360 and n.y < 400
    end)
    test.truthy(first.width > 200, id .. ": the first frame gives a name " .. first.width .. " px")
    local words = test.get(function(n)
      return n.element == "Text" and n.visible and tostring(n.text):upper() == "MESH"
    end)
    test.truthy(words.width > 60, id .. ": the first frame gives a tile's title " .. words.width .. " px")
    test.ipc("open")
    test.settle(500)
    local pictures = test.find_all { element = "Image", visible = true }
    test.truthy(#pictures >= 3, #pictures .. " pictures, one each in the launcher, the dock and the switcher")
    for _, name in ipairs { "org.example.Missing", "morf_no_such_app" } do
      test.falsy(test.find { text = name }, name .. ", a missing icon's name, is drawn as text")
    end
    local row, tile = test.get("run"), test.get("tile")
    for _, line in ipairs(test.find_all { element = "Text", visible = true }) do
      local text = tostring(line.text)
      if text:upper():sub(1, 11) == "A VERY LONG" then
        local box = line.x < 380 and row or tile
        test.truthy(line.x + line.width <= box.x + box.width, id .. ": " .. line.x + line.width .. " ends in " .. box.x + box.width)
      end
    end
    test.eq(test.logs("error"), {})
    morf.fs.remove(PATH)
  end)
end
