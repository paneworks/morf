-- The pixel skin: every slot it owns builds and every motion verb moves
-- something; text is set only at its faces' own sizes and drawn as their
-- bitmaps, icons stand on whole cells, what is drawn uses flat colours and
-- no blends; popups unfold and pages dissolve in held steps; reduced motion
-- lands at once, its text reads on its plates, and its window chrome
-- squares off on a tiled edge.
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
  morf.ipc.remake = function()
    kit = packages.make("pixel", { variant = "dark" })
    package.loaded.kit, motion = kit, kit.motion
    return kit.theme.reduced
  end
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
    local shell, coverage = check.shell(kit)
    for _, p in ipairs(shell) do out[#out + 1] = p end
    if coverage.own ~= coverage.slots then out[#out + 1] = ("own %d of %d"):format(coverage.own, coverage.slots) end
    for _, p in ipairs(check.verbs(kit)) do out[#out + 1] = p end
    return table.concat(out, "; ")
  end

  morf.ipc.chrome = function()
    local live = { left = 8, top = 8, right = 8, bottom = 8, width = 300, height = 200, corners = { 4, 4, 4, 4 },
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

  -- The press's tone, once made: how much of it shows.
  local press_from
  morf.ipc.press_build = function()
    press_from = #made
    ui.reparent(motion.press(t, 4, red, clear), root)
    return true
  end
  morf.ipc.press_tone = function()
    local field = first(press_from, "Sdf", function(n) return n.edge == "pixel" end)
    return field and field.opacity
  end

  -- What the skin makes of text asked for at `size`: its size, first
  -- family, edge and weight.
  local fit = kit.theme.extra.fit_text
  morf.ipc.face = function(size, weight, bound)
    local p = fit { text = "x", font_size = bound and function() return size end or size, font_weight = weight }
    local function get(v) if type(v) == "function" then return v() end return v end
    return get(p.font_size), get(p.font_family):match("^[^,]+"), p.edge, get(p.font_weight)
  end
  morf.ipc.own_face = function() return fit { text = "x", font_family = "Inter", font_size = 13 }.edge end

  -- The icons off their 24 px grid, and the names that lead to none.
  morf.ipc.icons = function()
    local paths, names, wrong = require("skins.pixel.icons.paths"), require("skins.pixel.icons.names"), {}
    local n = 0
    for name, d in pairs(paths) do
      n = n + 1
      for v in d:gmatch("-?[%d%.]+") do if tonumber(v) % 1 ~= 0 then wrong[#wrong + 1] = name break end end
    end
    for name, icon in pairs(names) do if not paths[icon] then wrong[#wrong + 1] = name end end
    return n, table.concat(wrong, ",")
  end
  morf.ipc.icon = function(size)
    local from = #made
    ui.reparent(kit.draw.icon("settings", size), root)
    local field = first(from, "Sdf", function() return true end)
    return field.width, field.edge, field.edge_grid
  end

  -- A node unfolding or dissolving: the shape its mask shows it through.
  local fx, running = require("skins.pixel.fx"), {}
  morf.ipc.play = function(kind, open)
    local r = running[kind]
    if not r then
      r = { node = ui.Item { x = 20, y = 20, width = 120, height = 80 } }
      ui.reparent(r.node, root)
      r.from = #made
      r.fx = fx[kind](r.node, { line = red })
      running[kind] = r
      return true
    end
    r.fx.play(open)
    return true
  end
  morf.ipc.mask = function(kind)
    local r = running[kind]
    local shape = first(r.from, "SdfShape", function() return true end)
    local ok, h, cell = pcall(function() return shape.height, shape.repeat_cell end)
    -- (Its shape goes with the mask.)
    return ok, ok and h or 0, ok and cell or 0
  end

  -- A card a notification hops in, and something held lifting onto its
  -- shadow: the shadow's place.
  local card, lift_from
  morf.ipc.notify = function()
    card = ui.Item { x = 100, y = 100, width = 120, height = 60 }
    ui.reparent(card, root)
    motion.notify(card, { progress = 0 })
    motion.notify(card, { progress = 1, release = {} })
  end
  morf.ipc.card = function() return card.translate_x, card.opacity end
  morf.ipc.lift = function()
    lift_from = #made
    local node = ui.Item { x = 100, y = 200, width = 60, height = 40 }
    ui.reparent(node, root)
    motion.drag(node, { progress = 0 })
    motion.drag(node, { progress = 1, release = {} })
  end
  morf.ipc.shadow = function()
    return first(lift_from, "SdfShape", function() return true end).x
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

local function near(a, b) return math.abs(a - b) < 1e-3 end

test.it("builds every slot it owns and passes the kit, slot, shell and verb checks", function()
  load()
  test.eq(test.ipc("check"), "")
  test.eq(test.ipc("chrome"), "")
  test.eq(#test.logs("error"), 0)
end)

test.it("moves something through every verb", function()
  load()
  for _, name in ipairs { "travel", "body", "hover", "press", "feedback", "focus", "appear", "reveal", "swap",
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

test.it("sets text only at its faces' own sizes, as bitmaps", function()
  load()
  for _, case in ipairs { { 11, 16, "Pixel Operator" }, { 14, 16, "Pixel Operator" }, { 18, 56 / 3, "Jersey 10" },
    { 21, 56 / 3, "Jersey 10" }, { 24, 27, "Jersey 15" }, { 40, 34, "Jersey 20" }, { 60, 54, "Jersey 15" },
    { 100, 102, "Jersey 20" } } do
    for _, bound in ipairs { false, true } do
      local size, family, edge = test.ipc("face", case[1], 400, bound)
      test.truthy(near(size, case[2]), ("%g px asked, %g given"):format(case[1], size))
      test.eq({ family, edge }, { case[3], "hard" })
    end
  end
  test.eq(select(4, test.ipc("face", 14, 700)), 700, "the caption face has a bold")
  test.eq(select(4, test.ipc("face", 18, 700)), 400, "the interface's has none")
  test.eq(test.ipc("own_face"), nil, "a family of the application's own is left alone")
end)

test.it("draws every icon on whole cells, at a multiple of its grid", function()
  load()
  local n, wrong = test.ipc("icons")
  test.truthy(n > 250, n .. " icons")
  test.eq(wrong, "")
  for _, case in ipairs { { 12, 24 }, { 16, 24 }, { 24, 24 }, { 32, 24 }, { 48, 48 }, { 96, 96 }, { 120, 120 } } do
    test.eq({ test.ipc("icon", case[1]) }, { case[2], "pixel", 1 }, "at " .. case[1])
  end
end)

test.it("steps a notification in on the grid in four held steps", function()
  load()
  test.ipc("notify")
  local seen, last = {}, nil
  for _ = 1, 20 do
    test.advance(16)
    local x, opacity = test.ipc("card")
    test.eq(x % 2, 0, "on the grid: " .. x)
    test.eq((opacity * 4) % 1, 0, "in quarters: " .. opacity)
    if x ~= last then seen[#seen + 1] = x last = x end
  end
  test.settle(400)
  test.eq({ test.ipc("card") }, { 0, 1 })
  test.truthy(#seen <= 6, "held steps: " .. table.concat(seen, ","))
end)

test.it("lifts something held onto a hard shadow two cells out", function()
  load()
  test.ipc("lift")
  local x0 = test.ipc("shadow")
  test.settle(400)
  test.eq(test.ipc("shadow") - x0, 4)
end)

test.it("shows a press's tone while it is down", function()
  load()
  test.ipc("press_build")
  test.eq(test.ipc("press_tone"), nil, "made at the first press")
  test.ipc("set", "down", true)
  test.settle(200)
  test.eq(test.ipc("press_tone"), 1)
  test.ipc("set", "down", false)
  test.settle(200)
  test.eq(test.ipc("press_tone"), 0)
end)

test.it("unfolds and dissolves in held steps, and wears no mask after", function()
  load()
  for kind, at in pairs { unfold = 2, dissolve = 3 } do
    test.ipc("play", kind)
    test.settle(30)
    test.ipc("play", kind, true)
    local seen, count = {}, 0
    for _ = 1, 24 do
      test.advance(10)
      local values = { test.ipc("mask", kind) }
      local v = math.floor(values[at] + 0.5)
      if values[1] and not seen[v] then
        seen[v], count = true, count + 1
        -- (An unfolding mask is rounded to cells as it is drawn.)
        test.truthy(kind == "unfold" or math.abs(values[at] - v) < 0.02, "blocks of " .. values[at] .. " px")
      end
    end
    test.truthy(count >= 3 and count <= 7, kind .. " in " .. count .. " steps")
    test.settle(300)
    test.falsy(test.ipc("mask", kind), kind .. " left its mask on")
  end
end)

test.it("lands a press at once with motion reduced", function()
  load()
  test.prefer("reduced_motion", true)
  test.settle(10)
  test.truthy(test.ipc("remake"))
  test.ipc("press_build")
  test.ipc("set", "down", true)
  test.advance(16)
  test.eq(test.ipc("press_tone"), 1)
  test.ipc("set", "down", false)
  test.prefer("reduced_motion", false)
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

test.it("cuts its window's corners in steps, square on a tiled edge, and hides what cannot be done", function()
  test.load { source = WINDOW, size = { 1280, 800 } }
  test.settle(100)
  test.eq({ test.ipc("corners") }, { 4, 4, 4, 4 })
  test.window_state("chrome", { tiled_left = true })
  test.settle(100)
  test.eq({ test.ipc("corners") }, { 0, 4, 4, 0 })
  test.truthy(test.get("hb-maximize").visible)
  test.wm_capabilities { maximize = false }
  test.settle(100)
  test.falsy(test.get("hb-maximize").visible)
  test.truthy(test.get("hb-close").visible)
  test.eq(#test.logs("error"), 0)
end)

local FLAT = [==[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skin_package").make("pixel", { variant = "light" })
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  morf.surface.width, morf.surface.height = 240, 120
  return ui.Item { width = 240, height = 120,
    ui.Rect { anchors = { fill = true }, color = function() return kit.theme.P().window_bg end },
    (w.button { x = 11.4, y = 9.7, width = 120, height = 36, label = "Save as", icon = "save" }),
    (w.check_button { x = 11.4, y = 60.2, height = 24, checked = true, label = "Quietly" }),
    (w.switch { x = 160, y = 58.6, checked = true }) }
]==]

test.it("draws in flat colours, with nothing blended at an edge", function()
  test.load { source = FLAT, size = { 240, 120 } }
  test.settle(400)
  local frame = test.frame()
  if not frame then return end
  local colours, n = {}, 0
  for y = 0, frame.height - 1 do
    for x = 0, frame.width - 1 do
      local c = frame.pixel(x, y)
      if not colours[c] then colours[c], n = true, n + 1 end
    end
  end
  -- The page, the line, a face and its foot, the accent and its shade, and
  -- the knob's.
  test.truthy(n <= 9, n .. " colours")
end)

local LETTERS = [==[
  local ui = require("morf.ui")
  morf.surface.width, morf.surface.height = 900, 520
  local stack = { width = 900, height = 520, ui.Rect { anchors = { fill = true }, color = "#ffffff" } }
  local y = 0
  for _, face in ipairs { { "Pixel Operator", 16, 16 }, { "Jersey 10", 56 / 3, 20 }, { "Jersey 15", 27, 27 },
    { "Jersey 20", 34, 34 } } do
    for times = 1, 2 do
      stack[#stack + 1] = ui.Text { x = 4, y = y, text = "abcdefgkmsyz ABGRS 2589", color = "#000000", edge = "hard",
        font_family = face[1], font_size = face[2] * times, line_height = (face[3] * times) .. "px" }
      y = y + face[3] * times
    end
  end
  return ui.Item(stack)
]==]

test.it("keeps every pixel of its faces, at their size and at twice it", function()
  test.load { source = LETTERS, size = { 900, 520 } }
  test.settle(100)
  local frame = test.frame()
  if not frame then return end
  local top = 0
  for _, high in ipairs { 16, 20, 27, 34 } do
    local ink, off = 0, 0
    for y = 0, high - 1 do
      for x = 0, 340 do
        local small, large = frame.pixel(4 + x, top + y), frame.pixel(4 + 2 * x, top + high + 2 * y)
        if small == "#000000ff" then ink = ink + 1 end
        if small ~= large then off = off + 1 end
      end
    end
    test.truthy(ink > 250, ("%d pixels of ink at %d px"):format(ink, high))
    test.eq(off, 0, ("pixels of the %d px face"):format(high))
    top = top + 3 * high
  end
end)
