-- The adwaita skin (library/skins/adwaita): every slot it owns builds, the
-- window's chrome among them; each motion verb it brings moves and
-- settles, and lands at once with motion reduced; a press and a hover
-- change a button's colour alone, eased; its text reads on its grounds.
--
--     morf test --no-dbus library/tests/skin_adwaita_spec.lua

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local check = require("lib.kit.check")
  local contract = require("lib.kit.contract")
  local skin = require("lib.kit.skin")
  local root = ui.Item { width = 900, height = 600 }
  local kit, made = nil, {}
  local st = morf.state { down = false, expanded = false, open = false, on = false, n = 1, box = false }
  local function add(node) made[#made + 1] = node ui.reparent(node, root) return node end

  morf.ipc.use = function(variant, reduced)
    for _, node in ipairs(made) do ui.destroy(node, true) end
    made = {}
    st.down, st.expanded, st.open, st.on, st.n, st.box = false, false, false, false, 1, false
    kit = packages.make("adwaita", { variant = variant or "light", reduced_motion = reduced == true })
    package.loaded.kit = kit
    return skin.current()
  end

  -- What the kit leaves undrawn: its slots, its shell's, its widgets.
  morf.ipc.undrawn = function()
    local out = {}
    for _, w in ipairs(check.slots(kit)) do out[#out + 1] = w end
    local short, coverage = check.shell(kit)
    for _, p in ipairs(short) do out[#out + 1] = p end
    for _, w in ipairs(check.fallbacks(kit)) do out[#out + 1] = "default " .. w end
    return table.concat(out, "; "), coverage.drawn, coverage.slots, coverage.own
  end

  -- Each window chrome slot over a floating window's state; those built.
  morf.ipc.chrome = function()
    local t = { left = 20, top = 20, right = 20, bottom = 20, width = 300, height = 200, activated = true,
      corners = { 15, 15, 15, 15 } }
    local built = {}
    for _, slot in ipairs(contract.windows.chrome.slots) do
      local specs = slot == "title_button" and { { name = "minimize" }, { name = "maximize" }, { name = "close" } }
        or { { edge = "top" } }
      for _, spec in ipairs(specs) do
        local node = skin.build("window", "Window", { slot }, t, spec, nil, root)[slot]
        if node ~= nil then
          add(node)
          built[#built + 1] = slot .. (spec.name and ("." .. spec.name) or "")
        end
      end
    end
    return table.concat(built, ",")
  end

  -- Each verb set up still, and what sets it going; `probe` reads what moves.
  local SETUPS = {}
  function SETUPS.travel()
    local node = add(ui.Item { width = 10, height = 10 })
    return function() kit.motion.travel(node, { 0, 0, 10, 10 }, { 200, 0, 10, 10 }, 300) end,
      function() return node.x end
  end
  function SETUPS.body()
    local h = kit.motion.body { color = "#80808080", radius = 6 }
    add(h.node)
    h.place { 0, 0, 40, 20 }
    return function() h.go { 200, 0, 40, 20 } end, function() return h.track.x end
  end
  function SETUPS.hover()
    add(kit.motion.hover { radius = 6, color = "#00000020",
      at = function() if st.box then return { 0, 0, 100, 30 }, 1 end end })
    return function() st.box = true end
  end
  function SETUPS.press()
    add(ui.Item { width = 80, height = 34, kit.motion.press(st, function() return 9 end,
      function() return morf.color("#00000040") end, function() return morf.color("#00000010") end) })
    return function() st.down = true end
  end
  function SETUPS.focus()
    local disc = ui.SdfShape { shape = "circle", operation = "intersect" }
    local node = add(ui.Sdf { width = 80, height = 34, fill_color = "transparent",
      ui.SdfShape { shape = "box", anchors = { fill = true }, fill_color = "#3584e4" }, disc })
    kit.motion.focus(node, disc, { on = function() return st.on end, size = function() return 80, 34 end })
    return function() st.on = true end, function() return node.scale_x end
  end
  function SETUPS.appear()
    local m = kit.motion.appear("dialog", { height = 200 }, { open = function() return st.open end })
    local node = add(ui.Item { width = 100, height = 100, scale = m.scale, opacity = m.opacity,
      translate_y = m.translate_y, behavior = m.behavior })
    return function() st.open = true end, function() return node.scale end
  end
  function SETUPS.reveal()
    local node = add(ui.Item { width = 100, height = 60 })
    add(kit.motion.reveal(st, node, {}))
    return function() st.expanded = true end
  end
  function SETUPS.swap()
    local a = add(ui.Item { width = 200, height = 100 })
    local b = add(ui.Item { width = 200, height = 100 })
    local go = kit.motion.swap({ width = 200 }, { width = 200 }, { over = true })
    return function() go(a, b, 1) end, function() return b.translate_x end
  end
  function SETUPS.morph()
    add((kit.motion.morph { text = function() return tostring(st.n) end, width = 40 }))
    return function() st.n = 2 end
  end
  function SETUPS.text_morph()
    add(kit.motion.text_morph { text = function() return "Page " .. st.n end })
    return function() st.n = 2 end
  end
  function SETUPS.busy()
    local node
    return function() node = add(kit.motion.busy(32, morf.color("#000000"))) end
  end
  function SETUPS.busy_bar()
    local node, tracks = kit.motion.busy_bar(200, 6, "#3584e4")
    add(ui.Item { width = 200, height = 6, node })
    return function() if tracks then morf.animation.play { loops = "forever", { parallel = tracks } } end end
  end
  function SETUPS.change_skin()
    local view = add(ui.Item { width = 300, height = 200 })
    return function() kit.motion.change_skin(view, { width = 300, height = 200 }) end
  end
  function SETUPS.dismiss()
    local node = add(ui.Item { width = 100, height = 40 })
    return function() kit.motion.dismiss(node, { axis = "x", offset = 120, progress = 1, release = {} }) end,
      function() return node.translate_x end
  end
  function SETUPS.overscroll()
    local view = add(ui.Item { width = 100, height = 100, translate_y = 40 })
    return function() kit.motion.overscroll(view, { property = "translate_y", rest = 0, offset = 0, release = {} }) end,
      function() return view.translate_y end
  end
  function SETUPS.arrive()
    local node = add(ui.Item { width = 100, height = 40, translate_y = 100 })
    return function()
      kit.motion.arrive({ { node = node, hidden = { translate_y = 100 }, rest = { translate_y = 0 } } },
        { progress = 1, release = {} })
    end, function() return node.translate_y end
  end
  function SETUPS.drag()
    local node = add(ui.Item { width = 100, height = 40 })
    return function() kit.motion.drag(node, { progress = 1, x = 60, release = {} }) end,
      function() return node.translate_x end
  end
  function SETUPS.page()
    local a = add(ui.Item { width = 200, height = 100 })
    local b = add(ui.Item { width = 200, height = 100 })
    kit.motion.page({ from = a, to = b }, { progress = 0, direction = 1 })
    return function() kit.motion.page({ from = a, to = b }, { progress = 1, direction = 1, release = {} }) end
  end
  function SETUPS.notify()
    local node = add(ui.Item { width = 200, height = 60 })
    kit.motion.notify(node, { progress = 0 })
    return function() kit.motion.notify(node, { progress = 1, release = {} }) end,
      function() return node.translate_y end
  end
  function SETUPS.unlock()
    local node = add(ui.Item { width = 200, height = 60 })
    return function() kit.motion.unlock(node, { progress = 1, release = {} }) end, function() return node.opacity end
  end
  function SETUPS.workspace()
    local node = add(ui.Item { width = 24, height = 24 })
    kit.motion.workspace(node, { progress = 0 })
    return function() kit.motion.workspace(node, { progress = 1, release = {} }) end,
      function() return node.scale_x end
  end
  local go, probe
  morf.ipc.verb = function(name)
    go, probe = SETUPS[name]()
    return "ok"
  end
  morf.ipc.go = function() go() return probe and probe() end
  morf.ipc.probe = function() return probe and probe() end
  -- What the verbs adwaita keeps still give: nothing.
  local function none(...) return select("#", ...) == 0 or (...) == nil end
  morf.ipc.still = function()
    return none(kit.motion.feedback(st, {})), none(kit.motion.edge()), none(kit.motion.stretch(ui.Item {}))
  end

  -- A button, and its plate's colour now.
  local button
  morf.ipc.button = function()
    button = add(require("lib.kit.widgets").button { id = "btn", x = 100, y = 100, label = "Press" })
    return "ok"
  end
  morf.ipc.plate = function() return tostring(kit.draw.surface_of(button).layers.plate.fill_color) end

  -- Contrast: each text role on its ground, a button's label on its plate.
  morf.ipc.contrast = function()
    local P = kit.theme.P()
    local out = {}
    local function ratio(name, fg, bg)
      fg, bg = morf.color(fg), morf.color(bg)
      if (bg.a or 1) < 1 then bg = morf.color(P.window_bg):mix(bg:alpha(1), bg.a, "srgb") end
      if (fg.a or 1) < 1 then fg = bg:mix(fg:alpha(1), fg.a, "srgb") end
      local r = fg:contrast(bg)
      if r < 4.5 then out[#out + 1] = ("%s %.2f"):format(name, r) end
    end
    for _, g in ipairs { "window", "view", "headerbar", "sidebar", "secondary_sidebar", "card", "dialog", "popover" } do
      ratio(g .. "_fg on " .. g .. "_bg", P[g .. "_fg"], P[g .. "_bg"])
    end
    for _, s in ipairs { "accent", "destructive", "success", "warning", "error" } do
      ratio(s .. " on window_bg", P[s], P.window_bg)
    end
    for _, s in ipairs { "destructive", "warning", "error" } do ratio(s .. "_fg on " .. s .. "_bg", P[s .. "_fg"], P[s .. "_bg"]) end
    local fg = morf.color(P.window_fg)
    for _, a in ipairs { 0.1, 0.15, 0.3 } do ratio("label on plate " .. a, P.window_fg, P.window_bg:mix(fg, a, "srgb")) end
    ratio("destructive on its tint", P.destructive, P.window_bg:mix(morf.color(P.destructive), 0.15, "srgb"))
    return table.concat(out, "; ")
  end
]==]

local function load(variant, reduced)
  test.load { source = HOST, size = { 900, 600 } }
  test.eq(test.ipc("use", variant or "light", reduced == true), "adwaita")
  test.settle(500)
end

-- The verbs that move, those that run on until stopped.
local MOVING = { "travel", "body", "hover", "press", "focus", "appear", "reveal", "swap", "morph", "text_morph",
  "busy", "busy_bar", "change_skin", "dismiss", "overscroll", "arrive", "drag", "page", "notify", "unlock",
  "workspace" }
local ENDLESS = { busy = true, busy_bar = true }

test.it("draws every slot it owns, the window's chrome among them", function()
  for _, variant in ipairs { "light", "dark", "high_contrast" } do
    load(variant)
    local undrawn, drawn, slots, own = test.ipc("undrawn")
    test.eq(undrawn, "", variant)
    test.eq(drawn, slots, variant .. ": every shell slot drawn")
    test.truthy(own > 0, variant .. ": shell slots of its own")
    test.eq(test.ipc("chrome"), "shadow,frame,header_bar,title_button.minimize,title_button.maximize,"
      .. "title_button.close,resize_edge,dialog,popover,menu,tooltip,dropdown_list", variant)
    test.settle(300)
  end
end)

test.it("moves through every verb it brings, and settles", function()
  for _, name in ipairs(MOVING) do
    load()
    test.ipc("verb", name)
    test.settle(500)
    local before = test.ipc("probe")
    test.ipc("go")
    test.advance(48)
    local mid = test.ipc("probe")
    local took = test.settle(ENDLESS[name] and 600 or 4000)
    if ENDLESS[name] then
      test.truthy(took >= 600, name .. " runs on")
    else
      test.truthy(took >= 32 and took < 4000, name .. " took " .. took .. " ms")
    end
    if before ~= nil and mid ~= nil and name ~= "body" then
      test.truthy(mid ~= before and mid ~= test.ipc("probe"), name .. " passes between " .. tostring(before)
        .. " and " .. tostring(test.ipc("probe")) .. ", at " .. tostring(mid))
    end
  end
  test.eq({ test.ipc("still") }, { true, true, true })
end)

test.it("moves a selection's plate by fading it, not by travel", function()
  load()
  test.ipc("verb", "body")
  test.settle(300)
  test.eq(test.ipc("go"), 200)
end)

test.it("lands every verb at once with motion reduced", function()
  for _, name in ipairs(MOVING) do
    load("light", true)
    test.ipc("verb", name)
    test.settle(500)
    test.ipc("go")
    local took = test.settle(4000)
    test.truthy(took <= 32, name .. " took " .. took .. " ms")
  end
end)

test.it("eases a button's colour on hover and press, and nothing else", function()
  load()
  test.ipc("button")
  test.settle(300)
  local btn = test.get("btn")
  local box = { btn.x, btn.y, btn.width, btn.height }
  local rest = test.ipc("plate")
  test.move("btn")
  test.advance(48)
  local mid = test.ipc("plate")
  test.settle(1000)
  local hovered = test.ipc("plate")
  test.truthy(mid ~= rest and mid ~= hovered and hovered ~= rest, rest .. " > " .. mid .. " > " .. hovered)
  test.press("btn")
  test.advance(48)
  local layers = test.find_all(function(n) return n.element == "SdfShape" and n.opacity > 0 and n.opacity < 1 end)
  test.truthy(#layers > 0, "a pressed layer fading in")
  local now = test.get("btn")
  test.eq({ now.x, now.y, now.width, now.height }, box, "no shape motion")
  test.release("btn")
  test.settle(1000)
end)

test.it("eases nothing with motion reduced", function()
  load("light", true)
  test.ipc("button")
  test.settle(300)
  test.move("btn")
  test.advance(16)
  local first = test.ipc("plate")
  test.settle(1000)
  test.eq(test.ipc("plate"), first)
end)

test.it("keeps its text at 4.5:1 on every ground and plate", function()
  for _, variant in ipairs { "light", "dark", "high_contrast" } do
    load(variant)
    test.eq(test.ipc("contrast"), "", variant)
  end
end)
