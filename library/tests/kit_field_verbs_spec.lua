-- The field verbs (lib.kit.motion; skins.base.motion.field): `drag`,
-- `page`, `notify`, `unlock` and `workspace` posing a surface's layers
-- at once, carried over frames by a release, landing at once with motion
-- reduced and twice as fast at speed 2; and the kit calling each where
-- it is triggered -- a navigation view's push, a carousel's step, a card
-- added to a notification centre, an accepted password, a workspace
-- switch and a node dragged by gesture.drag.
--
--     MORF_SPEC_FILTER=kit_field_verbs_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local gesture = require("lib.kit.gesture")
  local default = require("lib.kit.skins.default")
  local kit = default.make { reduced_motion = false }
  local still = default.make { use = false, reduced_motion = true }
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local calls = {}
  for _, verb in ipairs { "drag", "page", "notify", "unlock", "workspace" } do
    local real = kit.motion[verb]
    kit.motion[verb] = function(...)
      calls[verb] = (calls[verb] or 0) + 1
      return real(...)
    end
  end

  local root = ui.Item { width = 900, height = 600 }
  local function card(id, x)
    local node = ui.Item { id = id, x = x, y = 0, width = 80, height = 40 }
    ui.reparent(kit.draw.surface { anchors = { fill = true }, size = "large", control = node, border = { width = 1 },
      fill = function() return kit.theme.P().card_bg end }, node)
    ui.reparent(node, root)
    return node
  end
  local cards = { a = card("a", 0), b = card("b", 100), c = card("c", 200) }
  morf.ipc.verb = function(which, name, progress, release, extra)
    local o = { progress = progress, release = release and gesture.release(0, 1, 0) or nil }
    for k, v in pairs(extra or {}) do o[k] = v end
    local verbs = which == "still" and still.motion or kit.motion
    if name == "page" then return verbs.page({ from = cards.a, to = cards.b }, o) end
    return verbs[name](cards.a, o)
  end
  morf.ipc.card = function(name)
    local node = cards[name or "a"]
    local h = kit.draw.surface_of(node)
    return node.translate_x, node.opacity, node.scale, h.layers.plate.radius, h.field.stroke_trim_end,
      h.layers.plate.noise_amplitude
  end
  morf.ipc.reset = function()
    for _, node in pairs(cards) do
      node.translate_x, node.translate_y, node.opacity, node.scale = 0, 0, 1, 1
    end
  end
  morf.ipc.speed = function(v) return morf.animation.speed(v) end
  morf.ipc.calls = function(verb) return calls[verb] or 0 end

  local nav_node, nav = w.navigation_view { id = "nav", x = 300, y = 0, width = 200, height = 150, current = "home",
    pages = { home = function() return ui.Item { width = 10, height = 10 } end,
      sound = function() return ui.Item { width = 10, height = 10 } end } }
  local car_node, car = w.carousel { id = "car", x = 300, y = 200, width = 200, height = 150,
    pages = { ui.Item { width = 10, height = 10 }, ui.Item { width = 10, height = 10 } } }
  local center_node, center = w.notification_center { id = "center", x = 0, y = 200 }
  local workspace = morf.signal("spec.workspace", 1)
  local ws_node = w.workspace_indicator { id = "ws", x = 600, y = 0, count = 4,
    current = function() return workspace:get() end }
  local lock_node, lock = w.lock_form { id = "lock", x = 600, y = 100 }
  local held = ui.MouseArea { id = "held", x = 600, y = 300, width = 60, height = 60 }
  local drops = 0
  local carried = gesture.drag(held, { on_drop = function() drops = drops + 1 end })
  held.on_pressed = function(x, y) carried.press(x, y) end
  held.on_dragged = function(x, y) carried.drag(x, y) end
  held.on_released = function() carried.release() end
  for _, node in ipairs { nav_node, car_node, center_node, ws_node, lock_node, held } do ui.reparent(node, root) end
  morf.ipc.push = function() nav.push("sound") end
  morf.ipc.next = function() car.next() end
  morf.ipc.add = function() return center.add { app = "Mail", summary = "New mail" } end
  morf.ipc.switch = function(i) workspace:set(i) end
  morf.ipc.accept = function()
    lock.ctl.send("submit", 2)
    lock.result(true)
    return lock.t.phase
  end
  morf.ipc.held = function() return held.translate_x, held.scale, drops end
]]

local function load()
  test.load { source = HOST, size = { 900, 600 } }
  test.settle(100)
end

test.it("notify brings a card in over frames, from its side to rest", function()
  load()
  local _, _, _, rest_radius = test.ipc("card")
  test.ipc("verb", "kit", "notify", 0)
  local x, opacity, scale, radius, trim = test.ipc("card")
  test.eq(x, 32)
  test.eq(opacity, 0)
  test.near(scale, 0.94, 1e-9)
  test.near(radius, rest_radius * 3, 1e-9)
  test.eq(trim, 0)
  test.ipc("verb", "kit", "notify", 1, true)
  test.advance(48)
  local moving, showing = test.ipc("card")
  test.truthy(moving > 0 and moving < 32, "on its way: " .. moving)
  test.truthy(showing > 0 and showing < 1, "fading in: " .. showing)
  test.settle(2000)
  x, opacity, scale, radius, trim = test.ipc("card")
  test.near(x, 0, 0.01)
  test.near(opacity, 1, 0.01)
  test.near(scale, 1, 0.01)
  test.near(radius, rest_radius, 0.01)
  test.near(trim, 1, 0.01)
end)

test.it("drag lifts and carries a card, and sets it down on release", function()
  load()
  test.ipc("verb", "kit", "drag", 1, false, { x = 30 })
  local x, _, scale, _, _, noise = test.ipc("card")
  test.eq(x, 30)
  test.near(scale, 1.04, 1e-9)
  test.near(noise, 1.5, 1e-9)
  test.ipc("verb", "kit", "drag", 0, true, { x = 0 })
  test.advance(48)
  local _, _, lowering = test.ipc("card")
  test.truthy(lowering > 1 and lowering < 1.04, "setting down: " .. lowering)
  test.settle(2000)
  x, _, scale, _, _, noise = test.ipc("card")
  test.near(x, 0, 0.01)
  test.near(scale, 1, 0.001)
  test.near(noise, 0, 0.01)
end)

test.it("unlock swells, fades and rounds out a card over frames", function()
  load()
  local _, _, _, rest_radius = test.ipc("card")
  test.ipc("verb", "kit", "unlock", 1, true)
  test.advance(48)
  local _, opacity = test.ipc("card")
  test.truthy(opacity > 0 and opacity < 1, "giving way: " .. opacity)
  test.settle(2000)
  local _, gone, scale, radius = test.ipc("card")
  test.near(gone, 0, 0.01)
  test.near(scale, 1.08, 0.01)
  test.near(radius, rest_radius + 24, 0.01)
end)

test.it("workspace shrinks the mark as it leaves and grows it back as it lands", function()
  load()
  test.ipc("verb", "kit", "workspace", 0)
  local _, _, scale = test.ipc("card")
  test.near(scale, 0.6, 1e-9)
  test.ipc("verb", "kit", "workspace", 1, true)
  test.advance(48)
  local _, _, growing = test.ipc("card")
  test.truthy(growing > 0.6 and growing < 1, "growing: " .. growing)
  test.settle(2000)
  _, _, scale = test.ipc("card")
  test.near(scale, 1, 0.01)
end)

test.it("page draws the coming page's outline in as it lands", function()
  load()
  test.ipc("verb", "kit", "page", 0)
  local _, _, _, _, trim = test.ipc("card", "b")
  test.eq(trim, 0)
  test.ipc("verb", "kit", "page", 1, true)
  test.advance(48)
  _, _, _, _, trim = test.ipc("card", "b")
  test.truthy(trim > 0 and trim < 1, "drawing in: " .. trim)
  test.settle(2000)
  _, _, _, _, trim = test.ipc("card", "b")
  test.near(trim, 1, 0.01)
end)

test.it("with motion reduced each verb's release lands at once", function()
  load()
  for _, verb in ipairs { "notify", "drag", "unlock", "workspace" } do
    test.ipc("reset")
    test.ipc("verb", "still", verb, 0)
    test.ipc("verb", "still", verb, 1, true)
    local x, opacity, scale = test.ipc("card")
    if verb == "notify" then test.eq(x, 0) test.eq(opacity, 1) end
    if verb == "drag" then test.near(scale, 1.04, 1e-9) end
    if verb == "unlock" then test.eq(opacity, 0) end
    if verb == "workspace" then test.eq(scale, 1) end
  end
  test.ipc("verb", "still", "page", 0)
  test.ipc("verb", "still", "page", 1, true)
  local _, _, _, _, trim = test.ipc("card", "b")
  test.eq(trim, 1)
end)

test.it("at speed 2 a release covers in half the time what it does at 1", function()
  load()
  test.ipc("verb", "kit", "notify", 0)
  test.ipc("verb", "kit", "notify", 1, true)
  test.advance(64)
  local at_one = test.ipc("card")
  test.ipc("speed", 2)
  test.ipc("verb", "kit", "notify", 0)
  test.ipc("verb", "kit", "notify", 1, true)
  test.advance(32)
  local at_two = test.ipc("card")
  test.near(at_two, at_one, 1.5)
  test.ipc("speed", 1)
end)

test.it("the kit runs each verb where it is triggered", function()
  load()
  test.ipc("push") test.settle(50)
  test.truthy(test.ipc("calls", "page") >= 2, "a push pages")
  local paged = test.ipc("calls", "page")
  test.ipc("next") test.settle(50)
  test.truthy(test.ipc("calls", "page") > paged, "a carousel's step pages")
  test.ipc("add") test.settle(50)
  test.eq(test.ipc("calls", "notify"), 2)
  test.ipc("switch", 3) test.settle(50)
  test.eq(test.ipc("calls", "workspace"), 2)
  test.eq(test.ipc("accept"), "accepted")
  test.settle(50)
  test.eq(test.ipc("calls", "unlock"), 1)
  test.drag({ 610, 310 }, { 680, 310 })
  test.settle(2000)
  test.truthy(test.ipc("calls", "drag") >= 3, "a drag lifts, carries and sets down")
  local x, scale, drops = test.ipc("held")
  test.near(x, 0, 0.01)
  test.near(scale, 1, 0.01)
  test.eq(drops, 1)
end)
