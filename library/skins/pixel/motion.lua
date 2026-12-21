-- The pixel skin's motion verbs (lib.kit.motion), halo's Pixel: nothing
-- eases and nothing is liquid. Every motion is held in the steps the
-- tokens give it (skins.pixel.fx): a press dithers blocks in on a grid that
-- coarsens, specks light round the pointer, plates jump, popups and pages
-- form through a rain of blocks, a spinner lights blocks in turn, a busy
-- bar marches them, digits flip in and a skin change wipes down through a
-- dither. The field verbs are skins.pixel.motion.field's.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")

local M = { needs_pointer = true, has_feedback = true }

local GRID = require("skins.pixel.tokens").GRID
local held, track = fx.held, fx.track
local function reduced() return require("lib.kit.appearance").reduced() end
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function get(v) if type(v) == "function" then return v() end return v end
local function snap(v) return math.floor(v / GRID + 0.5) * GRID end
local function play(tracks, done) return morf.animation.play { { parallel = tracks }, on_finished = done } end
local function shade() return morf.color("#000000"):alpha(0.25) end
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
--- track's height), riding `o.track` (made when not given), edged with
--- `o.stroke`, on a hard shadow `o.depth` grid steps deep; `o.rail`
--- wears halo's segmented ink bar at its start; `o.extra` rides the
--- track. Returns `{ node, track, go(box), place(box) }`.
function M.body(_, o)
  local carrier = o.track or ui.Item { visible = o.visible }
  local radius = o.radius or 0
  local r = type(radius) == "function" and function() return radius(carrier.layout_height or 0) end or radius
  local plate = { anchors = { fill = true }, z = -1, fill_color = o.color, edge = "grid", edge_grid = GRID,
    ui.SdfShape { shape = "box", anchors = { fill = true }, radius = r, corner = "steps", corner_steps = stepped(r) } }
  if o.stroke then plate.stroke_color, plate.stroke_width, plate.stroke_alignment = o.stroke, 1, "inside" end
  if o.depth then
    plate.shadow_color, plate.shadow_offset_x, plate.shadow_offset_y = shade, GRID * o.depth, GRID * o.depth
  end
  ui.reparent(ui.Sdf(plate), carrier)
  if o.rail then
    ui.reparent(ui.Sdf { anchors = { left = true, left_margin = 2, vertical_center = true }, width = 3, height = 22,
      visible = type(o.rail) == "function" and o.rail or true, fill_color = role("accent_fill"), edge = "hard",
      ui.SdfShape { shape = "box", width = 3, height = 3, opacity = 0.35 },
      ui.SdfShape { shape = "box", y = 4, width = 3, height = 14 },
      ui.SdfShape { shape = "box", y = 19, width = 3, height = 3, opacity = 0.35 } }, carrier)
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

--- A press dithering in from where it went down (`t.press_x`, `t.press_y`;
--- the middle for a key's): one field of the pressed tone `down()` over
--- `up()`, cut as the control is by `radius()`, whose blocks grow from a
--- speck to the whole cell inside a square reaching out from the press
--- while its edge grid coarsens from 1 to 3 px, all in the press motion's
--- twelve held steps; let go, it steps out in the release's. Made at the
--- first press, hidden at rest.
function M.press(_, t, radius, down, up)
  local holder = ui.Item { anchors = { fill = true } }
  local field, frame, blocks, reach, running, was
  local PITCH = 2 * GRID
  local function make()
    frame = ui.SdfShape { shape = "box", corner = "steps", corner_steps = stepped(radius) }
    blocks = ui.SdfShape { shape = "box", operation = "intersect", repeat_cell = 1, repeat_gap = PITCH - 1 }
    reach = ui.SdfShape { shape = "box", operation = "intersect" }
    field = ui.Sdf { anchors = { fill = true }, visible = false, edge = "grid", edge_grid = 1, frame, blocks, reach,
      fill_color = function()
        local top, under = down(), up()
        if top.a >= 0.999 or under.a >= 0.999 then return top end
        return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
      end }
    ui.reparent(field, holder)
  end
  morf.effect("pixel.press." .. tostring(holder), function()
    local on = t.down == true
    if on == was then return end
    was = on
    if running then running:stop() running = nil end
    if not field then make() end
    local W, H = t.width or 0, t.height or 0
    if not on then
      running = play({ track(field, "opacity", 0, "release") }, function(reason)
        if reason == "completed" and not was then field.visible = false end
      end)
      return
    end
    local x, y = t.press_x or -1, t.press_y or -1
    if x < 0 or y < 0 then x, y = W / 2, H / 2 end
    x, y = snap(x), snap(y)
    local side = 2 * math.max(x, W - x, y, H - y) + PITCH
    frame.x, frame.y, frame.width, frame.height, frame.radius = 0, 0, W, H, get(radius) or 0
    blocks.x, blocks.y, blocks.width, blocks.height = 0, 0, W, H
    reach.x, reach.y, reach.width, reach.height = x - GRID, y - GRID, 2 * GRID, 2 * GRID
    blocks.repeat_cell, blocks.repeat_gap, field.edge_grid = 1, PITCH - 1, 1
    field.opacity, field.visible = 1, true
    running = play {
      track(field, "edge_grid", 3, "press"),
      track(blocks, "repeat_cell", PITCH, "press"), track(blocks, "repeat_gap", 0, "press"),
      track(reach, "x", x - side / 2, "press"), track(reach, "y", y - side / 2, "press"),
      track(reach, "width", side, "press"), track(reach, "height", side, "press") }
  end, { owner = holder })
  return holder
end

--- Specks of `ink` lit round the pointer (`t.pointer_x`, `t.pointer_y`):
--- a grid of grid-sized specks, seen through a lens that follows the
--- pointer, dithering in from sparse to dense in the hover motion's held
--- steps, a spark at the lens's corner, the whole shimmering in the
--- shimmer's steps while hovered or focused from the keyboard. Made when
--- first reached.
local function specks(t, ink)
  local R, SPARSE, DENSE = 6 * GRID, 7 * GRID, 3 * GRID
  local function at()
    local x, y = t.pointer_x or -1, t.pointer_y or -1
    if x < 0 or y < 0 then x, y = (t.width or 0) / 2, (t.height or 0) / 2 end
    return snap(x), snap(y)
  end
  local grid = ui.SdfShape { shape = "box", anchors = { fill = true }, repeat_cell = GRID, repeat_gap = DENSE }
  local field = ui.Sdf { anchors = { fill = true }, z = 29, visible = false, fill_color = ink, edge = "grid",
    edge_grid = GRID, grid,
    ui.SdfShape { shape = "box", operation = "intersect", width = 2 * R, height = 2 * R,
      x = function() local x = at() return x - R end, y = function() local _, y = at() return y - R end },
    ui.SdfShape { shape = "cross", width = 3 * GRID, height = 3 * GRID, thickness = GRID,
      x = function() local x = at() return x + R / 2 end, y = function() local _, y = at() return y - R end } }
  local running, shimmer, was
  morf.effect("pixel.specks." .. tostring(field), function()
    local on = (t.hovered == true or t.visual_focus == true) and t.enabled ~= false and t.down ~= true
    if on == was then return end
    was = on
    if running then running:stop() running = nil end
    if shimmer then shimmer:stop() shimmer = nil end
    field.visible = on
    if not on then return end
    grid.repeat_gap = SPARSE
    running = play { track(grid, "repeat_gap", DENSE, "hover") }
    local h = held("shimmer")
    if h.duration > 0 then
      local keys, n = {}, h.steps
      for i = 0, n do
        local v = i % 2 == 0 and 0.84 or 0.46
        keys[#keys + 1] = { at = i / n, value = v }
        if i < n then keys[#keys + 1] = { at = (i + 1) / n - 1e-3, value = v } end
      end
      shimmer = morf.animation.play { loops = "forever", { node = field, property = "opacity", duration = h.duration,
        keyframes = keys } }
    end
  end, { owner = field })
  return field
end

--- halo's pixel-feedback over a control or an entry (`t` its live state):
--- specks round the pointer, and the press's dither unless `o.press` is
--- false, in `o.ink` (the accent's by default).
function M.feedback(_, t, o)
  o = o or {}
  local ink = o.ink or role("accent_fill")
  local node = ui.Item { anchors = { fill = true }, specks(t, ink) }
  if o.press ~= false then
    local function down() return get(ink):alpha(0.24) end
    local function none() return get(ink):alpha(0) end
    ui.reparent(M.press(nil, t, function() return 0 end, down, none), node)
  end
  return node
end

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
--- leave motion while the rain (skins.pixel.draw.popup) forms and takes it.
function M.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  if reduced() then return out end
  out.scale, out.scale_x, out.scale_y, out.translate_x, out.translate_y, out.opacity = 1, 1, 1, 0, 0, 1
  out.linger = held("leave").duration
  return out
end

--- A dialog's ground as it rests: it forms with the popup, not poured.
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
--- drops with the control in 8 px blocks; otherwise the part under the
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
        edge = ui.SdfShape { shape = "box", x = -8, y = -4096, width = (node.layout_width or 0) + 16,
          noise_amplitude = 4, noise_scale = 16 }
        mask = ui.Sdf { anchors = { fill = true }, fill_color = "#ffffff", edge = "grid", edge_grid = 8, edge }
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

--- A page giving way: the new one forms over the old through the rain, an
--- ink band at its front, in the form motion's held steps.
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
    local form = forms[to] or fx.form(to, { ink = role("accent_fill") })
    local under = unders[from] or fx.form(from, { invert = true })
    forms[to], unders[from] = form, under
    under.play(true)
    form.play(true, function()
      if from ~= latest then bare(from) from.visible = false reset(from) end
      if to == latest then to.z = 0 end
      done()
    end)
  end
end

--- Digits that flip in as they change (halo's pixel-arrive): from a grid
--- step up at 40 %, in the flip motion's held steps. Returns the node and
--- `drawn()`.
function M.morph(_, o)
  local tokens = require("lib.kit.tokens").all()
  local fs = o.font_size or (tokens.size and tokens.size.normal) or 14
  local function value() return tostring(o.text() or "") end
  local function height() return get(o.height) or math.ceil(fs * 1.3) end
  local text = ui.Text { text = value, font_family = tokens.font, font_size = fs, font_weight = o.font_weight or 400,
    color = o.color or role("ink"), width = o.width, height = height, vertical_alignment = "center",
    horizontal_alignment = o.align or "left" }
  local node = ui.Item { width = o.width, height = height, text }
  local was
  morf.effect("pixel.digits." .. tostring(node), function()
    local now = value()
    if was ~= nil and now ~= was and not reduced() then
      play { track(text, "translate_y", 0, "flip", -2 * GRID), track(text, "opacity", 1, "flip", 0.4) }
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
  local text = ui.Text(props)
  local was
  morf.effect("pixel.text_morph." .. tostring(text), function()
    local now = props.text()
    if was ~= nil and now ~= was and not reduced() then
      play { track(text, "translate_y", 0, "flip", -2 * GRID), track(text, "opacity", 1, "flip", 0.4) }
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
