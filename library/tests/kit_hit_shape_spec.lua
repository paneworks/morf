-- Controls hit by their shape (docs/UI.md, "Hit by a shape"): a kit
-- control drawn as a surface takes a press on its plate and lets one on a
-- corner its tokens cut go past, in tsugumori's chamfers and pixel's
-- steps, and on a plate made a hexagon; `hit = "box"` keeps the box.
--
--     MORF_SPEC_FILTER=kit_hit_shape_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("skins.base.kit").make { variant = "light", name = "hit_spec_TOKENS",
    tokens = require("skins.TOKENS.tokens") }
  local w = require("lib.kit.widgets")
  local clicks = {}
  local function counted(id) return function() clicks[id] = (clicks[id] or 0) + 1 end end
  local root = ui.Item { width = 400, height = 200 }
  local cut = w.button { id = "cut", x = 20, y = 20, width = 120, height = 40, label = "Cut",
    on_clicked = counted("cut") }
  local boxed = w.button { id = "boxed", x = 160, y = 20, width = 120, height = 40, label = "Boxed", hit = "box",
    on_clicked = counted("boxed") }
  local hex = w.button { id = "hex", x = 20, y = 100, width = 80, height = 80, label = "",
    on_clicked = counted("hex") }
  for _, node in ipairs { cut, boxed, hex } do ui.reparent(node, root) end
  kit.draw.surface_of(hex).layers.plate.shape = "hexagon"
  morf.ipc.clicks = function(id) local n = clicks[id] or 0 clicks[id] = 0 return n end
  morf.ipc.corner = function() return kit.draw.corner("small").kind end
]]

local function load(tokens)
  test.load { source = HOST:gsub("TOKENS", tokens), size = { 400, 200 } }
  test.settle(100)
end

local function click(x, y)
  test.click(x, y)
  test.settle(50)
end

for tokens, kind in pairs { tsugumori = "chamfer", pixel = "steps" } do
  test.it("lets a press on a " .. kind .. " corner of " .. tokens .. "'s plates go past", function()
    load(tokens)
    test.eq(test.ipc("corner"), kind, "the tokens' corner")
    click(20.5, 20.5)
    click(139.5, 59.5)
    test.eq(test.ipc("clicks", "cut"), 0, "presses on the cut corners")
    click(23, 21)
    test.eq(test.ipc("clicks", "cut"), 1, "a press past the cut, in the corner")
    click(80, 40)
    test.eq(test.ipc("clicks", "cut"), 1, "a press in the middle")
  end)

  test.it("keeps the box of a control that asks for it in " .. tokens .. "'s tokens", function()
    load(tokens)
    click(160.5, 20.5)
    test.eq(test.ipc("clicks", "boxed"), 1, "a press on its corner")
  end)

  test.it("lets a press off a hexagonal plate go past in " .. tokens .. "'s tokens", function()
    load(tokens)
    click(24, 104)
    click(96, 176)
    test.eq(test.ipc("clicks", "hex"), 0, "presses on the box off the hexagon")
    click(60, 140)
    test.eq(test.ipc("clicks", "hex"), 1, "a press in the middle")
  end)
end
