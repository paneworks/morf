-- lib.kit.control and lib.kit.skin over morf.kit.native: a bare Control
-- drawn by a skin, each theme drawing it whole, a widget drawn by its
-- alias, and a theme switch that rebuilds in place with no node left behind.
--
--     MORF_SPEC_FILTER=kit_control_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local skin = require("lib.kit.skin")
  local control = require("lib.kit.control")
  local native = require("morf.kit.native")
  local built = {}
  local function content() return ui.Text { id = "content-base", text = "base" } end
  local base = { Control = function(t)
    built[#built + 1] = "base"
    return {
      background = ui.Rect { id = "bg-base", anchors = { fill = true },
        color = function() return t.hovered and "#ff0000" or "#202020" end },
      content = content(),
    }
  end }
  skin.define("base", { skins = base })
  -- Its own background, slot by slot, and the same content.
  skin.define("square", { skins = { Control = {
    background = function(t) built[#built + 1] = "square"
      return ui.Rect { id = "bg-square", anchors = { fill = true }, color = "#00ff00" } end,
    content = content,
  } } })
  -- The same drawings under another name.
  skin.define("bare", { skins = base })
  -- The card drawn by its alias: over a slot table, and over a whole drawing.
  skin.define("aliased", { skins = {
    Control = {
      background = function() return ui.Rect { id = "bg-archetype", anchors = { fill = true }, color = "#0000ff" } end,
      content = function() return ui.Text { id = "content-archetype", text = "archetype" } end,
    },
    Card = function() return { background = ui.Rect { id = "bg-card", anchors = { fill = true }, color = "#ff00ff" } } end,
  } })
  skin.define("whole", { skins = {
    Control = function() built[#built + 1] = "whole" return { background = ui.Rect { anchors = { fill = true } } } end,
    Card = function() built[#built + 1] = "card" return { background = ui.Rect { anchors = { fill = true } } } end,
  } })
  skin.use("base")
  local clicks = 0
  local root = ui.Item { width = 400, height = 200 }
  local node = control.make("Control", "Control", { id = "the-control", x = 10, y = 10, padding = 8,
    on_clicked = function() clicks = clicks + 1 end })
  ui.reparent(node, root)
  local other = control.make("Control", "Card", { id = "the-card", x = 200, y = 10, width = 120, height = 60 })
  ui.reparent(other, root)
  morf.ipc.use = function(name) skin.use(name) end
  morf.ipc.clicks = function() return clicks end
  morf.ipc.built = function() return table.concat(built, ",") end
  morf.ipc.forget = function() for i = #built, 1, -1 do built[i] = nil end end
  morf.ipc.controls = function() return native.count() end
  morf.ipc.destroy = function() ui.destroy(other, true) end
]]

local function load() test.load { source = HOST } test.settle(200) end

local function count(id)
  local n = 0
  for _, node in ipairs(test.nodes()) do
    if id == nil or node.id == id then n = n + 1 end
  end
  return n
end

test.it("draws a bare Control with its skin and sizes it from its slots", function()
  load()
  test.truthy(test.get("bg-base").visible)
  local control, content = test.get("the-control"), test.get("content-base")
  -- Implicit size: the content with 8 px of padding all round.
  test.near(control.width, content.width + 16, 1)
  test.near(control.height, content.height + 16, 1)
  test.click("the-control") test.settle(50)
  test.eq(test.ipc("clicks"), 1)
end)

test.it("rebuilds every slot in the theme switched to", function()
  load()
  local before = count()
  test.ipc("use", "square") test.settle(50)
  test.truthy(test.get("bg-square").visible)
  test.truthy(test.get("content-base").visible, "the content was not rebuilt")
  test.falsy(test.find { id = "bg-base" }, "the replaced background was left behind")
  test.eq(count(), before, "a theme switch leaked or lost nodes")
  test.ipc("use", "bare") test.settle(50)
  test.truthy(test.get("bg-base").visible)
  test.ipc("use", "base") test.settle(50)
  test.eq(count(), before)
end)

test.it("draws a widget by its alias, the archetype's slot table filling what it leaves", function()
  load()
  test.ipc("use", "aliased") test.settle(50)
  test.truthy(test.get("bg-card").visible)
  test.eq(count("bg-archetype"), 1)
  test.eq(count("content-archetype"), 2)
end)

test.it("makes a whole drawing once, for the widgets it draws", function()
  load()
  test.ipc("forget")
  test.ipc("use", "whole") test.settle(50)
  local built = {}
  for name in test.ipc("built"):gmatch("[^,]+") do built[#built + 1] = name end
  table.sort(built)
  test.eq(table.concat(built, ","), "card,whole")
end)

test.it("lets go of a control's behaviour when its node goes", function()
  load()
  test.eq(test.ipc("controls"), 2)
  test.ipc("destroy") test.settle(50)
  test.eq(test.ipc("controls"), 1)
  test.eq(#test.logs("error"), 0)
end)
