-- The material skin (library/skins/material): every slot it is asked for
-- builds and the checks find nothing missing; each motion verb plays
-- frames, and lands at once with motion reduced; a press pours a blob that
-- swells from the pointer while its seam thins, and the hover plate runs
-- ahead of the drop it drags; a held scale's grip stays under the hand; a
-- checkable button wears its check as a toggle button does; a filled
-- field's label floats small at the top of its well; its text roles read
-- on their plates.
--
--     MORF_SPEC_FILTER=skin_material_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  local gesture = require("lib.kit.gesture")
  local packages = require("lib.kit.skin_package")
  local reduced = morf.env("SPEC_REDUCED") == "1"
  local kit = packages.make("material", { variant = "light", use = false, reduced_motion = reduced })
  kit.use()
  package.loaded.kit = kit
  local verbs = kit.motion
  local root = ui.Item { width = 600, height = 400 }
  local ink = morf.color("#1d1b20")

  -- Every step played since the last case went, with where it set out.
  local moving, plays = {}, 0
  local play = morf.animation.play
  local function note(step)
    if type(step) ~= "table" then return end
    for _, key in ipairs { "parallel", "sequence" } do
      for _, inner in ipairs(step[key] or {}) do note(inner) end
    end
    for _, inner in ipairs(step) do note(inner) end
    if step.node and step.property then
      moving[#moving + 1] = { node = step.node, property = step.property, to = step.to,
        start = step.from or step.node[step.property] }
    end
  end
  morf.animation.play = function(spec, ...)
    plays = plays + 1
    note(spec)
    return play(spec, ...)
  end

  -- A control's live state read from signals, as the kit's are.
  local function live(name, fields)
    local signals = {}
    for k, v in pairs(fields) do signals[k] = morf.signal("spec." .. name .. "." .. k, v) end
    return setmetatable({}, { __index = function(_, k) return signals[k] and signals[k]:get() end }), signals
  end
  local function rect(props)
    props.color = props.color or "#336699"
    local node = ui.Rect(props)
    ui.reparent(node, root)
    return node
  end

  -- Each verb: `setup` makes what it moves, `go` moves it, and `watch`
  -- names what to read besides the steps it plays.
  local CASES = {}
  local watch = {}
  local function case(name, setup, go) CASES[name] = { setup = setup, go = go } end

  case("travel", function()
    local r = rect { width = 20, height = 20 }
    watch = { { r, "x" } }
    return r
  end, function(r) verbs.travel(r, { 0, 0, 20, 20 }, { 200, 0, 20, 20 }, 300) end)

  case("body", function()
    local b = verbs.body { radius = 8, color = "#336699" }
    ui.reparent(b.node, root)
    b.place { 0, 0, 40, 20 }
    watch = { { b.track, "x" } }
    return b
  end, function(b) b.go { 200, 0, 40, 20 } end)

  local BOXES = { { 0, 0, 60, 30 }, { 200, 100, 60, 30 } }
  case("hover", function()
    local at = morf.signal("spec.hover.at", 1)
    local h = verbs.hover { radius = 8, color = "#33669933",
      at = function() local i = at:get() if i > 0 then return BOXES[i], i end end }
    ui.reparent(h, root)
    return at
  end, function(at) at:set(2) end)

  local function pressing(name, make)
    case(name, function()
      local t, s = live(name, { down = false, width = 120, height = 40, press_x = 30, press_y = 20 })
      local node = make(t)
      ui.reparent(ui.Item { width = 120, height = 40, node }, root)
      return s
    end, function(s) s.down:set(true) end)
  end
  pressing("press", function(t)
    return verbs.press(t, function() return 20 end, function() return ink:alpha(0.12) end,
      function() return ink:alpha(0) end)
  end)
  pressing("feedback", function(t) return verbs.feedback(t, { ink = ink, radius = 20 }) end)

  case("focus", function()
    local on = morf.signal("spec.focus.on", false)
    local disc = ui.SdfShape { shape = "circle" }
    local node = ui.Sdf { width = 200, height = 40, fill_color = "#336699", disc }
    ui.reparent(node, root)
    verbs.focus(node, disc, { on = function() return on:get() end, x = function() return 20 end,
      size = function() return 200, 40 end })
    watch = { { disc, "width" } }
    return on
  end, function(on) on:set(true) end)

  case("appear", function()
    local open = morf.signal("spec.appear.open", false)
    local pose = verbs.appear("popover_menu", { width = 200, height = 160, placement = "bottom" },
      { open = function() return open:get() end })
    local props = { width = 200, height = 160 }
    for k, v in pairs(pose) do if k ~= "linger" and k ~= "gap" then props[k] = v end end
    local node = rect(props)
    watch = { { node, "scale_y" }, { node, "opacity" } }
    return open
  end, function(open) open:set(true) end)

  case("pour", function()
    local t, s = live("pour", { open = false })
    local content = ui.Rect { anchors = { fill = true }, color = "#ffffff" }
    local holder = verbs.pour(t, { pour = { content = content, source = function() return false end,
      opener = function() return nil end } }, { radius = 28, plain = ui.Rect { anchors = { fill = true } },
      color = "#eeeeff", dress = function(props) return props end })
    ui.reparent(ui.Item { width = 300, height = 200, holder, content }, root)
    watch = { { content, "opacity" } }
    return s
  end, function(s) s.open:set(true) end)

  case("reveal", function()
    local t, s = live("reveal", { expanded = false })
    local node = rect { width = 200, height = 160 }
    ui.reparent(verbs.reveal(t, node, { header = 20 }), root)
    return s
  end, function(s) s.expanded:set(true) end)

  case("edge", function() return rect { width = 200, height = 300 } end,
    function(node) verbs.edge(node, { width = 200, height = 300, opening = true, duration = 300 }) end)

  case("swap", function()
    local from, to = rect { width = 200, height = 100 }, rect { width = 200, height = 100 }
    watch = { { from, "opacity" }, { to, "opacity" } }
    return { verbs.swap({}, {}, {}), from, to }
  end, function(c) c[1](c[2], c[3], 1) end)

  case("morph", function()
    local n = morf.signal("spec.morph.n", "42")
    local node = verbs.morph { text = function() return n:get() end, width = 100, height = 30, font_size = 20 }
    ui.reparent(node, root)
    return n
  end, function(n) n:set("57") end)

  case("busy", function()
    local on = morf.signal("spec.busy.on", false)
    ui.reparent(verbs.busy(32, ink, { active = function() return on:get() end }), root)
    return on
  end, function(on) on:set(true) end)

  case("busy_bar", function()
    local field, tracks = verbs.busy_bar(200, 6, ink)
    ui.reparent(field, root)
    return tracks
  end, function(tracks) morf.animation.play { loops = "forever", { parallel = tracks } } end)

  case("change_skin", function() return true end,
    function() verbs.change_skin(root, { x = 300, y = 200, width = 600, height = 400 }) end)

  case("dismiss", function()
    local card = rect { width = 200, height = 60 }
    verbs.dismiss(card, { axis = "x", offset = 0, progress = 0 })
    watch = { { card, "translate_x" }, { card, "opacity" } }
    return card
  end, function(card)
    verbs.dismiss(card, { axis = "x", offset = 240, progress = 1, release = gesture.release(0, 240, 0) })
  end)

  case("overscroll", function()
    local view = ui.Flickable { width = 200, height = 200, clip = true, ui.Item { width = 200, height = 600 } }
    ui.reparent(view, root)
    verbs.overscroll(view, { property = "content_y", rest = 0, offset = -60 })
    watch = { { view, "content_y" } }
    return view
  end, function(view)
    verbs.overscroll(view, { property = "content_y", rest = 0, offset = 0, release = gesture.release(-60, 0, 0) })
  end)

  case("arrive", function()
    local parts = {}
    watch = {}
    for i = 1, 3 do
      local node = rect { x = (i - 1) * 60, y = 100, width = 50, height = 50 }
      parts[i] = { node = node, hidden = { opacity = 0, translate_y = 40 }, rest = { opacity = 1, translate_y = 0 } }
      watch[i] = { node, "translate_y" }
    end
    verbs.arrive(parts, { progress = 0 })
    return parts
  end, function(parts) verbs.arrive(parts, { progress = 1, release = gesture.release(0, 1, 0) }) end)

  case("text_morph", function()
    local word = morf.signal("spec.text_morph.word", "Hello")
    local node = verbs.text_morph { width = 200, height = 30, text = function() return word:get() end }
    ui.reparent(node, root)
    watch = { { node, "morph_progress" } }
    return word
  end, function(word) word:set("World") end)

  -- The field verbs, each fed a progress and let go to land at 1.
  local function field(name, make, watched, o)
    case(name, function()
      local target = make()
      watch = watched(target)
      verbs[name](target, { progress = 0 })
      return target
    end, function(target)
      local go = { progress = 1, release = gesture.release(0, 1, 0) }
      for k, v in pairs(o or {}) do go[k] = v end
      verbs[name](target, go)
    end)
  end
  local function square() return rect { x = 40, y = 40, width = 80, height = 80 } end
  field("drag", square, function(r) return { { r, "scale" } } end, { x = 40, y = 10 })
  field("notify", square, function(r) return { { r, "translate_x" } } end)
  field("unlock", square, function(r) return { { r, "translate_y" } } end)
  field("workspace", square, function(r) return { { r, "scale" } } end)
  field("page", function()
    return { from = rect { width = 200, height = 120 }, to = rect { x = 20, width = 200, height = 120 } }
  end, function() return {} end)

  local made
  morf.ipc.setup = function(name)
    watch = {}
    made = CASES[name].setup()
  end
  morf.ipc.go = function(name)
    moving, plays = {}, 0
    CASES[name].go(made)
  end
  morf.ipc.plays = function() return plays end
  -- A node's property, nothing once the node is gone.
  local function read(node, property)
    local ok, v = pcall(function() return node[property] end)
    return ok and tonumber(v) or nil
  end
  -- What every watched property and step holds now, as one line.
  morf.ipc.sample = function()
    local out = {}
    for _, w in ipairs(watch) do out[#out + 1] = ("%.2f"):format(read(w[1], w[2]) or 0) end
    for _, m in ipairs(moving) do out[#out + 1] = ("%.2f"):format(read(m.node, m.property) or 0) end
    return table.concat(out, " ")
  end
  -- The steps on `property`: where each set out, its end and where it is.
  morf.ipc.steps = function(property)
    local out = {}
    for _, m in ipairs(moving) do
      if m.property == property and type(m.to) == "number" then
        out[#out + 1] = { start = tonumber(m.start) or 0, to = m.to, now = read(m.node, m.property) or 0 }
      end
    end
    return out
  end
  morf.ipc.verbs = function() return require("lib.kit.motion").VERBS end
  morf.ipc.stretch = function() return verbs.stretch("knob") end
]==]

local function load(reduced)
  test.load { source = HOST, size = { 600, 400 }, env = { SPEC_REDUCED = reduced and "1" or "" } }
  test.settle(500)
end

-- Verbs that keep moving while they run; verbs that give a value.
local LOOPING = { busy = true, busy_bar = true }
local GIVES = { stretch = true, drawer = true }

test.it("builds every slot, its shell's and its window's, with nothing for the checks", function()
  local check = require("lib.kit.check")
  local problems, notes = check.skin("material")
  test.eq(problems, {}, table.concat(problems, "\n"))
  local coverage
  for _, note in ipairs(notes) do coverage = coverage or note:match("^shell coverage (%d+/%d+)") end
  local drawn, slots = coverage:match("(%d+)/(%d+)")
  test.eq(drawn, slots, "shell coverage " .. coverage)
  for _, variant in ipairs { "light", "dark", "high_contrast" } do
    local kit = require("lib.kit.skin_package").make("material", { variant = variant, use = false })
    test.eq(check.slots(kit), {}, variant)
  end
end)

test.it("owns every motion verb", function()
  local own = require("skins.material.motion")
  local missing = {}
  for _, name in ipairs(require("lib.kit.motion").VERBS) do
    if type(own[name]) ~= "function" then missing[#missing + 1] = name end
  end
  test.eq(table.concat(missing, ","), "")
end)

test.it("plays frames for every motion verb", function()
  load()
  for _, name in ipairs(test.ipc("verbs")) do
    if not GIVES[name] then
      test.ipc("setup", name)
      test.settle(600)
      test.ipc("go", name)
      test.advance(48)
      local early = test.ipc("sample")
      if LOOPING[name] then test.advance(700) else test.settle(3000) end
      test.ne(early, "", name .. " moves nothing")
      test.ne(test.ipc("sample"), early, name .. " played no frames")
    end
  end
  test.truthy(type(test.ipc("stretch")) == "table", "stretch gives a spring")
end)

test.it("lands every verb at once with motion reduced", function()
  load(true)
  for _, name in ipairs(test.ipc("verbs")) do
    if not GIVES[name] and name ~= "busy_bar" then
      test.ipc("setup", name)
      test.settle(600)
      test.ipc("go", name)
      test.advance(16)
      local first = test.ipc("sample")
      test.settle(3000)
      test.eq(test.ipc("sample"), first, name .. " still moved")
    end
  end
  test.eq(test.ipc("stretch"), nil, "no stretch")
end)

test.it("pours a press as a blob that swells from the pointer while its seam thins", function()
  load()
  test.ipc("setup", "press")
  test.settle(600)
  test.ipc("go", "press")
  test.advance(48)
  test.truthy(test.ipc("plays") > 0, "the press played")
  local grow, blob = test.ipc("steps", "width"), nil
  for _, s in ipairs(grow) do if not blob or s.to > blob.to then blob = s end end
  test.truthy(blob.now > blob.start and blob.now < blob.to, ("growing: %.1f of %.1f to %.1f"):format(blob.now, blob.start, blob.to))
  test.truthy(blob.to > 120, "it reaches past the far corner")
  local seam = test.ipc("steps", "blend")[1]
  test.truthy(seam.now < seam.start and seam.now > seam.to, ("thinning: %.1f"):format(seam.now))
  test.settle(3000)
  blob = test.ipc("steps", "width")
  for _, s in ipairs(blob) do test.near(s.now, s.to, 0.5) end
end)

test.it("runs the hover plate ahead of the drop it drags", function()
  load()
  test.ipc("setup", "hover")
  test.settle(600)
  test.ipc("go", "hover")
  test.advance(64)
  test.truthy(test.ipc("plays") > 0, "the hover moved")
  local xs = test.ipc("steps", "x")
  test.eq(#xs, 2)
  local function share(s) return (s.now - s.start) / (s.to - s.start) end
  local lead, tail = xs[1], xs[2]
  if lead.to > tail.to then lead, tail = tail, lead end
  test.truthy(share(lead) > share(tail) + 0.02, ("lead %.2f, drop %.2f"):format(share(lead), share(tail)))
  test.settle(3000)
  for _, s in ipairs(test.ipc("steps", "x")) do test.near(s.now, s.to, 0.5) end
end)

-- Text roles on the plates they are written on.
local PAIRS = {
  { "ink", "surface" }, { "ink", "surface_content" }, { "ink", "surface_side" }, { "ink", "surface_raised" },
  { "ink", "surface_float" }, { "ink", "surface_top" }, { "ink", "highest" }, { "ink", "header" }, { "ink", "field" },
  { "ink_dim", "surface" }, { "ink_dim", "surface_raised" }, { "ink_dim", "surface_float" }, { "ink_dim", "highest" },
  { "accent_text", "surface" }, { "accent_text", "surface_raised" },
  { "accent_ink", "accent_fill" }, { "accent_soft_ink", "accent_soft" },
  { "secondary_soft_ink", "secondary_soft" }, { "ink_inverse", "surface_inverse" },
  { "inverse_primary", "surface_inverse" }, { "bad_text", "surface" },
}

test.it("writes its text roles on their plates at 4.5:1 or more", function()
  for _, variant in ipairs { "light", "dark", "high_contrast" } do
    local kit = require("lib.kit.skin_package").make("material", { variant = variant, use = false })
    local p = kit.theme.P()
    local function get(name) return p[name] ~= nil and morf.color(p[name]) or nil end
    local window = get("surface")
    for _, pair in ipairs(PAIRS) do
      local fg, bg = get(pair[1]), get(pair[2])
      test.truthy(fg and bg, variant .. ": " .. pair[1] .. " on " .. pair[2])
      if (bg.a or 1) < 1 then bg = window:mix(bg:alpha(1), bg.a, "srgb") end
      if (fg.a or 1) < 1 then fg = bg:mix(fg:alpha(1), fg.a, "srgb") end
      local ratio = fg:contrast(bg)
      test.truthy(ratio >= 4.5, ("%s: %s on %s is %.2f:1"):format(variant, pair[1], pair[2], ratio))
    end
  end
end)

test.it("a held scale's grip follows the hand at once, centred as it narrows", function()
  test.load { size = { 440, 240 }, source = [[
    local ui = require("morf.ui")
    local kit = require("lib.kit.skin_package").make("material", { variant = "light", use = false })
    kit.use()
    package.loaded.kit = kit
    local w = require("lib.kit.widgets")
    local value = morf.signal("spec.scale.value", .2)
    ui.Item { width = 440, height = 240,
      w.scale { id = "across", x = 20, y = 20, width = 360, height = 44,
        value = function() return value:get() end, on_moved = function(v) value:set(v) end },
      w.scale { id = "upright", x = 20, y = 70, width = 44, height = 160, orientation = "vertical",
        value = function() return value:get() end, on_moved = function(v) value:set(v) end } }
  ]] }
  test.advance(500)
  for _, id in ipairs { "across", "upright" } do
    local track = test.get(id .. "-track")
    local vertical = id == "upright"
    local function point(at)
      if vertical then return track.x + track.width / 2, track.y + track.height * at end
      return track.x + track.width * at, track.y + track.height / 2
    end
    test.press(point(.2))
    for _, at in ipairs { .8, .35, 1, 0 } do
      local x, y = point(at)
      test.move(x, y) test.advance(16)
      local grip = test.get(id .. "-handle")
      if vertical then test.near(grip.y + grip.height / 2, y, 1, id .. ": the grip trails the hand")
      else test.near(grip.x + grip.width / 2, x, 1, id .. ": the grip trails the hand") end
    end
    test.release(point(0)) test.advance(500)
  end
  test.eq(test.logs("warn"), {})
end)

test.it("wears a checkable button's check as a toggle button's", function()
  test.load { size = { 480, 80 }, source = [[
    local ui = require("morf.ui")
    local kit = require("lib.kit.skin_package").make("material", { variant = "light", use = false })
    kit.use()
    package.loaded.kit = kit
    local w = require("lib.kit.widgets")
    -- Each caption's ink, as the skin gives it.
    local inks, text = {}, kit.draw.text
    function kit.draw.text(props)
      if props.color and props.text then inks[props.text] = props.color end
      return text(props)
    end
    morf.ipc.ink = function(words)
      local c = inks[words]
      if type(c) == "function" then c = c() end
      return tostring(c)
    end
    ui.Item { width = 480, height = 80,
      (w.button { x = 10, y = 20, width = 140, label = "Picked", checkable = true, checked = true }),
      (w.button { x = 160, y = 20, width = 140, label = "Other", checkable = true }),
      (w.toggle_button { x = 310, y = 20, width = 140, label = "Toggled", checked = true }) }
  ]] }
  test.settle(500)
  local function ink(words) return test.ipc("ink", words) end
  test.truthy(ink("Picked") ~= "nil", "the caption's ink")
  test.eq(ink("Picked"), ink("Toggled"), "a checked checkable button takes a checked toggle's ink")
  test.truthy(ink("Picked") ~= ink("Other"), "a checkable button shows whether it is checked")
  test.eq(test.logs("warn"), {})
end)

test.it("wears a checked card of its own content on the soft container", function()
  test.load { size = { 700, 260 }, source = [[
    local ui = require("morf.ui")
    local kit = require("lib.kit.skin_package").make("material", { variant = "light", use = false })
    kit.use()
    package.loaded.kit = kit
    local w = require("lib.kit.widgets")
    local buttons = {
      card = w.toggle_button { x = 10, y = 10, width = 300, height = 200, variant = "flat", checked = true,
        child = ui.Item { width = 300, height = 200, w.label { text = "Name" } } },
      pill = w.toggle_button { x = 330, y = 10, width = 160, checked = true,
        child = w.button_content { label = "Pick", icon = "check" } },
    }
    morf.ipc.plate = function(name)
      local layer = kit.draw.surface_of(buttons[name]).layers.checked
      return { checked = tostring(morf.color(layer.fill_color)), radius = layer.radius }
    end
    morf.ipc.tones = function()
      local p = kit.theme.P()
      return { soft = tostring(morf.color(p.accent_soft)), fill = tostring(morf.color(p.accent_fill)) }
    end
    ui.Item { width = 700, height = 260, buttons.card, buttons.pill }
  ]] }
  test.settle(500)
  local tones, card, pill = test.ipc("tones"), test.ipc("plate", "card"), test.ipc("plate", "pill")
  test.eq(card.checked, tones.soft, "a card of its own content keeps its own inks readable")
  test.truthy(card.radius <= 16, "a card keeps a card's corners")
  test.eq(pill.checked, tones.fill, "a caption that takes the button's ink stays on the primary")
  test.eq(test.logs("warn"), {})
end)

test.it("floats a filled field's label small to the top of its well", function()
  test.load { size = { 600, 120 }, source = [[
    local ui = require("morf.ui")
    local kit = require("lib.kit.skin_package").make("material", { variant = "light", use = false })
    kit.use()
    package.loaded.kit = kit
    local w = require("lib.kit.widgets")
    ui.Item { width = 600, height = 120,
      (w.entry { id = "empty", x = 20, y = 20, width = 240, height = 56, label = "Name", well = true }),
      (w.entry { id = "filled", x = 300, y = 20, width = 240, height = 56, label = "City", text = "Ada", well = true }) }
  ]] }
  test.settle(500)
  local function label(id, words)
    local field, title = test.get(id), test.get { text = words }
    return title.y - field.y, title.height
  end
  local idle_y, idle_h = label("empty", "Name")
  local up_y, up_h = label("filled", "City")
  test.truthy(up_y < idle_y - 4, ("the label did not rise: %g, idle %g"):format(up_y, idle_y))
  test.truthy(up_h < idle_h, "the label did not shrink")
  test.eq(test.logs("warn"), {})
end)
