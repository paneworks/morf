-- The pixel skin's motion verbs (lib.kit.motion): short, crisp and held in
-- the steps the tokens give each (skins.pixel.fx). A press sinks what is
-- pressed one cell, plates jump, popups unfold from a line, pages dissolve
-- through growing blocks, a spinner lights blocks in turn, a busy bar
-- marches them, digits drop in a cell at a time and a skin change wipes down
-- through blocks. The field verbs are skins.pixel.motion.field's.
local morf = require("morf")
local ui = require("morf.ui")
local face = require("skins.pixel.type")
local fx = require("skins.pixel.fx")

local M = { needs_pointer = false, has_feedback = false }

local GRID = require("skins.pixel.tokens").GRID
local held, track = fx.held, fx.track
local function reduced() return require("lib.kit.appearance").reduced() end
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function get(v) if type(v) == "function" then return v() end return v end
local function snap(v) return math.floor(v / GRID + 0.5) * GRID end
local function play(tracks, done) return morf.animation.play { { parallel = tracks }, on_finished = done } end
-- A steps corner as many grid cells deep as radius `r` (a value or binding).
local function stepped(r)
  return function() return math.max(1, math.floor((get(r) or 0) / GRID + 0.5)) end
end

--- A node carried from box `a` to box `b` in the travel motion's held steps.
function M.travel(_, node, a, b)
  local tracks = {}
  for i, property in ipairs { "x", "y", "width", "height" } do
    node[property] = a[i]
    tracks[i] = track(node, property, b[i], "travel")
  end
  return play(tracks)
end

--- A plate of `o.color` cut in steps of `o.radius` (or a function of the
--- track's height), riding `o.track` (made when not given), lined with
--- `o.stroke` and, given `o.depth`, standing on a foot; `o.rail` wears a
--- bar of the accent at its start; `o.extra` rides the track. Returns
--- `{ node, track, go(box), place(box) }`.
function M.body(_, o)
  local carrier = o.track or ui.Item { visible = o.visible }
  local radius = o.radius or 0
  -- No deeper than a quarter of its shorter side, so a small plate stays one.
  local function r()
    local side = math.min(carrier.layout_width or 0, carrier.layout_height or 0)
    local asked = type(radius) == "function" and radius(carrier.layout_height or 0) or radius
    return math.min(asked, math.floor(side / 4 / GRID) * GRID)
  end
  local plate = { anchors = { fill = true }, z = -1, fill_color = o.color, edge = "pixel", edge_grid = GRID,
    ui.SdfShape { shape = "box", anchors = { fill = true }, radius = r, corner = "steps", corner_steps = stepped(r) } }
  if o.stroke then plate.stroke_color, plate.stroke_width, plate.stroke_alignment = o.stroke, GRID, "inside" end
  if o.depth and o.depth ~= 0 then
    plate.inner_shadow_color, plate.inner_shadow_offset_y = morf.color("#000000"):alpha(0.16), -2 * GRID
  end
  ui.reparent(ui.Sdf(plate), carrier)
  if o.rail then
    ui.reparent(ui.Sdf { anchors = { left = true, vertical_center = true }, width = 2 * GRID, height = 8 * GRID,
      visible = type(o.rail) == "function" and o.rail or true, fill_color = role("accent_fill"), edge = "pixel",
      edge_grid = GRID, ui.SdfShape { shape = "box", anchors = { fill = true } } }, carrier)
  end
  for _, node in ipairs(o.extra or {}) do ui.reparent(node, carrier) end
  local h = { track = carrier, node = ui.Item { anchors = { fill = true }, carrier } }
  local running
  function h.place(b)
    if running then running:stop() running = nil end
    carrier.x, carrier.y, carrier.width, carrier.height = b[1], b[2], b[3], b[4]
  end
  function h.go(b)
    local a = { carrier.x or b[1], carrier.y or b[2], carrier.width or b[3], carrier.height or b[4] }
    if a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] then return end
    if reduced() then return h.place(b) end
    if running then running:stop() end
    running = M.travel(nil, carrier, a, b)
    return held("travel").duration
  end
  return h
end

--- A plate of `o.color` that jumps to the box `o.at()` gives (and a key
--- for the place; nil off them all) and blinks out in the tone's steps a
--- moment after nothing is under the pointer.
function M.hover(_, o)
  local plate = M.body(nil, { radius = o.radius, color = o.color })
  local blink = held("tone")
  local node = ui.Item { anchors = { fill = true }, opacity = 0, visible = false,
    behavior = { opacity = { duration = blink.duration, easing = blink.easing } }, plate.node }
  local was, leaving, hiding
  morf.effect("pixel.hover." .. tostring(node), function()
    local box, key = o.at()
    if leaving then leaving:cancel() leaving = nil end
    if not box then
      if was ~= nil then
        leaving = morf.time.timer(held("release").duration, function()
          leaving, was = nil, nil
          node.opacity = 0
          hiding = morf.time.timer(blink.duration, function() hiding = nil node.visible = false end, false)
        end, false)
      end
      return
    end
    if hiding then hiding:cancel() hiding = nil end
    key = key or true
    if was ~= nil and was ~= key then plate.go(box) else plate.place(box) end
    node.visible, node.opacity, was = true, 1, key
  end, { owner = node })
  return node
end

--- A press: the pressed tone `down()` over `up()`, cut as the control is by
--- `radius()`, there while `t.down`, in and out in the press motion's held
--- steps. Made at the first press.
function M.press(_, t, radius, down, up)
  local holder = ui.Item { anchors = { fill = true } }
  local tone = held("press")
  local made = false
  morf.effect("pixel.press." .. tostring(holder), function()
    if made or t.down ~= true then return end
    made = true
    ui.reparent(ui.Sdf { anchors = { fill = true }, edge = "pixel", edge_grid = GRID,
      opacity = function() return t.down and 1 or 0 end,
      behavior = { opacity = { duration = tone.duration, easing = tone.easing } },
      fill_color = function()
        local top, under = down(), up()
        if top.a >= 0.999 or under.a >= 0.999 then return top end
        return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
      end,
      ui.SdfShape { shape = "box", anchors = { fill = true }, radius = radius, corner = "steps",
        corner_steps = stepped(radius) } }, holder)
  end, { owner = holder })
  return holder
end

--- Nothing is laid over what the pointer is on: its own tone says so.
function M.feedback() return ui.Item { visible = false } end

--- Focus: `disc` grows over the field from `o.x()` in the hover motion's
--- steps while `o.on()`, and shrinks back in the release's.
function M.focus(_, node, disc, o)
  local was, running
  morf.effect("pixel.focus." .. tostring(node), function()
    local on = o.on() == true
    if on == was then return end
    was = on
    local w, h = o.size()
    local cx = math.max(0, math.min(w, o.x()))
    local D = on and 2 * math.sqrt(math.max(cx, w - cx) ^ 2 + (h / 2) ^ 2) + 8 or 0
    if running then running:stop() running = nil end
    if reduced() then disc.x, disc.y, disc.width, disc.height = cx - D / 2, h / 2 - D / 2, D, D return end
    if on then disc.x, disc.y, disc.width, disc.height = cx, h / 2, 0, 0 end
    local name = on and "hover" or "release"
    running = play { track(disc, "x", cx - D / 2, name), track(disc, "y", h / 2 - D / 2, name),
      track(disc, "width", D, name), track(disc, "height", D, name) }
  end, { owner = node })
end

--- A popup comes and goes in place, unscaled and opaque, lingering for the
--- leave motion while it folds away (skins.pixel.draw.popup).
function M.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  if reduced() then return out end
  out.scale, out.scale_x, out.scale_y, out.translate_x, out.translate_y, out.opacity = 1, 1, 1, 0, 0, 1
  out.linger = held("leave").duration
  return out
end

--- A dialog's ground as it rests: it unfolds with the popup, not poured.
function M.pour(_, _, spec, o)
  o.plain.opacity = 1
  if o.frame then o.frame.opacity = 1 end
  if spec.pour and spec.pour.content then spec.pour.content.opacity = 1 end
  return ui.Item { anchors = { fill = true }, o.plain }
end

local owned = setmetatable({}, { __mode = "k" })
local function unmask(node, mask)
  if mask and owned[node] == mask then owned[node] = nil pcall(function() node.mask = nil end) end
end

--- Content revealed: with `o.edge = "top"`, under a field mask whose edge
--- drops with the control in whole cells; otherwise the part under the
--- `o.header` px header blinks in over the reveal's held steps (out in
--- the release's).
function M.reveal(_, t, node, o)
  o = o or {}
  local mask, settle, cleanup
  local owner = ui.Item { on_destroyed = function() if cleanup then cleanup() end end }
  if o.edge == "top" then
    local last, edge
    local was_open, armed = t.expanded == true, false
    cleanup = function()
      if settle then settle:cancel() settle = nil end
      unmask(node, mask)
      mask, edge = nil, nil
    end
    morf.effect("pixel.reveal.drop." .. tostring(owner), function()
      local open = t.expanded == true
      local now = node.layout_height or 0
      if open ~= was_open then was_open, armed = open, true end
      if last == nil then last = now return end
      if not armed or now == last or reduced() then last = now return end
      last = now
      if not mask then
        edge = ui.SdfShape { shape = "box", x = -8, y = -4096, width = (node.layout_width or 0) + 16 }
        mask = ui.Sdf { anchors = { fill = true }, fill_color = "#ffffff", edge = "hard", edge }
        owned[node] = mask
        node.mask = mask
      end
      edge.height = 4096 + math.floor(now / 8) * 8
      if settle then settle:cancel() end
      settle = morf.time.timer(held("release").duration, function()
        settle, armed = nil, false
        cleanup()
      end, false)
    end, { owner = owner })
    return owner
  end
  local H, was, running = o.header or 0, t.expanded == true, nil
  cleanup = function()
    if running then running:stop() running = nil end
    unmask(node, mask)
    mask = nil
  end
  morf.effect("pixel.reveal." .. tostring(owner), function()
    local now = t.expanded == true
    if now == was then return end
    was = now
    if reduced() or not node then return end
    cleanup()
    local part = ui.SdfShape { shape = "box", anchors = { fill = true, top_margin = H }, opacity = now and 0 or 1 }
    mask = ui.Sdf { anchors = { fill = true }, fill_color = "#ffffff",
      ui.SdfShape { shape = "box", anchors = { left = true, right = true, top = true }, height = H }, part }
    owned[node] = mask
    node.mask = mask
    local mine = mask
    running = play({ track(part, "opacity", now and 1 or 0, now and "reveal" or "release") }, function()
      running = nil
      unmask(node, mine)
      if mask == mine then mask = nil end
    end)
  end, { owner = owner })
  return owner
end

--- A drawer's edge: it slides as it is.
function M.edge() end

--- Parts `{ node, hidden, rest, order }` standing `o.progress` of the way
--- from hidden to rest, held on the grid; with `o.release` they land in
--- the arrive motion's held steps, one step apart, `on_done` once the
--- last has landed.
function M.arrive(_, parts, o)
  local gesture = require("lib.kit.gesture")
  local progress, release, h = o.progress or 1, o.release, held("arrive")
  local left = #parts
  local function landed()
    left = left - 1
    if left == 0 and release.on_done then release.on_done() end
  end
  for i, part in ipairs(parts) do
    local hidden, rest, props = get(part.hidden), get(part.rest), {}
    for property, value in pairs(rest) do
      local from = hidden[property] or value
      local v = from + (value - from) * progress
      props[property] = property == "opacity" and math.floor(v * 4 + 0.5) / 4 or snap(v)
    end
    local own = release and { velocity = release.velocity, land = release.land, on_done = landed,
      delay = (part.order or i - 1) * math.floor(h.duration / h.steps) }
    gesture.pose(part.node, props, own, h)
  end
  if release and #parts == 0 and release.on_done then release.on_done() end
end

--- A surface swiped away: held on the grid as it follows, fading in four
--- bands as it nears gone; let go, it lands in the gesture's held steps.
function M.dismiss(_, node, o)
  local along = o.axis == "y" and "translate_y" or "translate_x"
  local gone = math.min(1, o.progress or 0)
  return require("lib.kit.gesture").pose(node, { [along] = snap(o.offset or 0),
    opacity = 1 - math.floor(gone * gone * 4) / 4 }, o.release, held("gesture"))
end

--- A view run on past its end, held on the grid; let go, it steps back.
function M.overscroll(_, view, o)
  return require("lib.kit.gesture").pose(view, { [o.property] = o.rest - snap(o.offset or 0) }, o.release,
    held("gesture"))
end

--- A page giving way: the new one dissolves in over the old through blocks
--- that grow until they meet, the old one showing only between them.
function M.swap(base, t, spec, o)
  if o.duration == 0 then return base(t, spec, o) end
  local latest
  local forms, unders = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
  local function reset(node) node.translate_x, node.translate_y, node.opacity, node.scale, node.z = 0, 0, 1, 1, 0 end
  local function bare(node)
    if unders[node] then unders[node].stop() end
    if forms[node] then forms[node].stop() end
    node.mask, node.mask_invert = nil, false
  end
  return function(from, to, _, done)
    done = done or function() end
    latest = to
    bare(to)
    reset(to)
    if reduced() or not from or from == to then
      if from and from ~= to then bare(from) from.visible = false reset(from) end
      return done()
    end
    bare(from)
    reset(from)
    to.z, from.z = 1, 0
    local form = forms[to] or fx.dissolve(to)
    local under = unders[from] or fx.dissolve(from, { invert = true })
    forms[to], unders[from] = form, under
    under.play(true)
    form.play(true, function()
      if from ~= latest then bare(from) from.visible = false reset(from) end
      if to == latest then to.z = 0 end
      done()
    end)
  end
end

--- Digits that drop in as they change, a cell a step, in the flip motion's
--- held steps. Returns the node and `drawn()`.
function M.morph(_, o)
  local tokens = require("lib.kit.tokens").all()
  local fs = o.font_size or (tokens.size and tokens.size.normal) or 14
  local function value() return tostring(o.text() or "") end
  local function height() return get(o.height) or math.ceil(fs * 1.3) end
  local text = ui.Text(face.fit { text = value, font_family = o.font_family or tokens.mono or face.mono,
    font_size = fs, font_weight = o.font_weight or 700, color = o.color or role("ink"), width = o.width,
    height = height, vertical_alignment = "center", horizontal_alignment = o.align or "left" })
  local node = ui.Item { width = o.width, height = height, text }
  local was
  morf.effect("pixel.digits." .. tostring(node), function()
    local now = value()
    if was ~= nil and now ~= was and not reduced() then
      play { track(text, "translate_y", 0, "flip", -3 * GRID) }
    end
    was = now
  end, { owner = node })
  return node, function() return value() ~= "" end
end

--- Text that flips in when its value changes, as digits do; `props` as
--- `draw.text`'s, its `text` a value or a binding. Returns the node.
function M.text_morph(_, props)
  local tokens = require("lib.kit.tokens").all()
  props.font_family = props.font_family or tokens.font
  props.font_size = props.font_size or (tokens.size and tokens.size.normal) or 14
  if props.color == nil then props.color = role("ink") end
  local source = props.text
  props.text = function() return tostring(get(source) or "") end
  local text = ui.Text(face.fit(props))
  local was
  morf.effect("pixel.text_morph." .. tostring(text), function()
    local now = props.text()
    if was ~= nil and now ~= was and not reduced() then
      play { track(text, "translate_y", 0, "flip", -3 * GRID) }
    end
    was = now
  end, { owner = text })
  return text
end

-- The eight blocks round a spinner's middle, clockwise from its top left.
local RING = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 2, 1 }, { 2, 2 }, { 1, 2 }, { 0, 2 }, { 0, 1 } }

--- A spinner of eight blocks round an empty middle, `size` across, in
--- `color` (the ink): a faint ring, and the lit block with two dimmer ones
--- behind it jumping round it one block per held step of the spin motion.
--- `props.active()` runs it; stopped, only the faint ring shows.
function M.busy(_, size, color, props)
  props = props or {}
  local active = props.active or function() return true end
  color = color or role("ink")
  local cell = math.max(2, math.floor(size / 4))
  local gap = math.max(1, math.floor((size - 3 * cell) / 2))
  local off = (size - (3 * cell + 2 * gap)) / 2
  local function at(i) local p = RING[(i - 1) % 8 + 1] return off + p[1] * (cell + gap), off + p[2] * (cell + gap) end
  local ring = { anchors = { fill = true }, fill_color = color, opacity = 0.15, edge = "hard" }
  for i = 1, 8 do
    local x, y = at(i)
    ring[i] = ui.SdfShape { shape = "box", x = x, y = y, width = cell, height = cell }
  end
  local lit = { anchors = { fill = true }, fill_color = color, edge = "hard", visible = active }
  local tracks = {}
  local spin = held("spin")
  for k, alpha in ipairs { 1, 0.6, 0.35 } do
    local x, y = at(4 - k)
    local block = ui.SdfShape { shape = "box", x = x, y = y, width = cell, height = cell, opacity = alpha }
    lit[k] = block
    local xs, ys = {}, {}
    for s = 0, spin.steps - 1 do
      local bx, by = at(s - k + 4)
      for _, u in ipairs { s / spin.steps, (s + 1) / spin.steps - 1e-3 } do
        xs[#xs + 1], ys[#ys + 1] = { at = u, value = bx }, { at = u, value = by }
      end
    end
    tracks[#tracks + 1] = { node = block, property = "x", duration = spin.duration, keyframes = xs }
    tracks[#tracks + 1] = { node = block, property = "y", duration = spin.duration, keyframes = ys }
  end
  local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
    visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading",
    ui.Sdf(ring), ui.Sdf(lit) }
  if spin.duration <= 0 then return node end
  local running
  morf.effect("pixel.spinner." .. tostring(node), function()
    local on = active() and (props.visible == nil or get(props.visible) ~= false)
    if on and not running then running = morf.animation.play { loops = "forever", { parallel = tracks } }
    elseif not on and running then running:stop() running = nil end
  end, { owner = node })
  return node
end

--- A busy bar's train of blocks, about a fifth of `W` long and `th` tall,
--- marching across a block at a time in the march motion's length. One
--- field; returns the node and its tracks.
function M.busy_bar(_, W, th, color)
  local block, gap = 6, 2
  local n = math.max(3, math.floor(W * 0.22 / (block + gap)))
  local L = n * (block + gap) - gap
  local train = ui.SdfShape { shape = "box", x = -L, width = L, height = th, repeat_cell = block, repeat_gap = gap }
  local node = ui.Sdf { anchors = { fill = true }, fill_color = color, edge = "hard", train }
  local hops = math.max(4, math.floor((W + L) / (block + gap)))
  local march = held("march")
  return node, { { node = train, property = "x", from = -L, to = W, duration = march.duration,
    easing = ("steps(%d)"):format(hops) } }
end

--- Nothing squashes or stretches.
function M.stretch() return nil end

--- The old look held over `root` (`o.picture`, a scrim until it shows)
--- and wiped down through a dither -- two bands of blocks, the denser
--- nearer the front -- in the wipe motion's held steps; `o.held` waits
--- for `go()`.
function M.change_skin(_, root, o)
  o = o or {}
  local finished = false
  local function finish()
    if finished then return end
    finished = true
    if o.on_done then o.on_done() end
  end
  local W = o.width or root.layout_width or 0
  local H = o.height or root.layout_height or 0
  local wipe = held("wipe")
  if W <= 0 or H <= 0 or wipe.duration <= 0 then
    finish()
    return { stop = function() end, go = function() end }
  end
  local CELL, WAVE = 12, 96
  local body = ui.SdfShape { shape = "box", x = 0, y = 0, width = W, height = H }
  local near = ui.SdfShape { shape = "box", x = 0, y = -WAVE / 2, width = W, height = WAVE / 2,
    repeat_cell = CELL, repeat_gap = CELL / 3 }
  local far = ui.SdfShape { shape = "box", x = 0, y = -WAVE, width = W, height = WAVE / 2,
    repeat_cell = CELL / 2, repeat_gap = CELL }
  local tokens = require("lib.kit.tokens")
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000,
    mask = ui.Sdf { width = W, height = H, fill_color = "#ffffff", edge = "hard", body, near, far },
    ui.Rect { anchors = { fill = true }, color = tokens.role("scrim"),
      visible = function() return picture == nil or picture.status ~= "ready" end } }
  if picture then ui.reparent(picture, cover) end
  ui.reparent(cover, root)
  local running, started
  local function done()
    if cover then ui.destroy(cover, true) cover = nil end
    finish()
  end
  local function go()
    if started or not cover then return end
    started = true
    local reach = H + WAVE
    running = play({ track(body, "y", reach, "wipe"), track(near, "y", reach - WAVE / 2, "wipe"),
      track(far, "y", reach - WAVE, "wipe") }, function() running = nil done() end)
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end

for name, verb in pairs(require("skins.pixel.motion.field")) do M[name] = verb end

return M
