-- The pixel skin's motion verbs (lib.kit.motion), halo's Pixel: nothing
-- eases and nothing is liquid. A plate jumps where it goes in a few held
-- steps, a press sinks and drops pixels out of the control's foot, popups,
-- pages and revealed content form through a rain of blocks, a spinner
-- lights eight blocks in turn, a busy bar marches blocks, digits flip in, and
-- a skin change wipes down through a dither.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")

local M = { needs_pointer = true, has_feedback = true }

local steps, held = fx.steps, fx.held
local function reduced() return require("lib.kit.appearance").reduced() end
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function get(v) if type(v) == "function" then return v() end return v end

--- A node carried from box `a` to box `b` in held steps, one per 45 ms.
function M.travel(_, node, a, b, duration)
  local d = math.min(duration or 260, 300)
  local n = math.max(3, math.min(6, math.floor(d / 45)))
  local tracks = {}
  for i, property in ipairs { "x", "y", "width", "height" } do
    node[property] = a[i]
    tracks[i] = { node = node, property = property, to = b[i], duration = d, easing = steps(n) }
  end
  return morf.animation.play { { parallel = tracks } }
end

--- A plate of `o.color` and `o.radius` riding `o.track` (made when not given),
--- edged with `o.stroke`; with `o.rail`, wears halo's segmented ink bar at
--- its start. `o.extra` nodes ride the track. Returns `{ node, track,
--- go(box[, duration]), place(box) }`.
function M.body(_, o)
  local track = o.track or ui.Item { visible = o.visible }
  local radius = o.radius or 0
  local plate = ui.Rect { anchors = { fill = true }, z = -1, color = o.color,
    radius = type(radius) == "function" and function() return radius(track.layout_height or 0) end or radius,
    border_width = o.stroke and 1 or 0, border_color = o.stroke or "transparent" }
  ui.reparent(plate, track)
  if o.rail then
    local rail = ui.Item { width = 3, height = 22, anchors = { left = true, left_margin = 2, vertical_center = true },
      visible = type(o.rail) == "function" and o.rail or true,
      ui.Rect { width = 3, height = 3, color = role("accent_fill", 0.35) },
      ui.Rect { y = 4, width = 3, height = 14, color = role("accent_fill") },
      ui.Rect { y = 19, width = 3, height = 3, color = role("accent_fill", 0.35) } }
    ui.reparent(ui.Item { anchors = { fill = true, top_margin = 4, bottom_margin = 4 }, clip = true, rail }, track)
  end
  for _, node in ipairs(o.extra or {}) do ui.reparent(node, track) end
  local h = { track = track, node = ui.Item { anchors = { fill = true }, track } }
  local running
  function h.place(b)
    if running then running:stop() running = nil end
    track.x, track.y, track.width, track.height = b[1], b[2], b[3], b[4]
  end
  function h.go(b, duration)
    local a = { track.x or b[1], track.y or b[2], track.width or b[3], track.height or b[4] }
    if a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] then return end
    if reduced() then return h.place(b) end
    if running then running:stop() end
    duration = math.min(duration or 240, 260)
    running = M.travel(nil, track, a, b, duration)
    return duration
  end
  return h
end

--- A plate of `o.color` that jumps to the box `o.at()` gives (and a key for
--- the place; nil off them all) and blinks out in three steps a moment after
--- nothing is under the pointer.
function M.hover(_, o)
  local plate = M.body(nil, { radius = o.radius, color = o.color })
  local node = ui.Item { anchors = { fill = true }, opacity = 0, visible = false,
    behavior = { opacity = { duration = reduced() and 0 or 120, easing = steps(3) } }, plate.node }
  local was, leaving, hiding
  morf.effect("pixel.hover." .. tostring(node), function()
    local box, key = o.at()
    if leaving then leaving:cancel() leaving = nil end
    if not box then
      if was ~= nil then
        leaving = morf.time.timer(80, function()
          leaving, was = nil, nil
          node.opacity = 0
          hiding = morf.time.timer(reduced() and 0 or 130, function() hiding = nil node.visible = false end, false)
        end, false)
      end
      return
    end
    if hiding then hiding:cancel() hiding = nil end
    key = key or true
    if was ~= nil and was ~= key then plate.go(box, 180) else plate.place(box) end
    node.visible, node.opacity, was = true, 1, key
  end, { owner = node })
  return node
end

--- A press: the pressed tone `down()` over `up()` in two steps, a checker scan
--- from where it went down and pixels falling out of the foot (fx.press).
function M.press(_, t, radius, down, up)
  local tone = ui.Rect { anchors = { fill = true }, radius = radius,
    color = function()
      local top, under = down(), up()
      if top.a >= 0.999 or under.a >= 0.999 then return top end
      return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
    end,
    opacity = function() return t.down and 1 or 0 end,
    behavior = { opacity = { duration = reduced() and 0 or 100, easing = steps(2) } } }
  return ui.Item { anchors = { fill = true }, tone, fx.press(t, role("accent_fill")) }
end

--- halo's pixel-feedback over a control or an entry (`t` its live state):
--- specks round the pointer and a checker scan from a press (fx), in
--- `o.ink` (the accent's by default).
function M.feedback(_, t, o)
  local ink = o and o.ink or role("accent_fill")
  return ui.Item { anchors = { fill = true }, fx.hover(t, ink), fx.press(t, ink) }
end

--- Focus: `disc` grows over the field in four steps from `o.x()` while
--- `o.on()`, and shrinks back in three.
function M.focus(_, node, disc, o)
  local was, running
  morf.effect("pixel.focus." .. tostring(node), function()
    local on = o.on() == true
    if on == was then return end
    was = on
    local w, h = o.size()
    local cx = math.max(0, math.min(w, o.x()))
    local reach = 2 * math.sqrt(math.max(cx, w - cx) ^ 2 + (h / 2) ^ 2) + 8
    local D = on and reach or 0
    if running then running:stop() running = nil end
    if reduced() then disc.x, disc.y, disc.width, disc.height = cx - D / 2, h / 2 - D / 2, D, D return end
    if on then disc.x, disc.y, disc.width, disc.height = cx, h / 2, 0, 0 end
    local tracks = {}
    for property, value in pairs { x = cx - D / 2, y = h / 2 - D / 2, width = D, height = D } do
      tracks[#tracks + 1] = { node = disc, property = property, to = value, duration = on and 160 or 120,
        easing = steps(on and 4 or 3) }
    end
    running = morf.animation.play { { parallel = tracks } }
  end, { owner = node })
end

--- A popup holds still as it comes and goes: the skin's popups form through
--- the rain instead (skins.pixel.draw.popup), for `linger` ms on the way out.
function M.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  if reduced() then return out end
  out.scale, out.scale_x, out.scale_y, out.translate_x, out.translate_y, out.opacity = 1, 1, 1, 0, 0, 1
  out.linger = 240
  return out
end

--- A dialog's ground as it rests: it forms with the popup, not poured.
function M.pour(_, _, spec, o)
  o.plain.opacity = 1
  if spec.pour and spec.pour.content then spec.pour.content.opacity = 1 end
  return ui.Item { anchors = { fill = true }, o.plain }
end

local owned_mask = setmetatable({}, { __mode = "k" })

--- Content revealed: with `o.edge = "top"`, under a mask whose edge drops
--- with the control in 8 px cells, the rain hanging under it; otherwise the
--- part under the `o.header` px header blinks in over six steps (out in three).
function M.reveal(_, t, node, o)
  o = o or {}
  local cleanup
  local owner = ui.Item { on_destroyed = function() if cleanup then cleanup() end end }
  if o.edge == "top" then
    local last, settle, mover, mask
    local was_open, armed = t.expanded == true, false
    local function clear()
      if settle then settle:cancel() settle = nil end
      mover = nil
      if mask and owned_mask[node] == mask then owned_mask[node] = nil pcall(function() node.mask = nil end) end
      mask = nil
    end
    cleanup = clear
    morf.effect("pixel.reveal.drop." .. tostring(owner), function()
      local open = t.expanded == true
      local now = node.layout_height or 0
      if open ~= was_open then
        was_open = open
        armed = true
      end
      if last == nil then last = now return end
      if not armed or now == last or reduced() then last = now return end
      last = now
      local W, wave = node.layout_width or 0, 48
      if not mover then
        mover = ui.Item { width = W, height = 4096,
          ui.Rect { width = W, height = 2048, color = "#ffffff" },
          ui.Path { y = 2048, width = W, height = wave, view_box = { 0, 0, W, wave }, d = fx.rain(W, wave),
            fill_color = "#ffffff" } }
        mask = ui.Item { width = W, height = 2048, mover }
        owned_mask[node] = mask
        node.mask = mask
      end
      mover.y = math.floor(now / 8) * 8 - 2048 - wave / 2
      if settle then settle:cancel() end
      settle = morf.time.timer(60, function()
        armed = false
        clear()
      end, false)
    end, { owner = owner })
    return owner
  end
  local H, was = o.header or 0, t.expanded == true
  local active_mask, running
  cleanup = function()
    if running then running:stop() running = nil end
    if active_mask and owned_mask[node] == active_mask then
      owned_mask[node] = nil
      pcall(function() node.mask = nil end)
    end
    active_mask = nil
  end
  morf.effect("pixel.reveal." .. tostring(owner), function()
    local now = t.expanded == true
    if now == was then return end
    was = now
    if reduced() or not node then return end
    if running then running:stop() running = nil end
    local part = ui.Rect { anchors = { fill = true, top_margin = H }, color = "#ffffff", opacity = now and 0 or 1 }
    local mask = ui.Item { anchors = { fill = true },
      ui.Rect { anchors = { left = true, right = true, top = true }, height = H, color = "#ffffff" }, part }
    active_mask = mask
    owned_mask[node] = mask
    node.mask = mask
    running = morf.animation.play { { node = part, property = "opacity", to = now and 1 or 0, duration = now and 240 or 120,
      easing = steps(now and 6 or 3) }, on_finished = function()
        running = nil
        if owned_mask[node] == mask then owned_mask[node] = nil node.mask = nil end
        if active_mask == mask then active_mask = nil end
      end }
  end, { owner = owner })
  return owner
end

--- A drawer's edge: it slides as it is.
function M.edge() end

--- A page giving way: the new one forms over the old through the rain, an
--- ink band at its edge, in fifteen steps.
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
    local form = forms[to] or fx.form(to, { wave = 96, steps = 15, duration = 300, ink = role("accent_fill"), defer = false })
    local under = unders[from] or fx.form(from, { wave = 96, steps = 15, duration = 300, invert = true, defer = false })
    forms[to], unders[from] = form, under
    under.play(true)
    form.play(true, function()
      if from ~= latest then bare(from) from.visible = false reset(from) end
      if to == latest then to.z = 0 end
      done()
    end)
  end
end

--- Digits that flip in as they change (halo's pixel-arrive): from 4 px up
--- at 40 %, in five steps. Returns the node and `drawn()`.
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
      morf.animation.play { { parallel = {
        { node = text, property = "translate_y", from = -4, to = 0, duration = 200, easing = steps(5) },
        { node = text, property = "opacity", from = 0.4, to = 1, duration = 200, easing = steps(5) } } } }
    end
    was = now
  end, { owner = node })
  return node, function() return value() ~= "" end
end

-- The eight blocks round a spinner's middle, clockwise from its top left.
local RING = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 2, 1 }, { 2, 2 }, { 1, 2 }, { 0, 2 }, { 0, 1 } }

--- A spinner of eight blocks round an empty middle, `size` across, in `color`
--- (the ink): one lit at a time, two dimmer behind it, a step every 100 ms.
--- `props.active()` runs it; stopped, every block is faint.
function M.busy(_, size, color, props)
  props = props or {}
  local active = props.active or function() return true end
  color = color or role("ink")
  local cell = math.max(2, math.floor(size / 4))
  local gap = math.max(1, math.floor((size - 3 * cell) / 2))
  local off = (size - (3 * cell + 2 * gap)) / 2
  local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
    visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading" }
  local tracks = {}
  for i, p in ipairs(RING) do
    local block = ui.Rect { x = off + p[1] * (cell + gap), y = off + p[2] * (cell + gap), width = cell, height = cell,
      color = color, opacity = (reduced() and i <= 3) and 1 or 0.15 }
    ui.reparent(block, node)
    tracks[i] = { node = block, property = "opacity", duration = 800, keyframes = held(8, function(u)
      local lag = (math.floor(u * 8 + 1e-6) - (i - 1)) % 8
      return lag == 0 and 1 or lag == 1 and 0.6 or lag == 2 and 0.35 or 0.15
    end) }
  end
  if reduced() then return node end
  local running
  morf.effect("pixel.spinner." .. tostring(node), function()
    local on = active() and (props.visible == nil or get(props.visible) ~= false)
    if on and not running then running = morf.animation.play { loops = "forever", { parallel = tracks } }
    elseif not on and running then running:stop() running = nil end
  end, { owner = node })
  return node
end

--- A busy bar's train of 6 px blocks, about a fifth of `W` long and `th`
--- tall, marching across a block at a time. Returns the node and its tracks.
function M.busy_bar(_, W, th, color)
  local block, gap = 6, 2
  local n = math.max(3, math.floor(W * 0.22 / (block + gap)))
  local L = n * (block + gap) - gap
  local train = ui.Item { x = -L, width = L, height = th }
  for i = 0, n - 1 do ui.reparent(ui.Rect { x = i * (block + gap), width = block, height = th, color = color }, train) end
  local node = ui.Item { anchors = { fill = true }, clip = true, train }
  local hops = math.max(4, math.floor((W + L) / (block + gap)))
  return node, { { node = train, property = "x", from = -L, to = W, duration = 1600, easing = steps(hops) } }
end

--- Nothing squashes or stretches.
function M.stretch() return nil end

local BAYER = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }
local STEPS, WIPE, WAVE, CELL = 15, 480, 96, 12

-- The dither over `w` x `WAVE`: blocks that grow denser downwards.
local function dither(w)
  local parts, rows = {}, WAVE // CELL
  for r = 0, rows - 1 do
    local keep = (r + 0.5) / rows
    for c = 0, math.ceil(w / CELL) - 1 do
      if BAYER[(r % 4) * 4 + (c % 4) + 1] / 16 < keep then
        parts[#parts + 1] = ("M%d %dh%dv%dh%dz"):format(c * CELL, r * CELL, CELL, CELL, -CELL)
      end
    end
  end
  return table.concat(parts, " ")
end

--- The old look held over `root` (`o.picture`, a scrim until it shows)
--- and wiped down in `STEPS` steps; `o.held` waits for `go()`.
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
  if W <= 0 or H <= 0 then
    finish()
    return { stop = function() end, go = function() end }
  end
  local mover = ui.Item { y = -WAVE, width = W, height = H + WAVE,
    ui.Path { width = W, height = WAVE, view_box = { 0, 0, W, WAVE }, d = dither(W), fill_color = "#ffffff" },
    ui.Rect { y = WAVE, width = W, height = H, color = "#ffffff" } }
  local tokens = require("lib.kit.tokens")
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000,
    mask = ui.Item { width = W, height = H, mover },
    ui.Rect { anchors = { fill = true }, color = tokens.role("scrim"),
      visible = function() return picture == nil or picture.status ~= "ready" end } }
  if picture then ui.reparent(picture, cover) end
  ui.reparent(cover, root)
  local keys = {}
  for i = 0, STEPS do
    local y = -WAVE + (H + WAVE) * i / STEPS
    keys[#keys + 1] = { at = i / STEPS, value = y }
    if i < STEPS then keys[#keys + 1] = { at = (i + 1) / STEPS - 1e-3, value = y } end
  end
  local running, started
  local function done()
    if cover then ui.destroy(cover, true) cover = nil end
    finish()
  end
  local function go()
    if started or not cover then return end
    started = true
    running = morf.animation.play { { node = mover, property = "y", duration = WIPE, keyframes = keys },
      on_finished = function() running = nil done() end }
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end


return M
