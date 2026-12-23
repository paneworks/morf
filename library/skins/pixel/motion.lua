-- The pixel skin's motion verbs (lib.kit.motion): whatever comes, goes or
-- changes does so in pixels, on the fronts of skins.pixel.fx. A plate
-- breaks up where it was, streaks across and comes together where it goes;
-- a popup and a drawer's content dissolve in from the side they hang from,
-- their first cells lit in the accent; pages, words and digits cross over
-- cell by cell, what they share holding still; a press runs out from under
-- the pointer; a spinner is a ring of pixels with a run chasing round it;
-- a new look opens from the middle of the screen. Nothing stretches, tilts
-- or bounces. The field verbs are skins.pixel.motion.field's.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")
local gesture = require("lib.kit.gesture")

local M = { needs_pointer = true, has_feedback = true }

local ms, get, WAY = fx.ms, fx.get, fx.WAY
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function settle() return { duration = ms("duration_normal"), easing = fx.OUT } end

--- A node carried from box a to box b, straight and without overshoot.
function M.travel(_, node, a, b, duration)
  local d = math.max(ms("duration_short"), math.min(duration or ms("duration_normal"), ms("duration_normal")))
  local tracks = {}
  for i, property in ipairs { "x", "y", "width", "height" } do
    node[property] = a[i]
    tracks[i] = { node = node, property = property, to = b[i], duration = d, easing = fx.OUT }
  end
  return morf.animation.play { { parallel = tracks } }
end

-- The way from box a to box b along the longer side of the trip.
local function way(a, b)
  local dx, dy = (b[1] + b[3] / 2) - (a[1] + a[3] / 2), (b[2] + b[4] / 2) - (a[2] + a[4] / 2)
  if math.abs(dx) >= math.abs(dy) then return dx >= 0 and WAY.right or WAY.left end
  return dy >= 0 and WAY.down or WAY.up
end

--- A plate of o.color riding o.track (made when not given), cut as
--- size class o.size ("small"), edged in o.stroke; with o.rail it
--- wears three pixels of the accent at its start. Sent to a new box, it
--- dissolves out of the old one the way it goes, a run of its pixels
--- crosses the gap and it dissolves into the new one; o.static sends no
--- run across. o.extra ride it.
function M.body(_, o)
  local track = o.track or ui.Item { visible = o.visible }
  local size = o.size or "small"
  local round = type(o.radius) == "number" and o.radius or nil
  local radius = round and function() return round end
  local function plate(props)
    local field = { anchors = { fill = true }, fill_color = o.color, fx.box(props, size, radius) }
    if o.stroke then field.stroke_color, field.stroke_width, field.stroke_alignment = o.stroke, 1, "inside" end
    return ui.Sdf(field)
  end
  local sdf = plate { track = track }
  local rail
  if o.rail then
    local line = ui.Item { width = 3, height = 15, x = 4, anchors = { vertical_center = true },
      visible = type(o.rail) == "function" and o.rail or true }
    ui.reparent(line, track)
    rail = fx.field { anchors = { fill = true }, fill_color = role("accent_fill"),
      ui.SdfShape { shape = "box", track = line, repeat_cell = 3, repeat_gap = 3 } }
  end
  for _, node in ipairs(o.extra or {}) do ui.reparent(node, track) end
  local node = ui.Item { anchors = { fill = true }, sdf, rail, track }
  local h = { track = track, node = node }
  local running, ghost, streak, mask, token = nil, nil, nil, nil, 0
  local function clear()
    token = token + 1
    if running then local r = running running = nil r:stop() end
    if ghost then ui.destroy(ghost, true) ghost = nil end
    if streak then ui.destroy(streak, true) streak = nil end
    fx.clear(sdf, mask)
    mask = nil
  end
  local function put(box) track.x, track.y, track.width, track.height = box[1], box[2], box[3], box[4] end
  -- The front over a box, as a mask over the whole node.
  local function front(box, turn, cell)
    local W, H = math.max(1, node.layout_width or 0), math.max(1, node.layout_height or 0)
    local shape = fx.wipe { cell = cell, turn = turn, x = box[1], y = box[2], width = box[3], height = box[4], at = 0 }
    return fx.field { width = W, height = H, fill_color = "#ffffff", shape }, shape
  end
  local function run(tracks)
    local mine = token
    running = morf.animation.play { { parallel = tracks }, on_finished = function()
      if mine ~= token then return end
      running = nil
      clear()
    end }
  end
  local function came(box, turn, cell, d, delay)
    local shape
    mask, shape = front(box, turn, cell)
    fx.wear(sdf, mask)
    return { node = shape, property = "at", to = fx.across(turn, box[3], box[4], cell * fx.DEPTH), duration = d,
      delay = delay, easing = fx.OUT }
  end
  function h.place(box)
    clear()
    put(box)
  end
  --- The plate coming together on box, from nowhere.
  function h.arrive(box, turn)
    h.place(box)
    local d = ms("duration_normal")
    if d <= 0 then return end
    run { came(box, turn or WAY.right, fx.cell(box[3], box[4]), d) }
  end
  function h.go(box, duration)
    local a = { track.x or box[1], track.y or box[2], track.width or box[3], track.height or box[4] }
    if a[1] == box[1] and a[2] == box[2] and a[3] == box[3] and a[4] == box[4] then return end
    local d = ms("duration_long")
    if d <= 0 or a[3] <= 0 or a[4] <= 0 then return h.place(box) end
    clear()
    local turn, cell = way(a, box), fx.cell(box[3], box[4])
    ghost = plate { x = a[1], y = a[2], width = a[3], height = a[4] }
    ui.reparent(ghost, node)
    local gone, left = front(a, turn, cell)
    fx.wear(ghost, gone, true)
    local tracks = { { node = left, property = "at", to = fx.across(turn, a[3], a[4], cell * fx.DEPTH), duration = d * 0.6,
      easing = fx.THROUGH } }
    if not o.static then
      local x, y = math.min(a[1], box[1]), math.min(a[2], box[2])
      local w, tall = math.max(a[1] + a[3], box[1] + box[3]) - x, math.max(a[2] + a[4], box[2] + box[4]) - y
      local fuzz = math.max(cell * fx.DEPTH, math.min(90, (turn == WAY.right or turn == WAY.left) and w / 3 or tall / 3))
      local shape = fx.wipe { cell = cell, turn = turn, fuzz = fuzz, band = fuzz * 0.5, at = 0, x = x, y = y, width = w, height = tall }
      streak = fx.field { anchors = { fill = true }, fill_color = role("accent_fill"), opacity = 0.75, shape }
      ui.reparent(streak, node)
      tracks[2] = { node = shape, property = "at", to = fx.across(turn, w, tall, fuzz) + fuzz * 0.5, duration = d,
        easing = fx.THROUGH }
    end
    put(box)
    tracks[#tracks + 1] = came(box, turn, cell, d * 0.65, d * 0.3)
    run(tracks)
    return duration
  end
  return h
end

--- A plate of o.color put on the box o.at() gives (and a key for the
--- place): it comes together under the pointer, breaks up as the pointer
--- moves on and comes together again there, and fades once nothing is
--- under it.
function M.hover(_, o)
  local plate = M.body(nil, { radius = o.radius, color = o.color, size = o.size or "small", static = true })
  local node = ui.Item { anchors = { fill = true }, opacity = 0, visible = false,
    behavior = { opacity = { duration = ms("duration_short") } }, plate.node }
  local was, leaving, hiding
  morf.effect("pixel.hover." .. tostring(node), function()
    local box, key = o.at()
    if leaving then leaving:cancel() leaving = nil end
    if not box then
      if was ~= nil then
        leaving = morf.time.timer(math.floor(ms("duration_short") / 2), function()
          leaving, was = nil, nil
          node.opacity = 0
          hiding = morf.time.timer(ms("duration_short"), function() hiding = nil node.visible = false end, false)
        end, false)
      end
      return
    end
    if hiding then hiding:cancel() hiding = nil end
    key = key or true
    if was == nil then plate.arrive(box) elseif was ~= key then plate.go(box) else plate.place(box) end
    node.visible, node.opacity, was = true, 1, key
  end, { owner = node })
  return node
end

--- A press: the pressed tone down() over up() runs out in cells from
--- where it went down (fx.press), cut as a small control at radius().
function M.press(_, t, radius, down, up)
  return fx.press(t, { size = "small", radius = radius, tone = function()
    local top, under = down(), up()
    if top.a >= 0.999 or under.a >= 0.999 then return top end
    return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
  end })
end

--- Cells lit round the pointer and a pixel at each corner (fx.halo), in
--- o.ink (the accent by default).
function M.feedback(_, t, o)
  return fx.halo(t, (o or {}).ink or role("accent_fill"))
end

--- Focus: the field's line comes in cells from o.x() while o.on(), and
--- goes the same way.
function M.focus(_, node, disc, o)
  local was, running
  local CELL = 2
  morf.effect("pixel.focus." .. tostring(node), function()
    local on = o.on() == true
    if on == was then return end
    was = on
    local w, h = o.size()
    local cx = math.max(0, math.min(w, o.x()))
    local far = fx.around(cx, h / 2, w, h, CELL)
    if running then running:stop() running = nil end
    disc.shape = "pixel_burst_" .. CELL
    disc.x, disc.y, disc.width, disc.height = 0, 0, w, h
    disc.ox, disc.oy = cx, h / 2
    local d = ms(on and "duration_long" or "duration_normal")
    if d <= 0 then disc.at = on and far or 0 return end
    if on then disc.at = 0 end
    running = morf.animation.play { { node = disc, property = "at", to = on and far or 0, duration = d, easing = fx.OUT },
      on_finished = function() running = nil end }
  end, { owner = node })
end

-- Each popup's front, by its node.
local passes = setmetatable({}, { __mode = "k" })
-- The way a popup's front goes, by the side it hangs on.
local HANGS = { bottom = WAY.down, top = WAY.up, right = WAY.right, left = WAY.left }
-- Those that come from the foot of the window, and small ones.
local RISES = { toast = true, bottom_sheet = true }
local SMALL = { tooltip = true, toast = true }

--- A popup holds still and dissolves in away from what it hangs on, a
--- dialog from its middle, its first cells lit in the accent; it dissolves
--- back the same way.
function M.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  out.scale, out.scale_x, out.scale_y, out.translate_x, out.translate_y, out.opacity = 1, 1, 1, 0, 0, 1
  out.linger = ms("duration_normal") + 32
  local side = tostring(get(spec.placement) or ""):match("^%a+")
  function out.play(node, open)
    local pass = passes[node]
    if not pass then
      local o = { ink = not SMALL[widget] and role("accent_fill") or nil, open = SMALL[widget] and "duration_normal" or "duration_long",
        shut = "duration_normal", turn = RISES[widget] and WAY.up or HANGS[side] }
      if not o.turn then o.from = function(w, h) return w / 2, h / 2 end end
      pass = fx.dissolve(node, o)
      passes[node] = pass
    end
    pass.play(open)
  end
  return out
end

--- A dialog's ground as it rests: it dissolves in, not poured.
function M.pour(_, _, spec, o)
  o.plain.opacity = 1
  if spec.pour and spec.pour.content then spec.pour.content.opacity = 1 end
  return ui.Item { anchors = { fill = true }, o.plain }
end

--- Content revealed: with o.edge = "top", the control's far edge frays
--- into cells while it moves; otherwise the part under the o.header px
--- header dissolves in downward, and out upward.
function M.reveal(_, t, node, o)
  o = o or {}
  local H, was = o.header or 0, t.expanded == true
  local mask, running, settling
  local function clear()
    if running then local r = running running = nil r:stop() end
    if settling then settling:cancel() settling = nil end
    fx.clear(node, mask)
    mask = nil
  end
  local owner = ui.Item { on_destroyed = clear }
  if o.edge == "top" then
    local last, cut
    morf.effect("pixel.reveal.edge." .. tostring(owner), function()
      local open, now = t.expanded == true, node.layout_height or 0
      if open ~= was then was, last = open, last or now end
      if last == nil or now == last or ms("duration_normal") <= 0 then last = last and now return end
      last = now
      if not mask then
        cut = fx.wipe { cell = 4, turn = WAY.down, width = 4096, height = 4096, at = 0 }
        mask = fx.field { width = 4096, height = 4096, fill_color = "#ffffff", cut }
        fx.wear(node, mask)
      end
      cut.at = now + 4
      if settling then settling:cancel() end
      settling = morf.time.timer(80, function() settling = nil last = nil clear() end, false)
    end, { owner = owner })
    return owner
  end
  morf.effect("pixel.reveal." .. tostring(owner), function()
    local now = t.expanded == true
    if now == was then return end
    was = now
    clear()
    local d = ms(now and "duration_long" or "duration_short")
    if d <= 0 or not node then return end
    local W, tall = math.max(1, node.layout_width or 0), 1200
    local reach = math.max(200, math.min(tall, (o.height and get(o.height) or 0) + 200))
    local cut = fx.wipe { cell = 4, turn = WAY.down, y = H, width = W, height = tall, at = now and 0 or reach }
    mask = fx.field { width = W, height = H + tall, fill_color = "#ffffff",
      ui.SdfShape { shape = "box", width = W, height = H }, cut }
    fx.wear(node, mask)
    running = morf.animation.play { { node = cut, property = "at", to = now and reach or 0, duration = d, easing = fx.THROUGH },
      on_finished = function() running = nil clear() end }
  end, { owner = owner })
  return owner
end

--- A drawer's leading side breaking up into cells of the accent while it
--- slides.
function M.edge(_, node, o)
  local d = o.duration or ms("duration_normal")
  if ms("duration_normal") <= 0 or (o.width or 0) <= 0 then return end
  local REACH, side = 72, o.lead_left and "left" or "right"
  local shape = fx.wipe { cell = 6, turn = o.lead_left and WAY.right or WAY.left, fuzz = REACH, anchors = { fill = true },
    at = o.opening and REACH or 0 }
  local strip = fx.field { z = 1000, width = REACH, anchors = { top = true, bottom = true, [side] = true },
    fill_color = role("accent_fill"), shape }
  ui.reparent(strip, node)
  morf.animation.play { { node = shape, property = "at", to = o.opening and 0 or REACH, duration = d, easing = fx.OUT },
    on_finished = function() ui.destroy(strip, true) end }
end

--- A page crossing over to the next cell by cell, the way the pages go,
--- behind a front lit in the accent; the two hold still, so what they
--- share does too.
function M.swap(base, t, spec, o)
  if o.duration == 0 then return base(t, spec, o) end
  local latest, running
  local function reset(node) node.translate_x, node.translate_y, node.opacity, node.scale, node.z = 0, 0, 1, 1, 0 end
  return function(from, to, direction, done)
    done = done or function() end
    latest = to
    if running then local r = running running = nil r:stop() end
    reset(to)
    local W = from and (from.layout_width or 0) > 0 and from.layout_width or to.layout_width or 0
    local H = from and (from.layout_height or 0) > 0 and from.layout_height or to.layout_height or 0
    local d = ms("duration_page")
    if d <= 0 or not from or from == to or W <= 0 or H <= 0 then
      if from and from ~= to then from.visible = false reset(from) end
      return done()
    end
    reset(from)
    to.z = 1
    local tracks, finish = fx.cross(from, to, W, H, { turn = (direction or 1) < 0 and WAY.left or WAY.right,
      ink = role("accent_fill"), duration = d, fuzz = math.max(64, W * 0.3) })
    running = morf.animation.play { { parallel = tracks }, on_finished = function()
      finish()
      if from ~= latest then from.visible = false reset(from) end
      if to == latest then to.z, running = 0, nil end
      done()
    end }
  end
end

-- Text in two layers, the words it held giving way cell by cell to the ones
-- it holds now: made from props, watched through source.
local function crossing(props, source, make)
  local function wanted() return tostring(get(source) or "") end
  local shown = wanted()
  local back = {}
  for k, v in pairs(props) do back[k] = v end
  props.text, back.text, back.accessible_hidden = shown, "", true
  back.x, back.y, back.id, back.visible, back.anchors = nil, nil, nil, false, { fill = true }
  local holder = { x = props.x, y = props.y, anchors = props.anchors, width = props.width, height = props.height,
    visible = props.visible, opacity = props.opacity, layout = props.layout }
  props.x, props.y, props.visible, props.opacity, props.layout = nil, nil, nil, nil, nil
  props.anchors = (props.width ~= nil or props.anchors and props.anchors.fill) and { fill = props.height ~= nil or nil } or nil
  local front, ghost = make(props), make(back)
  if holder.width == nil then holder.width = function() return front.layout_width or 0 end end
  if holder.height == nil then holder.height = function() return front.layout_height or 0 end end
  local node = ui.Item(holder)
  ui.reparent(ghost, node)
  ui.reparent(front, node)
  local running, finish
  morf.effect("pixel.words." .. tostring(node), function()
    local now = wanted()
    if now == shown then return end
    if running then local r = running running = nil r:stop() end
    if finish then finish() finish = nil end
    ghost.text, front.text = shown, now
    local first = shown == ""
    shown = now
    local W, H = node.layout_width or 0, node.layout_height or 0
    local d = ms("duration_normal")
    if d <= 0 or first or W <= 0 or H <= 0 then ghost.visible = false return end
    ghost.visible = true
    local tracks
    tracks, finish = fx.cross(ghost, front, math.max(W, 8), math.max(H, 8), { turn = WAY.down, cell = H >= 24 and 3 or 2,
      duration = d, fuzz = H * 0.8 })
    running = morf.animation.play { { parallel = tracks }, on_finished = function()
      running = nil
      if finish then finish() finish = nil end
      ghost.visible = false
    end }
  end, { owner = node })
  return node
end

--- Digits (o.text, a binding) crossing over cell by cell as they change,
--- the ones that stay holding still. o.width, o.height, o.align,
--- o.font_size, o.font_weight, o.color. Returns the node and drawn().
function M.morph(_, o)
  local tokens = require("lib.kit.tokens")
  local face = tokens.type("numeric") or tokens.type("body") or {}
  local fs = o.font_size or face.size or 14
  local function value() return tostring(o.text() or "") end
  local function height() return get(o.height) or math.ceil(fs * 1.3) end
  local text = crossing({ font_family = face.family, font_size = fs, font_weight = o.font_weight or 400,
    color = o.color or tokens.color("window_fg"), width = o.width, height = height,
    vertical_alignment = "center", horizontal_alignment = o.align or "left" }, value,
    function(props) return ui.Text(tokens.fit_text(props) or props) end)
  return ui.Item { width = o.width, height = height, text }, function() return value() ~= "" end
end

--- Text (props as draw.text's) whose new words cross over the old cell
--- by cell.
function M.text_morph(_, props)
  local installed = require("kit")
  return crossing(props, props.text, installed.draw and installed.draw.text or ui.Text)
end

-- A spinner's pixels round their ring, clockwise from the top left.
local RING = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 2, 1 }, { 2, 2 }, { 1, 2 }, { 0, 2 }, { 0, 1 } }

--- A spinner, size across in color (the accent): eight pixels in a
--- ring, a run of them lit that chases round it a pixel at a time.
--- props.active() runs it.
function M.busy(_, size, color, props)
  props = props or {}
  local active = props.active or function() return true end
  color = color or role("accent_fill")
  local gap = math.max(1, math.floor(size / 10))
  local px = math.max(2, math.floor((size - 2 * gap) / 3))
  local inset = math.floor((size - 3 * px - 2 * gap) / 2)
  local cells = { anchors = { fill = true }, fill_color = color }
  for i, at in ipairs(RING) do
    cells[i] = ui.SdfShape { shape = "box", x = inset + at[1] * (px + gap), y = inset + at[2] * (px + gap), width = px, height = px,
      opacity = i <= 4 and 0.25 * i or 0.15 }
  end
  local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
    visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading",
    fx.field(cells) }
  local beat = ms("duration_long") * 2.4
  if beat <= 0 then return node end
  local tracks = {}
  for i = 1, #RING do
    local keys = {}
    for k = 0, #RING do
      local behind = (k - i) % #RING
      keys[#keys + 1] = { at = k / #RING, value = behind == 0 and 1 or (behind <= 4 and 1 - behind * 0.2 or 0.15), easing = "steps(1)" }
    end
    tracks[i] = { node = cells[i], property = "opacity", duration = beat, keyframes = keys }
  end
  local running
  morf.effect("pixel.spinner." .. tostring(node), function()
    local on = active() and (props.visible == nil or get(props.visible) ~= false)
    if on and not running then running = morf.animation.play { loops = "forever", { parallel = tracks } }
    elseif not on and running then running:stop() running = nil end
  end, { owner = node })
  return node
end

--- A busy bar's cloud of pixels crossing it. Returns the node and its
--- tracks.
function M.busy_bar(_, W, th, color)
  local fuzz = math.max(24, W * 0.3)
  local cloud = fx.wipe { cell = th >= 6 and 3 or 2, turn = WAY.right, fuzz = fuzz, band = fuzz * 0.6, at = 0, width = W, height = th }
  local node = ui.Item { anchors = { fill = true }, fx.field { anchors = { fill = true }, fill_color = color, cloud } }
  return node, { { node = cloud, property = "at", from = 0, to = fx.across(0, W, th, fuzz) + fuzz * 0.6,
    duration = math.max(1, ms("duration_long") * 4), easing = "linear" } }
end

--- Nothing squashes or stretches.
function M.stretch() return nil end

--- A drawer slides on a spring that never passes its end.
function M.drawer(base, o)
  local spring = base(o)
  if type(spring) ~= "table" or not spring.stiffness then return spring end
  return require("lib.kit.motion").spring { stiffness = 420, damping_ratio = 1 }
end

--- The old look held over root (o.picture, a scrim until it shows) and
--- eaten away from the middle in large cells behind a ring of the accent;
--- o.held waits for go().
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
  local d = ms("duration_page") * 2
  if W <= 0 or H <= 0 or d <= 0 then
    finish()
    return { stop = function() end, go = function() end }
  end
  local CELL = math.min(W, H) >= 700 and 16 or 12
  local far = fx.around(W / 2, H / 2, W, H, CELL)
  local function burst(band) return fx.burst { cell = CELL, ox = W / 2, oy = H / 2, width = W, height = H, at = 0, band = band } end
  local hole, ring = burst(0), burst(CELL * 7)
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000,
    ui.Rect { anchors = { fill = true }, color = require("lib.kit.tokens").role("scrim"),
      visible = function() return picture == nil or picture.status ~= "ready" end } }
  if picture then ui.reparent(picture, cover) end
  fx.wear(cover, fx.field { width = W, height = H, fill_color = "#ffffff", hole }, true)
  local lit = fx.field { z = 100001, anchors = { fill = true }, fill_color = role("accent_fill"), ring }
  ui.reparent(cover, root)
  ui.reparent(lit, root)
  local running, started
  local function done()
    if cover then ui.destroy(cover, true) cover = nil end
    if lit then ui.destroy(lit, true) lit = nil end
    finish()
  end
  local function go()
    if started or not cover then return end
    started = true
    running = morf.animation.play { { parallel = {
      { node = hole, property = "at", to = far, duration = d, easing = fx.THROUGH },
      { node = ring, property = "at", to = far + CELL * 7, duration = d, easing = fx.THROUGH },
    } }, on_finished = function() running = nil done() end }
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end

--- A view pulled past its end runs on that far, and comes back without
--- overshoot.
function M.overscroll(_, view, o)
  return gesture.pose(view, { [o.property] = o.rest - o.offset }, o.release, settle())
end

--- Parts { node, hidden, rest, order } standing o.progress of the way
--- from hidden to rest; released, each comes o.lead + order *
--- o.stagger ms late, on_done once the last has landed.
function M.arrive(_, parts, o)
  local progress, release = o.progress or 1, o.release
  local left = #parts
  local function landed()
    left = left - 1
    if left == 0 and release.on_done then release.on_done() end
  end
  for i, part in ipairs(parts) do
    local hidden, rest, props = get(part.hidden), get(part.rest), {}
    for property, value in pairs(rest) do
      local from = hidden[property] or value
      props[property] = from + (value - from) * progress
    end
    local own = release and { velocity = release.velocity, land = release.land, on_done = landed,
      delay = (o.lead or 0) + (part.order or i - 1) * (o.stagger or 30) }
    gesture.pose(part.node, props, own, settle())
  end
  if release and #parts == 0 and release.on_done then release.on_done() end
end

for name, verb in pairs(require("skins.pixel.motion.field")) do M[name] = verb end

return M
