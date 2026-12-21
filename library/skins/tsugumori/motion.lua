-- The tsugumori skin's motion verbs (lib.kit.motion), halo's Tsugumori on
-- distance fields (skins.tsugumori.fx): nothing is liquid and nothing
-- glides; everything moves in held steps on the tokens' durations. A plate
-- jumps where it goes and four brackets lock onto it; under the pointer a
-- control's brackets meet in its middle and travel out to its corners; a
-- press flashes and covers it from where it went down; a popup boots in
-- (skins.tsugumori.draw.popup); a page gives way under three bands of the
-- primary carrying its register; revealed content reads in; digits and
-- words decode through symbols; a spinner is a turning reticle, a busy bar
-- a run of blocks; a skin change is cut away by a sweeping band. The field
-- verbs are skins.tsugumori.motion.field's.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")
local gesture = require("lib.kit.gesture")

local M = { needs_pointer = false, has_feedback = true }

local ms, stepped, OUTWARD = fx.ms, fx.stepped, fx.OUTWARD
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function get(v) if type(v) == "function" then return v() end return v end
--- The tokens' stepped tween, `name`'s duration long.
local function held(name, steps) return { duration = ms(name or "duration_normal"), easing = stepped(steps) } end

--- A node carried from box `a` to box `b` in held steps, never slower
--- than the normal duration.
function M.travel(_, node, a, b, duration)
  local d = math.max(ms("duration_short"), math.min(duration or ms("duration_normal"), ms("duration_normal")))
  local tracks = {}
  for i, property in ipairs { "x", "y", "width", "height" } do
    node[property] = a[i]
    tracks[i] = { node = node, property = property, to = b[i], duration = d, easing = stepped() }
  end
  return morf.animation.play { { parallel = tracks } }
end

--- A plate of `o.color` riding `o.track` (made when not given), one field
--- cut as size class `o.size` ("small"), edged in `o.stroke`; with `o.rail`
--- it wears a 3 px lit line at its start, anything else four brackets that
--- lock onto it as it lands (`lock(delay, from)`: from 8 px out, or from
--- `from(i)`). `o.extra` ride it.
function M.body(_, o)
  local track = o.track or ui.Item { visible = o.visible }
  local field = { anchors = { fill = true }, fill_color = o.color,
    fx.box({ track = track, radius = type(o.radius) == "number" and o.radius or nil }, o.size or "small") }
  if o.stroke then field.stroke_color, field.stroke_width, field.stroke_alignment = o.stroke, 1, "inside" end
  local sdf = ui.Sdf(fx.edged(field))
  local function is_rail() return o.rail == true or (type(o.rail) == "function" and o.rail() == true) end
  local rail
  if o.rail then
    local line = ui.Item { width = 3, anchors = { left = true, top = true, bottom = true },
      visible = type(o.rail) == "function" and o.rail or true }
    ui.reparent(line, track)
    rail = ui.Sdf(fx.edged { anchors = { fill = true }, fill_color = role("accent_fill"),
      glow_color = role("accent_fill", 0.6), glow_radius = 6, ui.SdfShape { shape = "box", track = line } })
  end
  for _, node in ipairs(o.extra or {}) do ui.reparent(node, track) end
  local h = { track = track, node = ui.Item { anchors = { fill = true }, sdf, rail, track } }
  local running, locking, b
  local function boxed() return not is_rail() and (track.layout_width or 0) >= 40 and (track.layout_height or 0) >= 20 end
  function h.lock(delay, from)
    if o.rail == true or not boxed() then return end
    local d = ms("duration_normal")
    if d <= 0 then return end
    if not b then
      b = fx.brackets { leg = 6, weight = 1, ink = role("accent_fill"), gap = 2, reach = 8 }
      ui.reparent(b.node, track)
    end
    if locking then locking:stop() end
    b.node.visible, b.node.opacity = true, 0
    from = from or function(i) return OUTWARD[i][1] * 8, OUTWARD[i][2] * 8 end
    local tracks = fx.travel(b, from, d, 3, delay)
    tracks[#tracks + 1] = fx.timed { node = b.node, property = "opacity", duration = 2 * d, delay = delay, keyframes = {
      { at = 0, value = 1 }, { at = 0.7, value = 1 }, { at = 1, value = 0, easing = stepped(3) } } }
    locking = morf.animation.play { { parallel = tracks }, on_finished = function(reason)
      locking = nil
      if reason == "completed" then b.node.visible = false end
    end }
  end
  function h.place(box)
    if running then running:stop() running = nil end
    track.x, track.y, track.width, track.height = box[1], box[2], box[3], box[4]
  end
  function h.go(box, duration)
    local a = { track.x or box[1], track.y or box[2], track.width or box[3], track.height or box[4] }
    if a[1] == box[1] and a[2] == box[2] and a[3] == box[3] and a[4] == box[4] then return end
    if ms("duration_normal") <= 0 then return h.place(box) end
    if running then running:stop() end
    duration = math.max(ms("duration_short"), math.min(duration or ms("duration_normal"), ms("duration_normal")))
    running = M.travel(nil, track, a, box, duration)
    if not o.static then h.lock(math.floor(duration * 0.55)) end
    return duration
  end
  return h
end

--- A plate of `o.color` put on the box `o.at()` gives (and a key for the
--- place); at each new place it reads in over three steps while four
--- brackets meet in its middle and travel out to its corners; it goes a
--- moment after nothing is under the pointer.
function M.hover(_, o)
  local plate = M.body(nil, { radius = o.radius, color = o.color, size = o.size or "small", static = true })
  local node = ui.Item { anchors = { fill = true }, opacity = 0, visible = false,
    behavior = { opacity = held("duration_short", 3) }, plate.node }
  local was, leaving, hiding, reading
  morf.effect("tsugumori.hover." .. tostring(node), function()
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
    plate.place(box)
    if was ~= key and ms("duration_normal") > 0 then
      if reading then reading:stop() end
      reading = morf.animation.play { { node = plate.track, property = "opacity", from = 0.4, to = 1,
        duration = ms("duration_normal"), easing = stepped(3) }, on_finished = function() reading = nil end }
      plate.lock(0, function(i) return fx.middle(i, box[3], box[4], 6, 2) end)
    end
    node.visible, node.opacity, was = true, 1, key
  end, { owner = node })
  return node
end

--- A press: the pressed tone `down()` over `up()` covers the control from
--- where it went down in held steps, under a flash of the primary
--- (fx.press), cut as a small control at `radius()`.
function M.press(_, t, radius, down, up)
  return fx.press(t, { size = "small", radius = radius, ink = role("accent_fill"),
    tone = function()
      local top, under = down(), up()
      if top.a >= 0.999 or under.a >= 0.999 then return top end
      return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
    end })
end

--- halo's reticle over a control or an entry (`t` its live state): a wash,
--- brackets travelling out to its corners and a glint under the pointer
--- (fx.reticle), in `o.ink` and `o.wash` (the primary's by default).
function M.feedback(_, t, o)
  o = o or {}
  return fx.reticle(t, o.ink or role("accent_fill"), o.wash)
end

--- Focus: `disc` opens over the field from `o.x()` in held steps while
--- `o.on()`, and closes in fewer.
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
    local d = ms(on and "duration_normal" or "duration_short")
    if d <= 0 then disc.x, disc.y, disc.width, disc.height = cx - D / 2, h / 2 - D / 2, D, D return end
    if on then disc.x, disc.y, disc.width, disc.height = cx, h / 2, 0, 0 end
    local tracks = {}
    for property, value in pairs { x = cx - D / 2, y = h / 2 - D / 2, width = D, height = D } do
      tracks[#tracks + 1] = { node = disc, property = property, to = value, duration = d, easing = stepped(on and 4 or 2) }
    end
    running = morf.animation.play { { parallel = tracks } }
  end, { owner = node })
end

-- Each popup's boot pass, by its node.
local passes = setmetatable({}, { __mode = "k" })
-- Those that open from a band across their middle instead.
local QUIET = { tooltip = true, toast = true }

--- A popup holds still as it comes and goes and boots in instead
--- (fx.boot): its outline traces itself in under a withdrawing shutter of
--- scanlines and brackets lock onto its corners; a tooltip or a toast
--- opens from a band across its middle (fx.lock). It stays the long
--- duration on the way out, while the pass runs backwards.
function M.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  out.scale, out.scale_x, out.scale_y, out.translate_x, out.translate_y, out.opacity = 1, 1, 1, 0, 0, 1
  out.linger = ms("duration_long")
  function out.play(node, open)
    local pass = passes[node]
    if not pass then
      pass = QUIET[widget] and fx.lock(node)
        or fx.boot(node, { ink = role("accent_fill"), fill = require("lib.kit.tokens").color("popover_bg") })
      passes[node] = pass
    end
    pass.play(open)
  end
  return out
end

--- A dialog's ground as it rests: it boots in, not poured.
function M.pour(_, _, spec, o)
  o.plain.opacity = 1
  if spec.pour and spec.pour.content then spec.pour.content.opacity = 1 end
  return ui.Item { anchors = { fill = true }, o.plain }
end

local owned_mask = setmetatable({}, { __mode = "k" })
local function set_mask(node, mask) owned_mask[node] = mask node.mask = mask end
local function clear_mask(node, mask)
  if mask and owned_mask[node] == mask then owned_mask[node] = nil pcall(function() node.mask = nil end) end
end

--- Content revealed: with `o.edge = "top"`, cut at the edge the control has
--- reached with a lit line of the primary on it; otherwise the part under
--- the `o.header` px header reads in over three steps, or goes in one.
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
      clear_mask(node, mask)
      mask = nil
      if line then pcall(ui.destroy, line, true) line = nil end
    end
    cleanup = clear
    morf.effect("tsugumori.reveal.edge." .. tostring(owner), function()
      local open = t.expanded == true
      local now = node.layout_height or 0
      if open ~= was_open then was_open, armed = open, true end
      if last == nil then last = now return end
      if not armed or now == last or ms("duration_normal") <= 0 then last = now return end
      last = now
      if not cut then
        cut = ui.SdfShape { shape = "box", width = 4096, height = 0 }
        mask = ui.Sdf { width = 4096, height = 4096, fill_color = "#ffffff", cut }
        set_mask(node, mask)
        line = ui.Sdf(fx.edged { z = 1000, height = 2, anchors = { left = true, right = true },
          fill_color = role("accent_fill"), glow_color = role("accent_fill", 0.7), glow_radius = 6,
          ui.SdfShape { shape = "box", anchors = { fill = true } } })
        ui.reparent(line, node)
      end
      cut.height = math.max(0, now - 1)
      line.y = math.max(0, now - 2)
      if settle then settle:cancel() end
      settle = morf.time.timer(math.floor(ms("duration_short") / 2), function() armed = false clear() end, false)
    end, { owner = owner })
    return owner
  end
  local H, was = o.header or 0, t.expanded == true
  local active_mask, running
  cleanup = function()
    if running then running:stop() running = nil end
    clear_mask(node, active_mask)
    active_mask = nil
  end
  morf.effect("tsugumori.reveal." .. tostring(owner), function()
    local now = t.expanded == true
    if now == was then return end
    was = now
    if ms("duration_normal") <= 0 or not node then return end
    if running then running:stop() running = nil end
    local part = ui.SdfShape { shape = "box", anchors = { fill = true, top_margin = H }, opacity = now and 0 or 1 }
    local mask = ui.Sdf { anchors = { fill = true }, fill_color = "#ffffff",
      ui.SdfShape { shape = "box", anchors = { left = true, right = true, top = true }, height = H }, part }
    active_mask = mask
    set_mask(node, mask)
    running = morf.animation.play { { node = part, property = "opacity", to = now and 1 or 0,
      duration = ms(now and "duration_normal" or "duration_short"), easing = stepped(now and 3 or 1) },
      on_finished = function()
        running = nil
        clear_mask(node, mask)
        if active_mask == mask then active_mask = nil end
      end }
  end, { owner = owner })
  return owner
end

--- A drawer's edge: a lit line of the primary rides its leading side and
--- goes in held steps.
function M.edge(_, node, o)
  local d = o.duration or ms("duration_normal")
  if ms("duration_normal") <= 0 or (o.width or 0) <= 0 then return end
  local line = ui.Sdf(fx.edged { z = 1000, width = 2, opacity = o.opening and 1 or 0,
    anchors = { top = true, bottom = true, [o.lead_left and "left" or "right"] = true },
    fill_color = role("accent_fill"), glow_color = role("accent_fill", 0.7), glow_radius = 8,
    ui.SdfShape { shape = "box", anchors = { fill = true } } })
  ui.reparent(line, node)
  morf.animation.play { { node = line, property = "opacity", to = o.opening and 0 or 1, duration = d,
    easing = stepped(3) }, on_finished = function() ui.destroy(line, true) end }
end

-- The page cover's bands.
local SLICES = 3

--- A page giving way under eva's Tsugumori page wipe: three bands of the
--- primary (one field) cover the old one from the left a step apart, a
--- register naming the new one on them; under them the pages change, and
--- the bands go on off to the right behind a lit edge.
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
  -- The bands over `host`, `W` x `H`, each `width` wide from `x`; with
  -- `lit`, a lit edge rides ahead of them.
  local function bands(host, W, H, x, width, lit)
    local layers = {}
    local field = { z = 990, anchors = { fill = true }, fill_color = role("accent_fill") }
    for k = 0, SLICES - 1 do
      local top, bottom = math.floor(H * k / SLICES), math.floor(H * (k + 1) / SLICES)
      layers[#layers + 1] = ui.SdfShape { shape = "box", x = x, width = width, y = top, height = bottom - top }
      field[#field + 1] = layers[#layers]
    end
    if lit then
      layers.lit = ui.SdfShape { shape = "box", x = 0, width = 4, y = 0, height = H, opacity = 0 }
      field.glow_color, field.glow_radius = role("accent_soft"), 12
      field[#field + 1] = layers.lit
    end
    local node = ui.Sdf(fx.edged(field))
    ui.reparent(node, host)
    return node, layers
  end
  local function tag(host, W, opacity)
    local text = ui.Text { z = 993, x = 22, y = 18, height = 22, width = math.max(1, W - 44), text = register(),
      font_size = 12, letter_spacing = 2, color = role("accent_ink"), opacity = opacity }
    ui.reparent(text, host)
    return text
  end
  return function(from, to, _, done)
    done = done or function() end
    latest = to
    generation = generation + 1
    local mine = generation
    if running then running:stop() running = nil end
    reset(to)
    fx.claim(to)
    local cover, reveal = ms("duration_short"), ms("duration_normal")
    if cover <= 0 or not from or from == to then
      if from and from ~= to then from.visible = false reset(from) end
      if cover > 0 then fx.engage(to) end
      return done()
    end
    reset(from)
    local W, H = from.layout_width or to.layout_width or 0, from.layout_height or to.layout_height or 0
    if W <= 0 or H <= 0 then from.visible = false return done() end
    from.z, to.z, to.opacity = 1, 0, 0
    local step = math.floor(cover / (SLICES + 2))
    local over, layers = bands(from, W, H, 0, 0)
    local text = tag(from, W, 0)
    local covering = { { node = text, property = "opacity", to = 0.85, duration = cover, easing = stepped(3) } }
    for k, band in ipairs(layers) do
      covering[#covering + 1] = { node = band, property = "width", to = W, delay = (k - 1) * step,
        duration = cover - (SLICES - 1) * step, easing = stepped() }
    end
    running = morf.animation.play { { parallel = covering }, on_finished = function(reason)
      ui.destroy(over, true)
      ui.destroy(text, true)
      if reason ~= "completed" or mine ~= generation then return done() end
      if from ~= latest then from.visible = false reset(from) end
      to.opacity, to.z = 1, 1
      fx.engage(to)
      local under, slices = bands(to, W, H, 0, W, true)
      local register_tag = tag(to, W, 0.85)
      local revealing = {
        { node = register_tag, property = "opacity", to = 0, duration = math.floor(reveal / 2), easing = stepped(2) },
        { node = register_tag, property = "x", to = W + 22, duration = reveal, easing = stepped() },
        { node = slices.lit, property = "x", to = W, duration = reveal, easing = stepped() },
        { node = slices.lit, property = "opacity", duration = reveal, keyframes = {
          { at = 0, value = 0 }, { at = 0.12, value = 0.9 }, { at = 0.68, value = 0.72 }, { at = 1, value = 0 } } },
      }
      for k, band in ipairs(slices) do
        local delay = (k - 1) * step
        revealing[#revealing + 1] = { node = band, property = "x", to = W, delay = delay,
          duration = reveal - (SLICES - 1) * step, easing = stepped() }
        revealing[#revealing + 1] = { node = band, property = "width", to = 0, delay = delay,
          duration = reveal - (SLICES - 1) * step, easing = stepped() }
      end
      running = morf.animation.play { { parallel = revealing }, on_finished = function()
        ui.destroy(under, true)
        ui.destroy(register_tag, true)
        if mine == generation then running = nil if to == latest then to.z = 0 end end
        done()
      end }
    end }
  end
end

local SYMBOLS = "!<>-_/[]{}=+*^?#"
-- Text `value()` shown through `shown` (a signal): on each change every
-- place runs through symbols a step at a time and settles on its new
-- character from the seventh step, left to right; at once with motion
-- reduced. Watched by an effect owned by `owner`.
local function decoding(owner, value, shown)
  local was, timer, seed = nil, nil, 0
  morf.effect("tsugumori.decode." .. tostring(owner), function()
    local now = value()
    local tick_ms = math.floor(ms("duration_short") / 4)
    if was == nil or was == "" or now == was or tick_ms <= 0 then was = now shown:set(now) return end
    was = now
    if timer then timer:cancel() timer = nil end
    local step, n = 0, utf8.len(now) or #now
    local function tick()
      step = step + 1
      local out, i = {}, 0
      for _, code in utf8.codes(now) do
        i = i + 1
        if step >= 6 + i or code == 32 then out[i] = utf8.char(code)
        else
          seed = (seed * 1103515245 + 12345) % 2147483648
          local k = seed % #SYMBOLS + 1
          out[i] = SYMBOLS:sub(k, k)
        end
      end
      shown:set(table.concat(out))
      if step >= 6 + n then timer = nil return end
      timer = morf.time.timer(tick_ms, tick, false)
    end
    tick()
  end, { owner = owner })
end

--- Digits that decode as they change (halo's title decode). Returns the
--- node and `drawn()`.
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
  decoding(node, value, shown)
  return node, function() return value() ~= "" end
end

--- Text in the kit's face that decodes into each new value as digits do.
--- Returns the node.
function M.text_morph(_, props)
  local source = props.text
  local function value() return tostring(get(source) or "") end
  local shown = morf.signal("tsugumori.words." .. tostring(props), value())
  props.text = function() return shown:get() end
  local ok, kit = pcall(require, "kit")
  local node = (ok and type(kit) == "table" and kit.draw and kit.draw.text or ui.Text)(props)
  decoding(node, value, shown)
  return node
end

--- A spinner as a reticle, `size` across in `color` (the primary): four
--- brackets round a block, one field, that turn a quarter in two held steps
--- each long beat and close in as they go. `props.active()` runs it.
function M.busy(_, size, color, props)
  props = props or {}
  local active = props.active or function() return true end
  color = color or role("accent_fill")
  local leg = math.max(3, math.floor(size * 0.32))
  local b = fx.brackets { leg = leg, weight = math.max(1.5, size / 14), ink = color, seam = 2 }
  local dot = math.max(2, math.floor(size / 8))
  ui.reparent(ui.SdfShape { shape = "box", anchors = { center_in = true }, width = dot, height = dot }, b.field)
  local turn = ui.Item { anchors = { fill = true }, b.node }
  local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
    visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading", turn }
  local beat = ms("duration_long") * 2
  if beat <= 0 then return node end
  local tracks = { { node = turn, property = "rotation", duration = beat, keyframes = {
    { at = 0, value = 0 }, { at = 0.4, value = 0 }, { at = 1, value = 90, easing = stepped(2) } } } }
  for i, corner in ipairs(b.corners) do
    for axis, property in ipairs { "translate_x", "translate_y" } do
      tracks[#tracks + 1] = { node = corner, property = property, duration = beat, keyframes = {
        { at = 0, value = 0 }, { at = 0.5, value = -OUTWARD[i][axis] * size * 0.08, easing = stepped(2) },
        { at = 1, value = 0, easing = stepped(2) } } }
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

--- A busy bar's run of blocks of the primary, a quarter of `W` long and
--- `th` tall, one field of repeated cells, hopping from end to end and
--- back. Returns the node and its tracks.
function M.busy_bar(_, W, th, color)
  local L = math.max(24, math.floor(W * 0.25))
  local block = ui.SdfShape { shape = "box", x = -L, width = L, height = th, repeat_cell = math.max(3, th),
    repeat_gap = 2 }
  local node = ui.Item { anchors = { fill = true }, clip = true,
    ui.Sdf(fx.edged { anchors = { fill = true }, fill_color = color, block }) }
  local period = ms("duration_long") * 4
  return node, { { node = block, property = "x", duration = math.max(1, period), keyframes = {
    { at = 0, value = -L }, { at = 0.5, value = W - L * 0.2, easing = stepped(8) },
    { at = 1, value = -L, easing = stepped(8) } } } }
end

--- Nothing squashes or stretches.
function M.stretch() return nil end

--- A drawer settles on the base's gentle spring.
function M.drawer(base, o) return base(o) end

--- The old look held over `root` (`o.picture`, a scrim until it shows) and
--- cut away left to right in held steps behind a band of the primary that
--- glows at its edge; `o.held` waits for `go()`.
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
  local d = ms("duration_page") + ms("duration_normal")
  if W <= 0 or H <= 0 or d <= 0 then
    finish()
    return { stop = function() end, go = function() end }
  end
  local BAND = math.max(48, math.floor(W * 0.12))
  local keep = ui.SdfShape { shape = "box", x = 0, width = W, height = H }
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local tokens = require("lib.kit.tokens")
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000,
    mask = ui.Sdf { width = W, height = H, fill_color = "#ffffff", keep },
    ui.Rect { anchors = { fill = true }, color = tokens.role("scrim"),
      visible = function() return picture == nil or picture.status ~= "ready" end } }
  if picture then ui.reparent(picture, cover) end
  local slab = ui.SdfShape { shape = "box", x = -BAND, width = BAND, height = H }
  local band = ui.Sdf(fx.edged { z = 100001, anchors = { fill = true }, fill_color = role("accent_fill"),
    glow_color = role("accent_ink", 0.8), glow_radius = 8, slab })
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
      { node = slab, property = "x", to = W, duration = d, easing = stepped(8) },
      { node = keep, property = "x", to = W + BAND, duration = d, easing = stepped(8) },
    } }, on_finished = function() running = nil done() end }
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end

--- A surface swiped away: it follows the finger and dims in quarters as it
--- nears gone; let go, it goes or comes back in held steps.
function M.dismiss(_, node, o)
  local along = o.axis == "y" and "translate_y" or "translate_x"
  local gone = math.floor(math.min(1, o.progress or 0) * 4) / 4
  return gesture.pose(node, { [along] = o.offset, opacity = 1 - gone * gone }, o.release, held())
end

--- A view pulled past its end runs on that far; let go, it comes back in
--- held steps.
function M.overscroll(_, view, o)
  return gesture.pose(view, { [o.property] = o.rest - o.offset }, o.release, held())
end

--- Parts `{ node, hidden, rest, order }` standing `o.progress` of the way
--- from hidden to rest; released, each comes in held steps `o.lead` +
--- `order` * `o.stagger` ms late, `on_done` once the last has landed.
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
      delay = (o.lead or 0) + (part.order or i - 1) * (o.stagger or 35) }
    gesture.pose(part.node, props, own, held())
  end
  if release and #parts == 0 and release.on_done then release.on_done() end
end

for name, verb in pairs(require("skins.tsugumori.motion.field")) do M[name] = verb end

return M
