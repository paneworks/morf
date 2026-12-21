-- The pixel skin (halo's Pixel): every slot it owns builds, every motion
-- verb moves something, the press dithers its blocks in while the edge
-- grid coarsens in held steps, the hover's specks follow the pointer and
-- dither in, reduced motion lands at once, its text reads on its plates,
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
    local live = { left = 8, top = 8, right = 8, bottom = 8, width = 300, height = 200, corners = { 6, 6, 6, 6 },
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

  -- The press's field: its edge grid, and its blocks' cell and gap.
  local press_from
  morf.ipc.press_build = function()
    press_from = #made
    ui.reparent(motion.press(t, 4, red, clear), root)
    return true
  end
  morf.ipc.press_field = function()
    local field = first(press_from, "Sdf", function(n) return n.edge == "grid" end)
    local blocks = first(press_from, "SdfShape", function(n) return n.operation == "intersect" and n.repeat_cell > 0 end)
    if not field or not blocks then return nil end
    return field.edge_grid, blocks.repeat_cell, blocks.repeat_gap, field.visible
  end

  -- A card a notification hops in, and something held lifting onto its
  -- shadow: the shadow's place and its blocks' gap.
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
    local box = first(lift_from, "SdfShape", function(n) return n.operation ~= "intersect" end)
    local blocks = first(lift_from, "SdfShape", function(n) return n.operation == "intersect" end)
    return box.x, blocks.repeat_gap
  end

  -- The hover's specks: their grid's gap, the lens's place, the field's
  -- opacity.
  local hover_from
  morf.ipc.hover_build = function()
    hover_from = #made
    ui.reparent(motion.feedback(t, { ink = red, press = false }), root)
    return true
  end
  morf.ipc.specks = function()
    local grid = first(hover_from, "SdfShape", function(n) return n.repeat_cell > 0 end)
    local lens = first(hover_from, "SdfShape", function(n) return n.operation == "intersect" end)
    local field = first(hover_from, "Sdf", function(n) return n.z == 29 end)
    return grid.repeat_gap, lens.x, lens.y, field.opacity, field.visible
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

test.it("hops a notification in on the grid in held steps and shows it in quarters", function()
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

test.it("lifts something held onto a hard shadow that steps out as its blocks close up", function()
  load()
  test.ipc("lift")
  local x0, gap0 = test.ipc("shadow")
  test.settle(400)
  local x1, gap1 = test.ipc("shadow")
  test.eq(x1 - x0, 4, "two grid steps out")
  test.truthy(gap0 > 0 and gap1 == 0, ("sparse to solid: %g to %g"):format(gap0, gap1))
end)

test.it("dithers the press's blocks in while its edge grid grows from 1 to 3 px in held steps", function()
  load()
  test.ipc("press_build")
  test.ipc("set", "down", true)
  test.advance(1)
  local grid, cell, gap, shown = test.ipc("press_field")
  test.truthy(shown)
  test.eq({ grid, cell, gap }, { 1, 1, 3 })
  local seen = {}
  for _ = 1, 12 do
    test.advance(20)
    grid, cell, gap = test.ipc("press_field")
    test.truthy(near((grid - 1) * 6, math.floor((grid - 1) * 6 + 0.5)), "grid " .. grid .. " between steps")
    seen[grid] = true
  end
  test.advance(100)
  test.eq({ test.ipc("press_field") }, { 3, 4, 0, true })
  local steps = 0
  for _ in pairs(seen) do steps = steps + 1 end
  test.truthy(steps >= 6, "only " .. steps .. " steps")
  test.ipc("set", "down", false)
  test.advance(300)
  test.falsy(select(4, test.ipc("press_field")))
end)

test.it("lights specks that dither in and follow the pointer while hovered", function()
  load()
  test.ipc("hover_build")
  test.ipc("set", "pointer_x", 31)
  test.ipc("set", "hovered", true)
  test.advance(1)
  local gap, x, _, _, shown = test.ipc("specks")
  test.truthy(shown)
  test.eq(gap, 14)
  test.eq(x, 32 - 12)
  test.advance(80)
  local mid = test.ipc("specks")
  test.truthy(mid < 14 and mid > 6, "gap " .. mid .. " mid-way")
  test.advance(200)
  test.eq(test.ipc("specks"), 6)
  test.ipc("set", "pointer_x", 77)
  test.advance(16)
  test.eq(select(2, test.ipc("specks")), 78 - 12)
  local opacities = {}
  for _ = 1, 8 do
    test.advance(225)
    opacities[select(4, test.ipc("specks"))] = true
  end
  test.truthy(opacities[0.84] or opacities[0.46], "the shimmer holds .84 and .46")
  test.ipc("set", "hovered", false)
  test.advance(16)
  test.falsy(select(5, test.ipc("specks")))
end)

test.it("lands the press and the hover at once with motion reduced", function()
  load()
  test.prefer("reduced_motion", true)
  test.settle(10)
  test.truthy(test.ipc("remake"))
  test.ipc("press_build")
  test.ipc("hover_build")
  test.ipc("set", "down", true)
  test.advance(16)
  test.eq({ test.ipc("press_field") }, { 3, 4, 0, true })
  test.ipc("set", "down", false)
  test.ipc("set", "hovered", true)
  test.advance(16)
  test.eq(test.ipc("specks"), 6)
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
  test.eq({ test.ipc("corners") }, { 6, 6, 6, 6 })
  test.window_state("chrome", { tiled_left = true })
  test.settle(100)
  test.eq({ test.ipc("corners") }, { 0, 6, 6, 0 })
  test.truthy(test.get("hb-maximize").visible)
  test.wm_capabilities { maximize = false }
  test.settle(100)
  test.falsy(test.get("hb-maximize").visible)
  test.truthy(test.get("hb-close").visible)
  test.eq(#test.logs("error"), 0)
end)
