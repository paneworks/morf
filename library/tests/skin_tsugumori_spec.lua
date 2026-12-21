-- The tsugumori skin (skins/tsugumori): it passes the skin check in every
-- variant with every shell slot its own and every window slot drawn, draws every gallery sample without
-- an error, brings every motion verb, and moves in held steps on its tokens: under
-- the pointer a control's brackets meet in its middle and travel out to
-- its corners, a press covers it from where it went down under a fading
-- flash, a popup boots in as its outline traces itself in; with motion
-- reduced each lands at once. Its text roles read at 4.5:1 on its plates.
-- A switch's block is its indicator, which crosses its trough.
--
--     MORF_SPEC_FILTER=skin_tsugumori_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local check = require("lib.kit.check")
  local motion = require("lib.kit.motion")
  local fx = require("skins.tsugumori.fx")
  morf.surface.height = 600
  local root = ui.Item { width = 800, height = 600 }
  local kit
  -- Installs `id` as an app's live kit does.
  local function use(id, reduced)
    kit = assert(packages.try(id, { variant = "dark", reduced_motion = reduced == true }))
    package.loaded.kit = kit
    return kit.package.id
  end
  morf.ipc.use = use

  morf.ipc.check = function()
    local problems, notes = check.skin("tsugumori")
    return table.concat(problems, "; "), table.concat(notes, "; "), table.concat(check.slots(kit), "; ")
  end
  morf.ipc.contrast = function(variant)
    local made = assert(packages.try("tsugumori", { variant = variant, use = false }))
    return table.concat(check.contrast(made), "; ")
  end

  -- A control's live state and the verbs' parts over it.
  local t = morf.state { hovered = false, down = false, width = 120, height = 34, press_x = 30, enabled = true }
  local made = {}
  morf.ipc.control = function()
    made.feedback = kit.motion.feedback(t, {})
    made.press = kit.motion.press(t, function() return 0 end, function() return morf.color("#336699") end,
      function() return morf.color("#202020") end)
    local box = ui.Item { x = 40, y = 40, width = 120, height = 34, made.feedback, made.press }
    ui.reparent(box, root)
    return fx.parts[made.feedback] ~= nil
  end
  morf.ipc.hover = function(on) t.hovered = on end
  morf.ipc.down = function(on) t.down = on end
  morf.ipc.corner = function(i)
    local corner = fx.parts[made.feedback].brackets.corners[i]
    return corner.translate_x, corner.translate_y, fx.parts[made.feedback].brackets.node.visible
  end
  morf.ipc.cover = function()
    local p = fx.parts[made.press]
    return p.cover and p.cover.x, p.cover and p.cover.width, p.flash and p.flash.opacity
  end

  -- A menu that boots in.
  local w = require("lib.kit.widgets")
  local menu, opener
  morf.ipc.menu = function()
    menu = w.popover_menu { id = "menu", width = 160, items = { { label = "Copy" }, { label = "Paste" } } }
    opener = w.button { id = "opener", x = 300, y = 20, width = 100, height = 30, label = "Menu" }
    ui.reparent(opener, root)
    menu.toggle(opener)
  end
  morf.ipc.boot = function()
    for _, p in pairs(fx.parts) do
      if p.trace then return p.trace.stroke_trim_end, p.shutter.height, p.trace.visible end
    end
  end

  -- Each verb called as a control would: what it fails with, by name.
  morf.ipc.verbs = function()
    local m, failed = kit.motion, {}
    local host = ui.Item { width = 200, height = 120 }
    ui.reparent(host, root)
    local node = ui.Item { width = 10, height = 10 }
    ui.reparent(node, host)
    local calls = {
      travel = function() return m.travel(node, { 0, 0, 10, 10 }, { 50, 60, 70, 80 }, 300) end,
      body = function() return m.body { color = "#336699" }.node end,
      hover = function() return m.hover { color = "#336699", at = function() return { 0, 0, 80, 30 }, 1 end } end,
      press = function() return m.press(t, function() return 0 end, function() return morf.color("#336699") end,
        function() return morf.color("#202020") end) end,
      feedback = function() return m.feedback(t, {}) end,
      focus = function()
        local disc = ui.Item {}
        m.focus(host, disc, { on = function() return true end, x = function() return 20 end,
          size = function() return 200, 40 end })
        return disc
      end,
      appear = function() return m.appear("popover", {}, { open = true }) end,
      pour = function() return m.pour(t, {}, { plain = ui.Item {}, radius = 0, color = "#202020",
        dress = function(p) return p end }) end,
      reveal = function() return m.reveal({ expanded = false }, host, { header = 20 }) end,
      edge = function() m.edge(host, { opening = true, width = 200, lead_left = true }) return true end,
      drawer = function() return m.drawer { node = node, property = "translate_x" } end,
      swap = function() return m.swap({ current = "a" }, { pages = { "a", "b" } }, {}) end,
      morph = function() return m.morph { text = function() return "42" end } end,
      text_morph = function() return m.text_morph { text = "Ready" } end,
      busy = function() return m.busy(24) end,
      busy_bar = function() return m.busy_bar(200, 4, "#336699") end,
      stretch = function() return true end,
      change_skin = function() return m.change_skin(host, { width = 200, height = 120 }) end,
      dismiss = function() m.dismiss(node, { offset = 10, progress = 0.5 }) return true end,
      overscroll = function() m.overscroll(node, { property = "y", rest = 0, offset = 8 }) return true end,
      arrive = function() m.arrive({ { node = node, hidden = { opacity = 0 }, rest = { opacity = 1 } } }, { progress = 1 })
        return true end,
      drag = function() m.drag(node, { progress = 1, x = 4, release = {} }) return true end,
      page = function()
        m.page({ from = host, to = node }, { progress = 0, direction = 1 })
        m.page({ from = host, to = node }, { progress = 1, direction = 1, release = {} })
        return true
      end,
      notify = function() m.notify(node, { progress = 0 }) m.notify(node, { progress = 1, release = {} }) return true end,
      unlock = function() m.unlock(node, { progress = 1, release = {} }) return true end,
      workspace = function()
        m.workspace(node, { progress = 0 })
        m.workspace(node, { progress = 1, release = {} })
        return true
      end,
    }
    for _, name in ipairs(motion.VERBS) do
      local call = calls[name]
      local ok, out = pcall(call or error)
      if not ok or out == nil then failed[#failed + 1] = name .. (ok and "" or (": " .. tostring(out))) end
    end
    return table.concat(failed, "; ")
  end
  morf.ipc.own_verbs = function()
    local own = require("skins.tsugumori.motion")
    local missing = {}
    for _, name in ipairs(motion.VERBS) do if type(own[name]) ~= "function" then missing[#missing + 1] = name end end
    return table.concat(missing, ",")
  end
  local node_travel
  morf.ipc.travel = function()
    node_travel = node_travel or ui.Item { width = 10, height = 10 }
    ui.reparent(node_travel, root)
    kit.motion.travel(node_travel, { 0, 0, 10, 10 }, { 80, 0, 10, 10 }, 400)
  end
  morf.ipc.travelled = function() return node_travel.x end

  -- A card a notification brings in, and the brackets locking onto it.
  local card, marks
  local brackets = fx.brackets
  morf.ipc.notify = function()
    card = ui.Item { x = 300, y = 300, width = 120, height = 60 }
    ui.reparent(card, root)
    fx.brackets = function(o) marks = brackets(o) return marks end
    kit.motion.notify(card, { progress = 0 })
    fx.brackets = brackets
    kit.motion.notify(card, { progress = 1, release = {} })
  end
  morf.ipc.card = function() return card.translate_x, card.opacity, marks ~= nil and marks.node.visible end

  -- Registration marks: brackets on a box's diagonal, inside its edge.
  local box, regs
  morf.ipc.registration = function()
    box = ui.Item { x = 40, y = 300, width = 100, height = 60 }
    ui.reparent(box, root)
    regs = fx.brackets { id = "regs", leg = 10, weight = 1, ink = "#336699", gap = -2, at = { 1, 4 }, opacity = 0.5 }
    ui.reparent(regs.node, box)
    morf.animation.play { { parallel = fx.travel(regs, function(i)
      return fx.OUTWARD[i][1] * 6, fx.OUTWARD[i][2] * 6 end, 100, 2) } }
    return #regs.at, regs.corners[2] == nil and regs.corners[3] == nil
  end
  morf.ipc.mark_at = function(i)
    local c = regs.corners[i]
    return c.layout_x - box.layout_x, c.layout_y - box.layout_y, c.translate_x, c.translate_y
  end

  -- Three pages a navigation hands from one swap to the next.
  local pages, swap = {}, nil
  morf.ipc.pages = function()
    for _, name in ipairs { "a", "b", "c" } do
      pages[name] = ui.Item { width = 200, height = 120 }
      ui.reparent(pages[name], root)
    end
    swap = kit.motion.swap({ current = "a" }, { pages = { "a", "b", "c" } }, {})
  end
  morf.ipc.swap = function(from, to) swap(pages[from], pages[to], 1) end
  morf.ipc.shown = function() return pages.a.visible, pages.b.visible, pages.c.visible end
]==]

local function load(reduced)
  test.load { source = HOST, size = { 800, 600 } }
  test.settle(50)
  test.eq(test.ipc("use", "tsugumori", reduced), "tsugumori")
  test.settle(50)
end

test.it("passes the skin check in every variant with every shell and window slot drawn", function()
  load()
  local problems, notes, undrawn = test.ipc("check")
  test.eq(problems, "")
  test.contains(notes, "shell coverage 70/70 slots, 70 its own")
  test.eq(undrawn, "", "slots left undrawn")
end)

test.it("reads its text roles at 4.5:1 on its plates in every variant", function()
  load()
  for _, variant in ipairs { "light", "dark", "high_contrast" } do test.eq(test.ipc("contrast", variant), "", variant) end
end)

-- The widget gallery (tests/gallery) under the skin.
local GALLERY = [[
  morf.surface.width, morf.surface.height = 1920, 1080
  local kit = require("lib.kit.skin_package").make("tsugumori", { variant = "dark", use = false })
  kit.use()
  package.loaded.kit = kit
]] .. require("gallery").SOURCE

test.it("draws every contract widget from the gallery's samples without an error", function()
  test.load { source = GALLERY, size = { 1920, 1080 }, env = { GALLERY = "", GALLERY_KIT = "", GALLERY_SKIN = "tsugumori" } }
  test.settle(1500)
  test.eq(test.ipc("missing"), "", "widgets with no gallery sample")
  local errors = {}
  for _, e in ipairs(test.logs("error")) do errors[#errors + 1] = tostring(e.message or e.text or e) end
  test.eq(#errors, 0, "errors were logged:\n" .. table.concat(errors, "\n"))
end)

test.it("brings every motion verb of its own, and each one runs", function()
  load()
  test.eq(test.ipc("own_verbs"), "")
  test.eq(test.ipc("verbs"), "")
  test.settle(800)
end)

test.it("steps a notification in from its side as brackets lock on, then puts them away", function()
  load()
  test.ipc("notify")
  test.advance(16)
  test.truthy(select(3, test.ipc("card")), "the brackets show while it arrives")
  local seen, last = {}, nil
  for _ = 1, 20 do
    test.advance(16)
    local x = test.ipc("card")
    if x ~= last then seen[#seen + 1] = x last = x end
  end
  test.settle(400)
  local x, opacity, marked = test.ipc("card")
  test.eq(x, 0)
  test.eq(opacity, 1)
  test.falsy(marked, "the brackets are put away once it rests")
  test.truthy(#seen <= 5, "a stepped arrival holds between few places: " .. table.concat(seen, ","))
end)

test.it("draws registration marks on a box's diagonal, inside its edge, that travel in", function()
  load()
  local count, diagonal = test.ipc("registration")
  test.eq(count, 2)
  test.truthy(diagonal, "only the diagonal's corners are drawn")
  test.advance(16)
  local _, _, dx, dy = test.ipc("mark_at", 1)
  test.truthy(dx < 0 and dy < 0, "the top left mark starts out from its corner")
  test.settle(300)
  test.eq({ test.ipc("mark_at", 1) }, { 2, 2, 0, 0 })
  test.eq({ test.ipc("mark_at", 4) }, { 88, 48, 0, 0 })
  test.eq(test.get("regs").opacity, 0.5)
end)

test.it("puts away a page whose cover a newer swap cut short", function()
  load()
  test.ipc("pages")
  test.settle(50)
  test.ipc("swap", "a", "b")
  test.advance(32)
  test.ipc("swap", "b", "c")
  test.settle(1000)
  test.eq({ test.ipc("shown") }, { false, false, true })
end)

test.it("carries a node in held steps", function()
  load()
  test.ipc("travel")
  local seen, last = {}, nil
  for _ = 1, 16 do
    test.advance(16)
    local x = test.ipc("travelled")
    if x ~= last then seen[#seen + 1] = x last = x end
  end
  test.settle(400)
  test.eq(test.ipc("travelled"), 80)
  test.truthy(#seen <= 5, "a stepped travel holds between few jumps: " .. table.concat(seen, ","))
end)

test.it("sends a control's brackets from its middle out to its corners in held steps", function()
  load()
  test.truthy(test.ipc("control"))
  test.ipc("hover", true)
  test.advance(16)
  local x0, y0, shown = test.ipc("corner", 1)
  test.truthy(shown, "the brackets show under the pointer")
  test.truthy(x0 > 20 and y0 > 2, ("the top left bracket starts toward the middle: %g,%g"):format(x0, y0))
  local seen, last = { x0 }, x0
  for _ = 1, 20 do
    test.advance(16)
    local x = test.ipc("corner", 1)
    test.truthy(x <= last, "it only ever moves outward")
    if x ~= last then seen[#seen + 1] = x last = x end
  end
  test.settle(300)
  test.eq({ test.ipc("corner", 1) }, { 0, 0, true })
  test.eq({ test.ipc("corner", 4) }, { 0, 0, true })
  test.truthy(#seen >= 3 and #seen <= 5, "held steps, never smooth: " .. table.concat(seen, ","))
  test.ipc("hover", false)
  test.settle(100)
  test.eq(select(3, test.ipc("corner", 1)), false)
end)

test.it("covers a control from where it went down under a fading flash", function()
  load()
  test.ipc("control")
  test.ipc("down", true)
  test.advance(16)
  local x, width, flash = test.ipc("cover")
  test.truthy(x == 30 and width == 0, ("the cover starts where the press went down: %g %g"):format(x, width))
  test.near(flash, 0.19, 0.01, "the flash starts at 19 %")
  local widths, last = {}, width
  for _ = 1, 12 do
    test.advance(16)
    local _, w = test.ipc("cover")
    if w ~= last then widths[#widths + 1] = w last = w end
  end
  test.settle(500)
  x, width, flash = test.ipc("cover")
  test.eq({ x, width, flash }, { 0, 120, 0 })
  test.truthy(#widths >= 2 and #widths <= 4, "the cover runs out in held steps: " .. table.concat(widths, ","))
end)

test.it("boots a menu in as its outline traces itself in", function()
  load()
  test.ipc("menu")
  test.advance(16)
  test.advance(16)
  local trim, shutter, shown = test.ipc("boot")
  test.truthy(shown, "the trace shows")
  test.truthy(trim < 0.5 and shutter > 0, ("it starts untraced under the shutter: %g %g"):format(trim, shutter))
  test.advance(160)
  local mid = test.ipc("boot")
  test.truthy(mid > trim and mid < 1, "the trace runs on: " .. mid)
  test.settle(900)
  local done, closed = test.ipc("boot")
  test.eq({ done, closed }, { 1, 0 })
end)

test.it("lands a hover, a press, a travel and a boot at once with motion reduced", function()
  load(true)
  test.ipc("control")
  test.ipc("hover", true)
  test.advance(16)
  test.eq({ test.ipc("corner", 1) }, { 0, 0, true })
  test.ipc("down", true)
  test.advance(16)
  local x, width = test.ipc("cover")
  test.eq({ x, width }, { 0, 120 })
  test.ipc("travel")
  test.advance(16)
  test.eq(test.ipc("travelled"), 80)
  test.ipc("menu")
  test.settle(100)
  test.eq(test.ipc("boot"), nil)
end)

test.it("draws a switch's block as its indicator, crossing the trough as it is switched", function()
  test.load { size = { 200, 100 }, source = [[
    local ui = require("morf.ui")
    local kit = assert(require("lib.kit.skin_package").try("tsugumori", { variant = "dark" }))
    package.loaded.kit = kit
    local w = require("lib.kit.widgets")
    ui.Item { width = 200, height = 100, w.switch { id = "sw", x = 20, y = 20, width = 52, height = 32 } }
  ]] }
  test.settle(300)
  local block = test.get("sw-indicator")
  test.eq({ block.width, block.height }, { 14, 14 })
  test.click("sw")
  test.settle(600)
  test.truthy(test.get("sw-indicator").x > block.x + 15, "the block did not cross")
  test.eq(test.logs("error"), {})
end)
