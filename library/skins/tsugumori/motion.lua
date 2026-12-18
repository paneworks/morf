-- The tsugumori skin's motion verbs (lib.kit.motion), halo's Tsugumori:
-- nothing is liquid. A plate snaps where it goes on the panel's curve and
-- locks four brackets onto its box; a press flashes and sends a beam
-- across; panels arrive under their unit's cover (skins.tsugumori.draw
-- .popup); a page gives way under three bands of the primary carrying its
-- register (eva's page wipe); revealed content reads in; digits decode
-- through symbols; a spinner is a turning reticle, a busy bar a hatched
-- block; a skin change is cut away by a sweeping band.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

local M = { needs_pointer = false, has_feedback = true }

local EASE, SNAP = fx.EASE, fx.SNAP
local function reduced() return require("lib.kit.appearance").reduced() end
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function get(v) if type(v) == "function" then return v() end return v end

--- A node carried from box `a` to box `b` on halo's --ts-ease, quick.
function M.travel(_, node, a, b, duration)
  local d = math.max(160, math.min(duration or 240, 260))
  local tracks = {}
  for i, property in ipairs { "x", "y", "width", "height" } do
    node[property] = a[i]
    tracks[i] = { node = node, property = property, to = b[i], duration = d, easing = EASE }
  end
  return morf.animation.play { { parallel = tracks } }
end

--- A plate of `o.color` riding `o.track` (made when not given), square,
--- edged with `o.stroke`; with `o.rail`, wears a 3 px lit line at its start,
--- anything else four brackets that lock onto it as it lands. `o.extra` ride it.
function M.body(_, o)
  local track = o.track or ui.Item { visible = o.visible }
  local radius = o.radius or 0
  local plate = ui.Rect { anchors = { fill = true }, z = -1, color = o.color,
    radius = type(radius) == "function" and function() return radius(track.layout_height or 0) end or radius,
    border_width = o.stroke and 1 or 0, border_color = o.stroke or "transparent" }
  local function is_rail() return o.rail == true or (type(o.rail) == "function" and o.rail() == true) end
  local function boxed() return not is_rail() and (track.layout_width or 0) >= 40 and (track.layout_height or 0) >= 20 end
  ui.reparent(plate, track)
  if o.rail then
    local line = ui.Rect { width = 3, anchors = { left = true, top = true, bottom = true },
      visible = type(o.rail) == "function" and o.rail or true,
      color = role("accent_fill"), shadow_color = role("accent_fill", 0.6), shadow_blur = 6 }
    ui.reparent(ui.Item { anchors = { fill = true }, clip = true, line }, track)
  end
  for _, node in ipairs(o.extra or {}) do ui.reparent(node, track) end
  local h = { track = track, node = ui.Item { anchors = { fill = true }, track } }
  local running, locking, frame, marks
  local OUT = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
  local function ensure_brackets()
    if frame then return true end
    if o.static or o.rail == true or not boxed() then return false end
    frame, marks = fx.brackets(6, 1, role("accent_fill"), 3)
    frame.visible = boxed
    frame.opacity = 0
    ui.reparent(frame, track)
    return true
  end
  local function lock(delay)
    if not ensure_brackets() then return end
    if locking then locking:stop() end
    local tracks = { { node = frame, property = "opacity", duration = 260, delay = delay, keyframes = {
      { at = 0, value = 0 }, { at = 0.3, value = 1 }, { at = 0.7, value = 1 }, { at = 1, value = 0 } } } }
    for i, mark in ipairs(marks) do
      for axis, property in ipairs { "translate_x", "translate_y" } do
        local out = OUT[i][axis]
        tracks[#tracks + 1] = { node = mark, property = property, duration = 260, delay = delay, keyframes = {
          { at = 0, value = out * 8 }, { at = 0.5, value = -out, easing = EASE }, { at = 1, value = out * 2 } } }
      end
    end
    locking = morf.animation.play { { parallel = tracks }, on_finished = function() locking = nil end }
  end
  function h.place(b)
    if running then running:stop() running = nil end
    track.x, track.y, track.width, track.height = b[1], b[2], b[3], b[4]
  end
  function h.go(b, duration)
    local a = { track.x or b[1], track.y or b[2], track.width or b[3], track.height or b[4] }
    if a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] then return end
    if reduced() then return h.place(b) end
    if running then running:stop() end
    duration = math.max(160, math.min(duration or 240, 260))
    running = M.travel(nil, track, a, b, duration)
    lock(math.floor(duration * 0.55))
    return duration
  end
  return h
end

--- A plate of `o.color` put on the box `o.at()` gives (and a key for the
--- place) that reads in there (halo's ts-read: from 40 % and 5 px back, 200
--- ms), and goes a moment after nothing is under the pointer.
function M.hover(_, o)
  local plate = M.body(nil, { radius = o.radius, color = o.color, static = true })
  local node = ui.Item { anchors = { fill = true }, opacity = 0, visible = false,
    behavior = { opacity = { duration = reduced() and 0 or 120, easing = EASE } }, plate.node }
  local was, leaving, hiding, reading
  morf.effect("tsugumori.hover." .. tostring(node), function()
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
    plate.place(box)
    if was ~= key and not reduced() then
      if reading then reading:stop() end
      reading = morf.animation.play { { parallel = {
        { node = plate.track, property = "opacity", from = 0.4, to = 1, duration = 200, easing = EASE },
        { node = plate.track, property = "translate_x", from = -5, to = 0, duration = 200, easing = EASE },
      } }, on_finished = function() reading = nil end }
    end
    node.visible, node.opacity, was = true, 1, key
  end, { owner = node })
  return node
end

--- A press: the pressed tone `down()` over `up()`, a flash and a beam across
--- (fx.scan) in the primary.
function M.press(_, t, radius, down, up)
  local tone = ui.Rect { anchors = { fill = true }, radius = radius,
    color = function()
      local top, under = down(), up()
      if top.a >= 0.999 or under.a >= 0.999 then return top end
      return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
    end,
    opacity = function() return t.down and 1 or 0 end,
    behavior = { opacity = { duration = reduced() and 0 or 140, easing = EASE } } }
  return ui.Item { anchors = { fill = true }, tone, fx.scan(t, role("accent_fill")) }
end

--- halo's reticle over a control or an entry (`t` its live state):
--- brackets closing in, a glint and a wash under the pointer, a flash and a
--- beam on a press (fx.reticle), in `o.ink` and `o.wash` (the primary's by
--- default).
function M.feedback(_, t, o)
  o = o or {}
  return fx.reticle(t, o.ink or role("accent_fill"), o.wash)
end

--- Focus: `disc` opens over the field from `o.x()` on the panel's curve
--- while `o.on()`, and closes quicker.
function M.focus(_, node, disc, o)
  local was, running
  morf.effect("tsugumori.focus." .. tostring(node), function()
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
      tracks[#tracks + 1] = { node = disc, property = property, to = value, duration = on and 220 or 120,
        easing = on and EASE or "in_quad" }
    end
    running = morf.animation.play { { parallel = tracks } }
  end, { owner = node })
end

--- A popup holds still as it comes and goes: the skin's popups arrive
--- under their cover instead, and stay `linger` ms on the way out.
function M.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  if reduced() then return out end
  out.scale, out.scale_x, out.scale_y, out.translate_x, out.translate_y, out.opacity = 1, 1, 1, 0, 0, 1
  out.linger = 260
  return out
end

--- A dialog's ground as it rests: it arrives with its cover, not poured.
function M.pour(_, _, spec, o)
  o.plain.opacity = 1
  if spec.pour and spec.pour.content then spec.pour.content.opacity = 1 end
  return ui.Item { anchors = { fill = true }, o.plain }
end

local owned_mask = setmetatable({}, { __mode = "k" })

--- Content revealed: with `o.edge = "top"`, clipped at the edge the control
--- has reached with a lit line of the primary on it; otherwise the part
--- under the `o.header` px header reads in (200 ms) or cuts out (90).
function M.reveal(_, t, node, o)
  o = o or {}
  local cleanup
  local owner = ui.Item { on_destroyed = function() if cleanup then cleanup() end end }
  if o.edge == "top" then
    local last, settle, cut, line, mask
    local was_open, armed = t.expanded == true, false
    local function clear()
      if settle then settle:cancel() settle = nil end
      cut = nil
      if mask and owned_mask[node] == mask then owned_mask[node] = nil pcall(function() node.mask = nil end) end
      mask = nil
      if line then pcall(ui.destroy, line, true) line = nil end
    end
    cleanup = clear
    morf.effect("tsugumori.reveal.edge." .. tostring(owner), function()
      local open = t.expanded == true
      local now = node.layout_height or 0
      if open ~= was_open then
        was_open = open
        armed = true
      end
      if last == nil then last = now return end
      if not armed or now == last or reduced() then last = now return end
      last = now
      if not cut then
        cut = ui.Rect { width = 4096, color = "#ffffff" }
        mask = ui.Item { width = 4096, height = 4096, cut }
        owned_mask[node] = mask
        node.mask = mask
        line = ui.Rect { z = 1000, height = 2, anchors = { left = true, right = true }, color = role("accent_fill"),
          shadow_color = role("accent_fill", 0.7), shadow_blur = 6 }
        ui.reparent(line, node)
      end
      cut.height = math.max(0, now - 1)
      line.y = math.max(0, now - 2)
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
  morf.effect("tsugumori.reveal." .. tostring(owner), function()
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
    running = morf.animation.play { { node = part, property = "opacity", duration = now and 200 or 90,
      keyframes = now and { { at = 0, value = 0 }, { at = 0.01, value = 0.4 }, { at = 1, value = 1, easing = EASE } }
        or { { at = 0, value = 1 }, { at = 1, value = 0 } } },
      on_finished = function()
        running = nil
        if owned_mask[node] == mask then owned_mask[node] = nil node.mask = nil end
        if active_mask == mask then active_mask = nil end
      end }
  end, { owner = owner })
  return owner
end

--- A drawer's edge: a lit line of the primary rides its leading side.
function M.edge(_, node, o)
  if reduced() or (o.width or 0) <= 0 then return end
  local line = ui.Rect { z = 1000, width = 2, anchors = { top = true, bottom = true, [o.lead_left and "left" or "right"] = true },
    color = role("accent_fill"), shadow_color = role("accent_fill", 0.7), shadow_blur = 8, opacity = o.opening and 1 or 0 }
  ui.reparent(line, node)
  morf.animation.play { { node = line, property = "opacity", to = o.opening and 0 or 1, duration = o.duration or 240,
    easing = o.opening and "in_quad" or EASE }, on_finished = function() ui.destroy(line, true) end }
end

-- The page cover in three bands, 15 ms apart (eva's page wipe): covering in
-- 140 ms, uncovering in 220.
local SLICES, SLICE_STEP, COVER, REVEAL = 3, 15, 140, 220

--- A page giving way under eva's Tsugumori page wipe: three bands of the
--- primary cover the old one from the left, a register naming the new one
--- on them; under them the pages change, and the bands go on off to the
--- right with a flash bar and a glow leading.
function M.swap(base, t, spec, o)
  if o.duration == 0 then return base(t, spec, o) end
  local latest, running, generation = nil, nil, 0
  local function reset(node) node.translate_x, node.translate_y, node.opacity, node.scale, node.z = 0, 0, 1, 1, 0 end
  local function register()
    local name = tostring(get(t.title) or t.current or "")
    local index = 0
    for i, page in ipairs(type(spec.pages) == "table" and spec.pages or {}) do
      local key = type(page) == "table" and (page.name or page.key) or page
      if key == t.current then index = i end
    end
    return ("%02d / %s"):format(index, name:upper())
  end
  -- The bands (and, uncovering, the flash, glow and register) over `host`.
  local function bands(host, W, H, at)
    local made = {}
    for k = 0, SLICES - 1 do
      local top, bottom = math.floor(H * k / SLICES), math.floor(H * (k + 1) / SLICES)
      made[#made + 1] = ui.Rect { z = 990, x = at.x, width = at.width, y = top, height = bottom - top,
        color = role("accent_fill") }
      ui.reparent(made[#made], host)
    end
    return made
  end
  return function(from, to, _, done)
    done = done or function() end
    latest = to
    generation = generation + 1
    local mine = generation
    if running then running:stop() running = nil end
    reset(to)
    fx.claim(to)
    if reduced() or not from or from == to then
      if from and from ~= to then from.visible = false reset(from) end
      if not reduced() then fx.engage(to) end
      return done()
    end
    reset(from)
    local W, H = from.layout_width or to.layout_width or 0, from.layout_height or to.layout_height or 0
    if W <= 0 or H <= 0 then from.visible = false return done() end
    from.z, to.z, to.opacity = 1, 0, 0
    local cover = bands(from, W, H, { x = 0, width = 0 })
    local text = ui.Text { z = 993, x = 22, y = 18, height = 22, width = math.max(1, W - 44), text = register(),
      font_size = 12, letter_spacing = 2, color = role("accent_ink"), opacity = 0 }
    ui.reparent(text, from)
    local covering = { { node = text, property = "opacity", to = 0.85, duration = COVER, easing = "out_cubic" } }
    local step_in = COVER - (SLICES - 1) * SLICE_STEP
    for k, band in ipairs(cover) do
      covering[#covering + 1] = { node = band, property = "width", to = W, delay = (k - 1) * SLICE_STEP,
        duration = step_in, easing = "in_out_quint" }
    end
    running = morf.animation.play { { parallel = covering }, on_finished = function(reason)
      for _, band in ipairs(cover) do ui.destroy(band, true) end
      ui.destroy(text, true)
      if reason ~= "completed" or mine ~= generation then return done() end
      if from ~= latest then from.visible = false reset(from) end
      to.opacity, to.z = 1, 1
      fx.engage(to)
      local slices = bands(to, W, H, { x = 0, width = W })
      local flash = ui.Rect { z = 992, width = 4, height = H, color = role("ink"), opacity = 0 }
      local glow = ui.Rect { z = 991, x = -12, width = 16, height = H, color = role("accent_soft"), opacity = 0 }
      local tag = ui.Text { z = 993, x = 22, y = 18, height = 22, width = math.max(1, W - 44), text = register(),
        font_size = 12, letter_spacing = 2, color = role("accent_ink"), opacity = 0.85 }
      for _, node in ipairs { flash, glow, tag } do ui.reparent(node, to) end
      local step_out = REVEAL - (SLICES - 1) * SLICE_STEP
      local revealing = {
        { node = tag, property = "opacity", to = 0, duration = 100, easing = "out_cubic" },
        { node = tag, property = "x", to = W + 22, duration = REVEAL, easing = "out_expo" },
        { node = flash, property = "x", to = W, duration = REVEAL, easing = "out_expo" },
        { node = glow, property = "x", to = W - 12, duration = REVEAL, easing = "out_expo" },
        { node = glow, property = "opacity", duration = REVEAL, keyframes = {
          { at = 0, value = 0 }, { at = 0.12, value = 0.22 }, { at = 0.68, value = 0.17 }, { at = 1, value = 0 } } },
        { node = flash, property = "opacity", duration = REVEAL, keyframes = {
          { at = 0, value = 0 }, { at = 0.12, value = 0.9 }, { at = 0.68, value = 0.72 }, { at = 1, value = 0 } } },
      }
      for k, band in ipairs(slices) do
        local delay = (k - 1) * SLICE_STEP
        revealing[#revealing + 1] = { node = band, property = "x", to = W, delay = delay, duration = step_out,
          easing = "out_expo" }
        revealing[#revealing + 1] = { node = band, property = "width", to = 0, delay = delay, duration = step_out,
          easing = "out_expo" }
      end
      running = morf.animation.play { { parallel = revealing }, on_finished = function()
        for _, node in ipairs(slices) do ui.destroy(node, true) end
        for _, node in ipairs { flash, glow, tag } do ui.destroy(node, true) end
        if mine == generation then running = nil if to == latest then to.z = 0 end end
        done()
      end }
    end }
  end
end

local SYMBOLS = "!<>-_/[]{}=+*^?#"
--- Digits that decode as they change (halo's title decode): each place runs
--- through symbols every 40 ms and settles on its new digit from the
--- seventh step, left to right. Returns the node and `drawn()`.
function M.morph(_, o)
  local tokens = require("lib.kit.tokens").all()
  local fs = o.font_size or (tokens.size and tokens.size.normal) or 14
  local function value() return tostring(o.text() or "") end
  local function height() return get(o.height) or math.ceil(fs * 1.3) end
  local shown = morf.signal("tsugumori.digits." .. tostring(o), value())
  local text = ui.Text { text = function() return shown:get() end, font_family = tokens.font, font_size = fs,
    font_weight = o.font_weight or 400, color = o.color or role("ink"), width = o.width, height = height,
    vertical_alignment = "center", horizontal_alignment = o.align or "left" }
  local node = ui.Item { width = o.width, height = height, text }
  local was, timer, seed = nil, nil, 0
  morf.effect("tsugumori.digits." .. tostring(node), function()
    local now = value()
    if was == nil or was == "" or now == was or reduced() then was = now shown:set(now) return end
    was = now
    if timer then timer:cancel() timer = nil end
    local step = 0
    local function tick()
      step = step + 1
      local out = {}
      for i = 1, #now do
        if step >= 6 + i then out[i] = now:sub(i, i)
        else
          seed = (seed * 1103515245 + 12345) % 2147483648
          local k = seed % #SYMBOLS + 1
          out[i] = SYMBOLS:sub(k, k)
        end
      end
      shown:set(table.concat(out))
      if step >= 6 + #now then timer = nil return end
      timer = morf.time.timer(40, tick, false)
    end
    tick()
  end, { owner = node })
  return node, function() return value() ~= "" end
end

--- A spinner as a reticle, `size` across in `color` (the primary): four
--- brackets that turn a quarter on the snap every 600 ms, breathing in as
--- they go. `props.active()` runs it.
function M.busy(_, size, color, props)
  props = props or {}
  local active = props.active or function() return true end
  color = color or role("accent_fill")
  local leg = math.max(3, math.floor(size * 0.32))
  local weight = math.max(1.5, size / 14)
  local frame, marks = fx.brackets(leg, weight, color)
  local turn = ui.Item { anchors = { fill = true }, frame }
  local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
    visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading",
    ui.Rect { anchors = { center_in = true }, width = math.max(2, size / 8), height = math.max(2, size / 8),
      color = color }, turn }
  if reduced() then return node end
  local OUT = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
  local tracks = { { node = turn, property = "rotation", duration = 600, keyframes = {
    { at = 0, value = 0 }, { at = 0.35, value = 0 }, { at = 1, value = 90, easing = SNAP } } } }
  for i, mark in ipairs(marks) do
    for axis, property in ipairs { "translate_x", "translate_y" } do
      local out = OUT[i][axis]
      tracks[#tracks + 1] = { node = mark, property = property, duration = 600, keyframes = {
        { at = 0, value = 0 }, { at = 0.5, value = -out * size * 0.08 }, { at = 1, value = 0 } } }
    end
  end
  local running
  morf.effect("tsugumori.spinner." .. tostring(node), function()
    local on = active() and (props.visible == nil or get(props.visible) ~= false)
    if on and not running then running = morf.animation.play { loops = "forever", { parallel = tracks } }
    elseif not on and running then running:stop() running = nil end
  end, { owner = node })
  return node
end

--- A busy bar's block of hatched primary, a quarter of `W` long and `th`
--- tall, snapping from end to end and back. Returns the node and its tracks.
function M.busy_bar(_, W, th, color)
  local L = math.max(24, math.floor(W * 0.25))
  local block = ui.Item { x = -L, width = L, height = th,
    ui.Rect { anchors = { fill = true }, color = color, opacity = 0.35 },
    ui.Path { width = L, height = th, view_box = { 0, 0, L, th }, d = fx.hatch(L, th), fill_color = color },
    ui.Rect { width = 3, height = th, color = color } }
  local node = ui.Item { anchors = { fill = true }, clip = true, block }
  return node, { { node = block, property = "x", duration = 1400, keyframes = {
    { at = 0, value = -L }, { at = 0.5, value = W - L * 0.2, easing = EASE }, { at = 1, value = -L, easing = EASE } } } }
end

--- Nothing squashes or stretches.
function M.stretch() return nil end

--- The old look held over `root` (`o.picture`, a scrim until it shows) and
--- cut away left to right behind a band of the primary with a lit edge,
--- in 420 ms; `o.held` waits for `go()`.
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
  local BAND = math.max(48, math.floor(W * 0.12))
  local keep = ui.Rect { x = 0, width = W, height = H, color = "#ffffff" }
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local tokens = require("lib.kit.tokens")
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000,
    mask = ui.Item { width = W, height = H, keep },
    ui.Rect { anchors = { fill = true }, color = tokens.role("scrim"),
      visible = function() return picture == nil or picture.status ~= "ready" end } }
  if picture then ui.reparent(picture, cover) end
  local band = ui.Item { z = 100001, x = -BAND, width = BAND, height = H,
    ui.Rect { anchors = { fill = true }, color = role("accent_fill") },
    ui.Rect { x = BAND - 3, width = 3, height = H, color = role("accent_ink"),
      shadow_color = role("accent_fill", 0.8), shadow_blur = 8 } }
  ui.reparent(cover, root)
  ui.reparent(band, root)
  local running, started
  local function done()
    if cover then ui.destroy(cover, true) cover = nil end
    if band then ui.destroy(band, true) band = nil end
    finish()
  end
  local function go()
    if started or not cover then return end
    started = true
    running = morf.animation.play { { parallel = {
      { node = band, property = "x", to = W, duration = 420, easing = EASE },
      { node = keep, property = "x", to = W + BAND, duration = 420, easing = EASE },
    } }, on_finished = function() running = nil done() end }
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end

return M
