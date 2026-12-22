-- The live skin (lib.kit.live): the appearance's skin followed, controls
-- keeping their state across a switch, a refused skin leaving the current
-- one, each surface covered while it changes, and nothing left behind.
local test = morf.test

local ROOT = "/tmp/morf-live-spec-" .. tostring(morf.process_id)

local function write(path, text) assert(morf.fs.write(path, text, { parents = true })) end

morf.fs.remove(ROOT, { recursive = true })
write(ROOT .. "/skins/marked/skin.lua", [[return { api = 1, id = "marked", name = "Marked", draw = { "skins.marked.draw" } }]])
write(ROOT .. "/skins/marked/draw.lua", [[
  local ui = require("morf.ui")
  return function(S)
    S.Press = function(t, spec) return { background = ui.Rect { id = "marked-" .. tostring(spec.id), anchors = { fill = true },
      color = function() return t.checked and "#00ff00" or "#333333" end } } end
  end
]])

local HOST = [==[
  local ui = require("morf.ui")
  local w = require("lib.kit.widgets")
  local live = require("lib.kit.live")
  local appearance = require("lib.kit.appearance")
  local skin = require("lib.kit.skin")
  local tokens = require("lib.kit.tokens")
  live.start()
  local log = {}
  local function note(s) log[#log + 1] = s end
  local root = ui.Item { width = 600, height = 400,
    w.switch { id = "sw", x = 10, y = 10, on_toggled = function(on) note("switch:" .. tostring(on)) end },
    w.check_button { id = "r1", x = 10, y = 60, group = "g", checked = true, on_toggled = function(on) note("r1:" .. tostring(on)) end },
    w.check_button { id = "r2", x = 50, y = 60, group = "g", on_toggled = function(on) note("r2:" .. tostring(on)) end },
    w.scale { id = "sl", x = 10, y = 120, width = 200, height = 24, step = 0.1,
      on_moved = function(v) note(("moved:%.1f"):format(v)) end },
  }
  local field, input = w.entry { id = "en", x = 10, y = 200, width = 220, height = 34 }
  ui.reparent(field, root)
  local plate = ui.Rect { id = "plate", x = 300, y = 300, width = 40, height = 40, color = tokens.role("surface_side") }
  ui.reparent(plate, root)
  live.surface(root)
  morf.ipc.skin = function(id) appearance.override { skin = id } return skin.current(), live.refused() or "" end
  morf.ipc.look = function(field_name, value) appearance.override { [field_name] = value } end
  morf.ipc.log = function() local s = table.concat(log, ","); log = {}; return s end
  morf.ipc.text = function() return input.text end
  morf.ipc.package = function() return live.active().package.id end
  morf.ipc.ground = function() local c = tokens.role("surface") return tostring(type(c) == "function" and c() or c) end
  morf.ipc.plate = function()
    local c = tokens.role("surface_side")
    return tostring(plate.color), tostring(type(c) == "function" and c() or c)
  end
  morf.ipc.later = function() ui.reparent(w.button { id = "later", x = 300, y = 10, width = 80, height = 30, label = "Later" }, root) end
]==]

local function load(env)
  test.load { source = HOST, size = { 600, 400 }, runtime_path = { ROOT }, env = env }
  test.settle(200)
end

local function has(id)
  for _, node in ipairs(test.nodes()) do if node.id == id then return true end end
  return false
end

local function count()
  local n = 0
  for _ in ipairs(test.nodes()) do n = n + 1 end
  return n
end

test.it("starts in the appearance's skin and follows a switch", function()
  load()
  test.eq(test.ipc("package"), "adwaita")
  local current, refused = test.ipc("skin", "pixel")
  test.eq(current, "pixel")
  test.eq(refused, "")
  test.settle(1000)
  test.eq(test.ipc("package"), "pixel")
end)

test.it("keeps each control's state across a switch", function()
  load()
  test.click("sw") test.settle(30)
  test.click("r2") test.settle(30)
  local scale = test.get("sl")
  test.click(scale.x + scale.width * 0.3, scale.y + scale.height / 2) test.settle(30)
  local before = tonumber(test.ipc("log"):match("moved:([%d.]+)[^,]*$"))
  test.click("en") test.settle(30)
  test.type("abc") test.settle(30)
  test.ipc("log")
  test.ipc("skin", "marked")
  test.settle(1000)
  test.truthy(test.get("marked-sw"))
  test.eq(test.ipc("text"), "abc")
  test.click("sw") test.settle(30)
  test.eq(test.ipc("log"), "switch:false")
  test.click("r1") test.settle(30)
  test.eq(test.ipc("log"), "r1:true,r2:false")
  test.click("en") test.settle(30)
  test.key("Tab", { "shift" }) test.settle(30)
  test.key("Right") test.settle(30)
  test.eq(test.ipc("log"), ("moved:%.1f"):format(before + 0.1))
end)

test.it("draws a control built after a switch in the new skin", function()
  load()
  test.ipc("skin", "marked")
  test.settle(1000)
  test.ipc("later")
  test.settle(50)
  test.truthy(test.get("marked-later"))
end)

test.it("keeps the current skin when the new one is refused", function()
  load { MORF_SKIN = "pixel" }
  test.ipc("skin", "adwaita")
  test.settle(1000)
  local current, refused = test.ipc("skin", "nowhere")
  test.eq(current, "adwaita")
  test.eq(refused:find("nowhere", 1, true) ~= nil, true, refused)
  test.eq(test.ipc("package"), "adwaita")
end)

test.it("covers the surface while it changes, and takes the cover away", function()
  load { MORF_SKIN = "pixel" }
  test.ipc("skin", "adwaita")
  test.advance(100)
  test.eq(has("kit-change-skin"), true)
  test.advance(1000)
  test.eq(has("kit-change-skin"), false)
  test.ipc("look", "scheme", "dark")
  test.advance(100)
  test.eq(has("kit-change-skin"), true)
  test.advance(1000)
  test.eq(has("kit-change-skin"), false)
end)

test.it("covers a colour being dragged once, not at each step", function()
  load { MORF_SKIN = "pixel" }
  local covers = 0
  for step = 1, 8 do
    test.ipc("look", "seed", ("hsl(%d 65%% 50%%)"):format(step * 20))
    test.advance(40)
    local now = 0
    for _, node in ipairs(test.nodes()) do if node.id == "kit-change-skin" then now = now + 1 end end
    covers = math.max(covers, now)
  end
  test.eq(covers, 1)
  test.advance(1500)
  test.ipc("look", "seed", "#c0392b")
  test.advance(100)
  test.eq(has("kit-change-skin"), true)
end)

test.it("grows the base palette again from a new seed", function()
  load { MORF_SKIN = "base" }
  local before = test.ipc("ground")
  test.ipc("look", "seed", "#c0392b")
  test.settle(1000)
  test.eq(test.ipc("ground") ~= before, true)
end)

test.it("leaks no nodes over three switches", function()
  load { MORF_SKIN = "pixel" }
  test.ipc("skin", "adwaita")
  test.settle(1000)
  local first = count()
  for _, id in ipairs { "base", "adwaita", "base", "adwaita" } do
    test.ipc("skin", id)
    test.settle(1000)
  end
  test.eq(count(), first)
end)

test.it("switches a crowd of controls without running out", function()
  test.load { source = [=[
    local ui = require("morf.ui")
    local w = require("lib.kit.widgets")
    local live = require("lib.kit.live")
    local appearance = require("lib.kit.appearance")
    live.start()
    local root = ui.Item { width = 800, height = 600 }
    for i = 1, 300 do
      ui.reparent(w.switch { id = "crowd-" .. i, x = (i % 20) * 40, y = math.floor(i / 20) * 30 }, root)
    end
    live.surface(root)
    local done = 0
    live.on_switch(function() done = done + 1 end)
    morf.ipc.skin = function(id) appearance.override { skin = id } return true end
    morf.ipc.done = function() return done end
  ]=], size = { 800, 600 }, runtime_path = { ROOT } }
  test.settle(200)
  test.eq(test.ipc("skin", "marked"), true)
  test.settle(2000)
  test.eq(test.ipc("done"), 1)
  test.eq(has("marked-crowd-300"), true)
end)

test.it("keeps a button's child across switches", function()
  test.load { source = [=[
    local ui = require("morf.ui")
    local w = require("lib.kit.widgets")
    local live = require("lib.kit.live")
    local appearance = require("lib.kit.appearance")
    live.start()
    local root = ui.Item { width = 400, height = 300,
      w.toggle_button { id = "holder", width = 200, height = 120, variant = "flat",
        child = ui.Item { width = 200, height = 120, ui.Rect { id = "kept-child", width = 40, height = 40 } } } }
    live.surface(root)
    morf.ipc.skin = function(id) appearance.override { skin = id } return true end
  ]=], size = { 400, 300 }, runtime_path = { ROOT } }
  test.settle(200)
  for _, id in ipairs { "adwaita", "base", "adwaita" } do
    test.ipc("skin", id)
    test.settle(1000)
    test.eq(has("kept-child"), true, id)
  end
end)

test.it("gives a label the face of each skin switched to", function()
  write(ROOT .. "/skins/faced/skin.lua", [[return { api = 1, id = "faced", name = "Faced", tokens = "skins.faced.tokens" }]])
  write(ROOT .. "/skins/faced/tokens.lua", [[
    local M = setmetatable({}, { __index = require("skins.base.tokens") })
    M.type = { heading = { size = 23, weight = 300, family = "Faced Mono" } }
    return M
  ]])
  test.load { source = [=[
    local ui = require("morf.ui")
    local w = require("lib.kit.widgets")
    local live = require("lib.kit.live")
    local appearance = require("lib.kit.appearance")
    live.start()
    local label = w.label { id = "faced-label", text = "Faced", variant = "heading" }
    local fixed = w.label { id = "fixed-label", text = "Fixed", variant = "heading", font_size = 9 }
    live.surface(ui.Item { width = 300, height = 200, label, fixed })
    morf.ipc.skin = function(id) appearance.override { skin = id } return true end
    morf.ipc.face = function(which)
      local node = which == "fixed" and fixed or label
      return node.font_family .. "/" .. node.font_size .. "/" .. node.font_weight
    end
  ]=], size = { 300, 200 }, runtime_path = { ROOT } }
  test.settle(200)
  local before = test.ipc("face")
  test.ipc("skin", "faced")
  test.settle(1000)
  test.eq(test.ipc("face"), "Faced Mono/23.0/300.0")
  test.eq(test.ipc("face", "fixed"):match("/9%.0/") ~= nil, true)
  test.ipc("skin", "adwaita")
  test.settle(1000)
  test.eq(test.ipc("face"), before)
end)

test.it("moves a token binding to each skin switched to", function()
  load()
  test.settle(300)
  for _, id in ipairs { "pixel", "base", "adwaita" } do
    test.ipc("skin", id)
    test.settle(4000)
    local shown, role = test.ipc("plate")
    test.eq(shown, role, id)
  end
end)

test.it("blends every open surface in the skin switched to", function()
  test.load { source = [=[
    local ui = require("morf.ui")
    local live = require("lib.kit.live")
    local appearance = require("lib.kit.appearance")
    local root = ui.Item { width = 300, height = 200 }
    local win = morf.window.toplevel { root = ui.Item { width = 200, height = 100 }, title = "blend-win" }
    morf.window.layer { root = ui.Item { width = 100, height = 40 }, namespace = "blend-layer",
      anchors = { top = true }, width = 100, height = 40 }
    morf.window.popup { root = ui.Item { width = 80, height = 40 }, parent = win, width = 80, height = 40 }
    appearance.override { skin = "pixel" }
    live.start()
    live.surface(root)
    morf.ipc.skin = function(id) appearance.override { skin = id } return true end
  ]=], size = { 600, 400 }, runtime_path = { ROOT } }
  test.settle(200)
  local function blends()
    local out = {}
    for _, surface in ipairs(test.surfaces()) do out[#out + 1] = surface.kind .. "=" .. surface.blend end
    return table.concat(out, ",")
  end
  test.eq(blends(), "primary=srgb,toplevel=srgb,layer=srgb,popup=srgb")
  test.ipc("skin", "base")
  test.settle(1000)
  test.eq(blends(), "primary=linear,toplevel=linear,layer=linear,popup=linear")
  test.ipc("skin", "pixel")
  test.settle(1000)
  test.eq(blends(), "primary=srgb,toplevel=srgb,layer=srgb,popup=srgb")
end)

test.it("leaves no packages behind", function()
  morf.fs.remove(ROOT, { recursive = true })
  test.eq(morf.fs.exists(ROOT), false)
end)
