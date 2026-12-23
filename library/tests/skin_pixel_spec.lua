-- The pixel skin: every slot builds and every motion verb moves something;
-- text is set in Geist and what is large in Geist Pixel on whole pixels;
-- nothing it draws casts a shadow or a shade; its text reads on its plates,
-- and its window chrome squares off on a tiled edge.
--
--     MORF_SPEC_FILTER=skin_pixel cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local check = require("lib.kit.check")
  local contract = require("lib.kit.contract")
  local skin = require("lib.kit.skin")
  local kit = packages.make("pixel", { variant = "dark" })
  package.loaded.kit = kit
  local motion = kit.motion
  local root = ui.Item { width = 400, height = 300 }
  -- Every field and every shape made from here on, in order.
  local made, kinds = {}, {}
  for _, name in ipairs { "Sdf", "SdfShape" } do
    local real = ui[name]
    ui[name] = function(props)
      local node = real(props)
      made[#made + 1], kinds[#made + 1] = node, name
      return node
    end
  end
  local function first(from, kind, test_)
    for i = from + 1, #made do
      if kinds[i] == kind and test_(made[i]) then return made[i] end
    end
  end
  local red = function() return morf.color("#ff3040") end
  local clear = function() return morf.color("#ff304000") end
  local t = morf.state { down = false, hovered = false, visual_focus = false, enabled = true, width = 120,
    height = 34, press_x = 61, press_y = 17, pointer_x = 61, pointer_y = 17, open = false, expanded = false,
    revealed = false }
  morf.ipc.set = function(key, value) t[key] = value return true end

  morf.ipc.check = function()
    local out = {}
    for _, p in ipairs(check.kit(kit)) do out[#out + 1] = p end
    for _, p in ipairs(check.slots(kit)) do out[#out + 1] = p end
    local shell = check.shell(kit)
    for _, p in ipairs(shell) do out[#out + 1] = p end
    for _, p in ipairs(check.verbs(kit)) do out[#out + 1] = p end
    return table.concat(out, "; ")
  end

  morf.ipc.chrome = function()
    local live = { left = 8, top = 8, right = 8, bottom = 8, width = 300, height = 200, corners = { 12, 12, 12, 12 },
      activated = true }
    local missing = {}
    for _, slot in ipairs(contract.windows.chrome.slots) do
      local spec = slot == "title_button" and { name = "maximize" } or (slot == "resize_edge" and { edge = "top" } or {})
      local node = skin.build("window", "Window", { slot }, live, spec, nil, root)[slot]
      if node == nil then missing[#missing + 1] = slot else ui.reparent(node, root) end
    end
    return table.concat(missing, ",")
  end

  -- Each verb built once, as a drawing would call it.
  local VERBS = {
    travel = function()
      local node = ui.Rect { width = 10, height = 10, color = "#ffffff" }
      ui.reparent(node, root)
      motion.travel(node, { 0, 0, 10, 10 }, { 80, 40, 20, 20 })
      return node
    end,
    body = function() return motion.body { at = function() return { 0, 0, 40, 20 } end, color = red } end,
    hover = function() return motion.hover { color = red, at = function() return { 0, 0, 40, 20 }, 1 end } end,
    press = function() return motion.press(t, 4, red, clear) end,
    feedback = function() return motion.feedback(t, { ink = red }) end,
    focus = function()
      local disc = ui.SdfShape { shape = "circle" }
      local node = ui.Sdf { width = 120, height = 34, fill_color = red, disc }
      motion.focus(node, disc, { on = function() return t.visual_focus end, x = function() return 10 end,
        size = function() return 120, 34 end })
      return node
    end,
    appear = function() return ui.Item {} , motion.appear("popover", { placement = "bottom" }, { open = true }) end,
    reveal = function()
      local node = ui.Item { width = 120, height = 80 }
      ui.reparent(node, root)
      motion.reveal(t, node, {})
      return node
    end,
    swap = function()
      return motion.swap({ current = 1 }, { width = 200, height = 100 }, {})
    end,
    morph = function() return motion.morph { text = function() return tostring(t.width) end } end,
    text_morph = function() return motion.text_morph { text = function() return tostring(t.height) end } end,
    busy = function() return motion.busy(16, red, {}) end,
    busy_bar = function() return motion.busy_bar(200, 4, red) end,
    change_skin = function() return motion.change_skin(root, { x = 10, y = 10 }) end,
    dismiss = function()
      local node = ui.Rect { width = 40, height = 40, color = "#ffffff" }
      ui.reparent(node, root)
      motion.dismiss(node, { axis = "x", offset = 30, progress = 0.5 })
      return node
    end,
    overscroll = function()
      local view = ui.Flickable { width = 100, height = 100 }
      ui.reparent(view, root)
      motion.overscroll(view, { property = "content_y", offset = 20, rest = 0 })
      return view
    end,
    arrive = function()
      local node = ui.Rect { width = 40, height = 40, color = "#ffffff" }
      ui.reparent(node, root)
      motion.arrive({ { node = node, hidden = { opacity = 0, y = 20 }, rest = { opacity = 1, y = 0 } } },
        { progress = 0.5 })
      return node
    end,
    drag = function()
      local node = ui.Item { width = 40, height = 40 }
      ui.reparent(node, root)
      motion.drag(node, { progress = 1, x = 9, release = {} })
      return node
    end,
    page = function()
      local a, b = ui.Item { width = 200, height = 100 }, ui.Item { width = 200, height = 100 }
      ui.reparent(a, root)
      ui.reparent(b, root)
      motion.page({ from = a, to = b }, { progress = 0, direction = 1 })
      motion.page({ from = a, to = b }, { progress = 1, direction = 1, release = {} })
      return b
    end,
    notify = function()
      local node = ui.Item { width = 120, height = 60 }
      ui.reparent(node, root)
      motion.notify(node, { progress = 0 })
      motion.notify(node, { progress = 1, release = {} })
      return node
    end,
    unlock = function()
      local node = ui.Item { width = 120, height = 60 }
      ui.reparent(node, root)
      motion.unlock(node, { progress = 1, release = {} })
      return node
    end,
    workspace = function()
      local node = ui.Item { width = 24, height = 24 }
      ui.reparent(node, root)
      motion.workspace(node, { progress = 0 })
      motion.workspace(node, { progress = 1, release = {} })
      return node
    end,
  }
  morf.ipc.verb = function(name)
    local from = #made
    local ok, node, extra = pcall(VERBS[name])
    if not ok then return "error: " .. tostring(node) end
    if type(node) == "userdata" then pcall(ui.reparent, node, root) end
    if node == nil and extra == nil then return "nothing" end
    return ("%d"):format(#made - from)
  end

  -- What the skin makes of text asked for at `size`: its size, first
  -- family, edge and weight.
  local fit = kit.theme.extra.fit_text
  morf.ipc.face = function(size, weight, bound)
    local p = fit { text = "x", font_size = bound and function() return size end or size, font_weight = weight }
    local function get(v) if type(v) == "function" then return v() end return v end
    return get(p.font_size), (get(p.font_family) or "Geist"):match("^[^,]+"), get(p.edge) or "smooth", get(p.font_weight)
  end
  morf.ipc.own_face = function() return fit { text = "x", font_family = "Inter", font_size = 13 }.edge end


  -- The fields drawn so far that cast a shadow or carry a shade.
  morf.ipc.shades = function()
    local w, out = require("lib.kit.widgets"), {}
    local from = #made
    for _, node in ipairs {
      w.button { label = "Save", width = 120, height = 34 }, w.switch { checked = true },
      w.check_button { label = "Quietly", checked = true, height = 24 }, w.scale { value = 40, width = 200, height = 32 },
      w.toggle_button { label = "Bold", checked = true, width = 80, height = 34 },
      w.spin_button { value = 4, width = 140, height = 34 },
    } do ui.reparent(node, root) end
    for i = from + 1, #made do
      local node = made[i]
      local ok, blur, y = pcall(function() return node.shadow_blur, node.shadow_offset_y end)
      if kinds[i] == "Sdf" and ok and ((blur or 0) > 0 or (y or 0) ~= 0) then
        local c = node.shadow_color
        if c and (c.a or 0) > 0 then out[#out + 1] = tostring(i) end
      end
    end
    return #made - from, table.concat(out, ",")
  end

  -- The text roles on the plates the skin draws them on, each as a WCAG
  -- ratio, below 4.5:1 listed.
  morf.ipc.contrast = function(variant)
    local k = packages.make("pixel", { variant = variant, use = false })
    local p = k.theme.P()
    local PAIRS = { { "ink", "surface_side" }, { "ink", "card_bg" }, { "ink", "popover_bg" },
      { "ink", "headerbar_bg" }, { "ink", "window_bg" }, { "accent_text", "accent_soft" },
      { "accent_text", "surface_side" }, { "accent_ink", "accent_fill" }, { "ink", "sidebar_bg" } }
    local low, n = {}, 0
    for _, pair in ipairs(PAIRS) do
      local fg, bg = p[pair[1]], p[pair[2]]
      if fg and bg then
        n = n + 1
        if (bg.a or 1) < 1 then bg = p.window_bg:mix(bg:alpha(1), bg.a, "srgb") end
        local ratio = fg:contrast(bg)
        if ratio < 4.5 then low[#low + 1] = ("%s on %s %.2f"):format(pair[1], pair[2], ratio) end
      end
    end
    return n, table.concat(low, "; ")
  end
]==]

local function load()
  test.load { source = HOST, size = { 400, 300 } }
  test.settle(50)
end

test.it("builds every slot it owns and passes the kit, slot, shell and verb checks", function()
  load()
  test.eq(test.ipc("check"), "")
  test.eq(test.ipc("chrome"), "")
  test.eq(#test.logs("error"), 0)
end)

test.it("moves something through every verb", function()
  load()
  for _, name in ipairs { "travel", "body", "hover", "press", "focus", "appear", "reveal", "swap",
    "morph", "text_morph", "busy", "busy_bar", "change_skin", "dismiss", "overscroll", "arrive", "drag", "page",
    "notify", "unlock", "workspace" } do
    local out = test.ipc("verb", name)
    test.falsy(tostring(out):find("error"), name .. ": " .. tostring(out))
    test.truthy(out ~= "nothing", name .. " built nothing")
  end
  test.ipc("set", "hovered", true)
  test.ipc("set", "visual_focus", true)
  test.ipc("set", "down", true)
  test.ipc("set", "open", true)
  test.frames()
  test.advance(400)
  test.truthy(test.frames().motion_turns > 0, "no verb moved")
  test.eq(#test.logs("error"), 0)
end)

test.it("sets what is read in Geist and what is large in whole Geist Pixel", function()
  load()
  local pixel = 1000 / 38
  for _, case in ipairs { { 11, 11, "Geist", "smooth" }, { 14, 14, "Geist", "smooth" }, { 18, 18, "Geist", "smooth" },
    { 26, pixel, "Geist Pixel", "hard" }, { 30, pixel, "Geist Pixel", "hard" },
    { 60, 2 * pixel, "Geist Pixel", "hard" }, { 100, 4 * pixel, "Geist Pixel", "hard" } } do
    for _, bound in ipairs { false, true } do
      local size, family, edge = test.ipc("face", case[1], 400, bound)
      if type(edge) == "function" then edge = edge() end
      test.truthy(math.abs(size - case[2]) < 1e-3, ("%g px asked, %g given"):format(case[1], size))
      if case[4] == "hard" or bound then test.eq({ family, edge }, { case[3], case[4] }, case[1] .. " px") end
    end
  end
  test.eq(select(4, test.ipc("face", 14, 700)), 700, "Geist keeps its weight")
  test.eq(select(4, test.ipc("face", 40, 700)), 400, "Geist Pixel has one")
  test.eq(test.ipc("own_face"), nil, "a family of the application's own is left alone")
end)

test.it("draws its controls with no shadow and no shade", function()
  load()
  local n, wrong = test.ipc("shades")
  test.truthy(n > 5, n .. " fields")
  test.eq(wrong, "")
end)

test.it("writes its text roles on its plates at 4.5:1 or more", function()
  load()
  for _, variant in ipairs { "light", "dark", "high_contrast" } do
    local n, low = test.ipc("contrast", variant)
    test.truthy(n >= 8, variant .. " has " .. tostring(n) .. " pairs")
    test.eq(low, "", variant)
  end
end)

local WINDOW = [==[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skin_package").make("pixel", {})
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local app = require("lib.kit.app")
  ui.Item { width = 10, height = 10 }
  local win
  win = app.window { title = "chrome", width = 600, height = 400,
    build = function(view)
      return ui.Item { width = function() return view.width end, height = function() return view.height end,
        (w.header_bar { id = "hb", window = view, title = "Chrome", width = function() return view.width end }) }
    end }
  morf.ipc.corners = function() return table.unpack(app.corners(win)) end
]==]

test.it("rounds its window's corners, square on a tiled edge, and hides what cannot be done", function()
  test.load { source = WINDOW, size = { 1280, 800 } }
  test.settle(100)
  test.eq({ test.ipc("corners") }, { 9, 9, 9, 9 })
  test.window_state("chrome", { tiled_left = true })
  test.settle(100)
  test.eq({ test.ipc("corners") }, { 0, 9, 9, 0 })
  test.truthy(test.get("hb-maximize").visible)
  test.wm_capabilities { maximize = false }
  test.settle(100)
  test.falsy(test.get("hb-maximize").visible)
  test.truthy(test.get("hb-close").visible)
  test.eq(#test.logs("error"), 0)
end)

local FRONT = [==[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skin_package").make("pixel", {})
  package.loaded.kit = kit
  local fx = require("skins.pixel.fx")
  local box = ui.Rect { width = 200, height = 100, color = "#ffffff" }
  local front = fx.dissolve(box, { turn = fx.WAY.right, cell = 4, ink = function() return "#00ff00" end })
  local ended = 0
  morf.ipc.play = function(open, delay) front.play(open, function() ended = ended + 1 end, delay) end
  morf.ipc.finish = function() front.finish() end
  morf.ipc.state = function()
    local parts = fx.parts[box]
    local masked = type(box.mask) == "userdata"
    return { masked = masked, at = parts and masked and parts.cut.at or -1, ended = ended }
  end
  morf.ipc.resize = function(w) box.width = w end
  return ui.Item { width = 400, height = 200, box }
]==]
local function front()
  test.load { source = FRONT, size = { 400, 200 } }
  test.settle(100)
end

test.it("dissolves a node in and leaves it whole", function()
  front()
  test.ipc("play", true)
  test.advance(16)
  test.truthy(test.ipc("state").masked, "hidden from the first frame")
  test.advance(120)
  local first = test.ipc("state").at
  test.truthy(first > 0, "the front runs")
  test.advance(60)
  test.truthy(test.ipc("state").at > first, "and goes on")
  test.settle(800)
  local s = test.ipc("state")
  test.eq({ s.masked, s.ended }, { false, 1 })
end)

test.it("turns back from where the front stands, and lands when told", function()
  front()
  test.ipc("play", true)
  test.advance(120)
  local at = test.ipc("state").at
  test.ipc("play", false)
  test.advance(32)
  local back = test.ipc("state").at
  test.truthy(back > 0 and back <= at, ("from %s to %s"):format(at, back))
  test.ipc("finish")
  test.eq(test.ipc("state").masked, false)
end)

test.it("goes on from its share of the way when the node has grown", function()
  front()
  test.ipc("play", true)
  test.advance(120)
  local at = test.ipc("state").at
  test.truthy(at > 0)
  test.ipc("resize", 300)
  test.advance(16)
  test.ipc("play", true)
  test.advance(16)
  test.truthy(test.ipc("state").at >= at, "the front went back")
end)
