-- The material skin's motion verbs (lib.kit.motion), Material 3
-- Expressive and the one liquid skin: a press drops a blob of the pressed
-- tone that swells over the control and takes up two droplets through
-- round seams; the hover plate runs on with a drop of itself lagging
-- behind; menus open from 0.87 x 0.72 of themselves and dialogs grow out of
-- the press that opened them, changing shape on the way; revealed content
-- pours down behind a bulging front; pages slide a short way and fade
-- through; a new skin shows through a scalloped hole that turns and rounds
-- as it widens; the spinner morphs between soft shapes; a pulled view
-- stretches. Every duration, spring and curve is a motion token's.
local morf = require("morf")
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")

local M = { needs_pointer = false, has_feedback = true }

local FALLBACK = { effects = "spring", effects_fast = "spring_snappy", duration_page = "duration_normal",
  easing_out = "easing", easing_in = "easing", easing_spatial = "easing" }
local function tok(name)
  local tokens = require("lib.kit.tokens")
  local v = tokens.motion(name)
  if v == nil and FALLBACK[name] then v = tokens.motion(FALLBACK[name]) end
  return v
end
local function ms(name) return tonumber(tok(name)) or 0 end
local function still() return require("lib.kit.appearance").reduced() or ms("duration_short") <= 0 end
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function get(v) if type(v) == "function" then return v() end return v end
local function seam() return ((require("lib.kit.tokens").shape("seam") or {}).blend) or 16 end

--- A step of `node`'s `property` to `to` on spring token `how`, at once
--- when motion is reduced.
local function step(node, property, to, how, delay)
  local s = tok(how)
  if type(s) == "table" and (s.kind == "spring" or s.stiffness) then
    return { node = node, property = property, to = to, delay = delay,
      easing = { spring = { mass = s.mass or 1, stiffness = s.stiffness, damping = s.damping } } }
  end
  return { node = node, property = property, to = to, duration = 0 }
end

--- A cubic Bézier easing token as a function of time.
local function curve(name)
  local c = tok(name)
  if type(c) ~= "table" then return function(u) return 1 - (1 - u) ^ 3 end end
  local x1, y1, x2, y2 = c.x1 or c[1], c.y1 or c[2], c.x2 or c[3], c.y2 or c[4]
  local function at(a, b, s) return 3 * a * s * (1 - s) ^ 2 + 3 * b * s * s * (1 - s) + s ^ 3 end
  return function(u)
    local lo, hi = 0, 1
    for _ = 1, 14 do
      local mid = (lo + hi) / 2
      if at(x1, x2, mid) < u then lo = mid else hi = mid end
    end
    return at(y1, y2, (lo + hi) / 2)
  end
end

--- Keyframe tracks of `keys` ({ [node] = { [property] = { {at, value} } } }) over `d` ms,
--- each node put at its first frame.
local function tracks_of(keys, d)
  local out = {}
  for node, properties in pairs(keys) do
    for property, list in pairs(properties) do
      node[property] = list[1].value
      out[#out + 1] = { node = node, property = property, duration = d, keyframes = list }
    end
  end
  return out
end
local function key(keys, node, property, u, value)
  keys[node] = keys[node] or {}
  keys[node][property] = keys[node][property] or {}
  table.insert(keys[node][property], { at = u, value = value })
end
local function disc(shape, cx, cy, d)
  d = math.max(1e-3, d)
  shape.x, shape.y, shape.width, shape.height = cx - d / 2, cy - d / 2, d, d
end

-- --------------------------------------------------------------- flow --

local SAMPLES = 20
--- Carries `node` from box `a` to box `b` ({x, y, w, h}) in `duration`
--- ms as a liquid does: along the way it goes, the leading edge runs on
--- the spatial curve, overshooting a little, and the trailing one follows
--- a beat late on the emphasised one; across, the body thins as it
--- stretches, keeping its area, to no less than two thirds.
function M.travel(_, node, a, b, duration)
  local d = duration or ms("duration_normal")
  local lead, trail = curve("easing_spatial"), curve("easing_out")
  local dx = math.abs((b[1] + b[3] / 2) - (a[1] + a[3] / 2))
  local dy = math.abs((b[2] + b[4] / 2) - (a[2] + a[4] / 2))
  local main = dx >= dy and 1 or 2
  local across = 3 - main
  local keys = {}
  for i = 0, SAMPLES do
    local u = i / SAMPLES
    local box = {}
    for axis = 1, 2 do
      local l0, r0, l1, r1 = a[axis], a[axis] + a[axis + 2], b[axis], b[axis] + b[axis + 2]
      local forward = l1 + r1 >= l0 + r0
      local k1, k2 = lead(u), trail(math.max(0, (u - 0.18) / 0.82))
      local kl, kr = forward and k2 or k1, forward and k1 or k2
      local l, r = l0 + (l1 - l0) * kl, r0 + (r1 - r0) * kr
      box[axis], box[axis + 2] = math.min(l, r), math.abs(r - l)
    end
    local rest = a[main + 2] + (b[main + 2] - a[main + 2]) * u
    local long = box[main + 2] / math.max(1, rest)
    if long > 1 then
      local cross = box[across + 2]
      local size = math.max(cross * 0.66, cross / long)
      box[across] = box[across] + (cross - size) / 2
      box[across + 2] = size
    end
    for k, property in ipairs { "x", "y", "width", "height" } do key(keys, node, property, u, box[k]) end
  end
  return morf.animation.play { { parallel = tracks_of(keys, d) } }
end

--- The hover plate in `o.color` of `o.radius` under the box `o.at()`
--- gives ({x, y, w, h} and a key for the place; nil off them all): it runs
--- to a new place on the spatial spring while a drop of itself follows on
--- the gentle one, melted to it by the skin's seam, so it draws a neck of
--- liquid after it; it fades a beat after nothing is under the pointer and
--- is hidden then.
function M.hover(_, o)
  local lead, tail = ui.Item {}, ui.Item {}
  local function r()
    if type(o.radius) == "function" then return o.radius(lead.height or 0) end
    return o.radius or 0
  end
  local field = ui.Sdf { anchors = { fill = true }, fill_color = o.color, blend = 0,
    ui.SdfShape { shape = "box", track = lead, radius = r },
    ui.SdfShape { shape = "box", track = tail, operation = "smooth_union",
      radius = function() return math.min(tail.width or 0, tail.height or 0) / 2 end } }
  local node = ui.Item { anchors = { fill = true }, opacity = 0, visible = false,
    behavior = { opacity = tok("effects") }, field, lead, tail }
  local running, was, leaving, hiding
  local function inner(box) return { box[1] + box[3] * 0.2, box[2] + box[4] * 0.2, box[3] * 0.6, box[4] * 0.6 } end
  local function place(box)
    if running then running:stop() running = nil end
    local i = inner(box)
    lead.x, lead.y, lead.width, lead.height = box[1], box[2], box[3], box[4]
    tail.x, tail.y, tail.width, tail.height = i[1], i[2], i[3], i[4]
    field.blend = 0
  end
  local function go(box)
    if still() then return place(box) end
    if running then running:stop() end
    local i, d = inner(box), ms("duration_long")
    local steps = { { node = field, property = "blend", duration = d, keyframes = {
      { at = 0, value = 0 }, { at = 0.2, value = seam() }, { at = 0.7, value = seam() }, { at = 1, value = 0 } } } }
    for k, property in ipairs { "x", "y", "width", "height" } do
      steps[#steps + 1] = step(lead, property, box[k], "spring")
      steps[#steps + 1] = step(tail, property, i[k], "spring_gentle")
    end
    running = morf.animation.play { { parallel = steps } }
  end
  morf.effect("material.hover." .. tostring(node), function()
    local box, place_key = o.at()
    if leaving then leaving:cancel() leaving = nil end
    if not box then
      if was ~= nil then
        leaving = morf.time.timer(math.max(1, ms("duration_short") * 0.4), function()
          leaving, was = nil, nil
          node.opacity = 0
          hiding = morf.time.timer(ms("duration_short"), function() hiding = nil node.visible = false end, false)
        end, false)
      end
      return
    end
    if hiding then hiding:cancel() hiding = nil end
    place_key = place_key or true
    if was ~= nil and was ~= place_key then go(box) else place(box) end
    node.visible, node.opacity, was = true, 1, place_key
  end, { owner = node })
  return node
end

-- -------------------------------------------------------------- press --

--- A press as a blob of the pressed tone (`down()` over `up()`, so only
--- the difference is added) inside the control's corners (`radius()`): a
--- drop falls where the press went down (`t.press_x`, `t.press_y`, the
--- middle for a key's) with two droplets beside it, and swells on the
--- gentle spring past the far corner, taking them up through round
--- (circular) seams that thin as it grows; let go, it fades on the effects
--- spring while it still grows. Made at the first press, hidden at rest.
function M.press(_, t, radius, down, up)
  local holder = ui.Item { anchors = { fill = true } }
  local node, blob, drops, frame
  local function make()
    blob = ui.SdfShape { shape = "circle" }
    drops = { ui.SdfShape { shape = "circle", operation = "smooth_union" },
      ui.SdfShape { shape = "circle", operation = "smooth_union" } }
    frame = ui.SdfShape { shape = "box", operation = "intersect" }
    node = ui.Sdf { anchors = { fill = true }, visible = false, blend_profile = "circular",
      blob, drops[1], drops[2], frame,
      fill_color = function()
        local top, under = down(), up()
        if top.a >= 0.999 or under.a >= 0.999 then return top end
        return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
      end }
    ui.reparent(node, holder)
  end
  local was, growing, fading = false, nil, nil
  morf.effect("material.press." .. tostring(holder), function()
    local on = t.down == true
    if on == was then return end
    was = on
    if fading then fading:stop() fading = nil end
    if not on then
      if not node then return end
      fading = morf.animation.play { step(node, "opacity", 0, "effects"),
        on_finished = function(reason) if reason == "completed" and not was then node.visible = false end end }
      return
    end
    if growing then growing:stop() growing = nil end
    if not node then make() end
    local W, H = t.width or 0, t.height or 0
    local x, y = t.press_x or -1, t.press_y or -1
    if x < 0 or y < 0 then x, y = W / 2, H / 2 end
    local reach = 2 * math.sqrt(math.max(x, W - x) ^ 2 + math.max(y, H - y) ^ 2) + 2
    local drop = math.max(4, math.min(W, H) * 0.42)
    local side = math.min(W * 0.3, drop * 1.6)
    frame.x, frame.y, frame.width, frame.height, frame.radius = 0, 0, W, H, radius()
    node.blend, node.opacity, node.visible = drop * 0.9, 1, true
    if still() then disc(blob, x, y, reach) disc(drops[1], x, y, 0) disc(drops[2], x, y, 0) return end
    disc(blob, x, y, drop * 0.5)
    disc(drops[1], x - side, y, drop * 0.7)
    disc(drops[2], x + side, y, drop * 0.55)
    local steps = { step(node, "blend", drop * 0.3, "spring") }
    local function swell(shape, d, how)
      for property, value in pairs { x = x - d / 2, y = y - d / 2, width = d, height = d } do
        steps[#steps + 1] = step(shape, property, value, how)
      end
    end
    swell(blob, reach, "spring_gentle")
    swell(drops[1], drop * 0.3, "spring")
    swell(drops[2], drop * 0.3, "spring")
    growing = morf.animation.play { { parallel = steps } }
  end, { owner = holder })
  return holder
end

--- The blob of a press (`M.press`) over a control or an entry (`t` its live
--- state): `o.ink` (the foreground) at 12 %, inside corners of `o.radius` (12).
function M.feedback(_, t, o)
  o = o or {}
  local ink = o.ink or role("ink")
  local radius = o.radius or 12
  local blob = require("lib.kit.motion").current().press(t, function() return get(radius) end,
    function() return get(ink):alpha(0.12) end, function() return get(ink):alpha(0) end)
  return ui.Item { anchors = { fill = true }, z = 30, blob }
end

-- -------------------------------------------------------------- popup --

local ANCHORED = { popover_menu = true, popover_menu_bar = true, popover = true, dropdown = true }

--- How a popup comes in, on the skin's springs -- the snappy one for its
--- scale, the spatial one for what slides, the effects one for its
--- opacity; a menu or a popover from 0.87 x 0.72 of itself about the side
--- it hangs from, as M3 Expressive's menus open.
function M.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  local b = out.behavior or {}
  local snappy, spatial = tok("spring_snappy"), tok("spring")
  b.scale, b.scale_x, b.scale_y = snappy, snappy, snappy
  b.translate_x, b.translate_y, b.opacity = spatial, spatial, tok("effects")
  out.behavior = b
  if ANCHORED[widget] then out.gap = 4 end
  if ANCHORED[widget] and not still() then
    out.scale = 1
    out.translate_x, out.translate_y = 0, 0
    out.scale_x = function() return state.open() and 1 or 0.87 end
    out.scale_y = function() return state.open() and 1 or 0.72 end
  end
  return out
end

--- A dialog's ground grown out of the press that opened it (`spec.pour`),
--- M3's container transform as a liquid: one field of its body, which
--- travels from the press's box to its own as `M.travel` carries a node
--- while its corners turn from the press's to its own `o.radius`, and a
--- mouth left on the press melted to it by a round seam that thins as it
--- lands; its content fades in once it has, and shut, it drains back. With
--- no press it swells from its middle; as a sheet it rises from below.
function M.pour(_, t, spec, o)
  local radius, plain, frame = o.radius, o.plain, o.frame
  local pour, content = spec.pour, spec.pour.content
  local body = ui.Item {}
  local mouth = ui.SdfShape { shape = "box", operation = "smooth_union", opacity = 0 }
  local shell = ui.SdfShape { shape = "box", track = body, radius = radius }
  local field = ui.Sdf(o.dress({ visible = false, blend = 0, blend_profile = "circular", fill_color = o.color,
    shell, mouth }))
  local holder = ui.Item { anchors = { fill = true }, plain, field, body }
  local function show_plain(v)
    plain.opacity = v
    if frame then frame.opacity = v end
  end
  show_plain(0)
  content.opacity = 0
  local running, moving, token, was = nil, nil, 0, false
  local function stop()
    if running then running:stop() running = nil end
    if moving then moving:stop() moving = nil end
  end
  local function origin(b)
    if t.presented == "bottom_sheet" then return { 0, b[4] + 40, b[3], b[4] } end
    local node = pour.source() and pour.opener()
    local src = node and require("lib.kit.app").rect_in(node, holder)
    if src then return src, node end
    return { b[3] * 0.35, b[4] * 0.35, b[3] * 0.3, b[4] * 0.3 }
  end
  local function play(a, b, node, d, steps)
    stop()
    local pad = seam() * 2 + 24
    local x0, y0 = math.min(a[1], b[1]) - pad, math.min(a[2], b[2]) - pad
    field.x, field.y = x0, y0
    field.width = math.max(a[1] + a[3], b[1] + b[3]) + pad - x0
    field.height = math.max(a[2] + a[4], b[2] + b[4]) + pad - y0
    body.x, body.y, body.width, body.height = a[1], a[2], a[3], a[4]
    mouth.track = node
    mouth.radius = math.min(a[3], a[4]) / 2
    field.visible = true
    show_plain(0)
    moving = M.travel(nil, body, a, b, d)
    running = morf.animation.play { { parallel = steps } }
    token = token + 1
    return token
  end
  local function open(b)
    local a, node = origin(b)
    mouth.opacity = node and 1 or 0
    shell.radius = math.min(a[3], a[4]) / 2
    local d, wide = ms("duration_long"), seam() * 2
    local mine = play(a, b, node, d, {
      step(shell, "radius", get(radius) or 0, "spring"),
      { node = field, property = "blend", duration = d, keyframes = {
        { at = 0, value = wide }, { at = 0.45, value = wide }, { at = 1, value = 0 } } },
      { node = mouth, property = "opacity", to = 0, delay = math.floor(d * 0.25), duration = math.floor(d * 0.35) },
      { node = content, property = "opacity", to = 1, delay = math.floor(d * 0.65), duration = math.floor(d * 0.35),
        easing = tok("easing_out") } })
    morf.time.timer(d + 16, function()
      if mine ~= token then return end
      show_plain(1)
      field.visible, mouth.track = false, nil
    end, false)
  end
  local function shut(b)
    local a, node = origin(b)
    mouth.opacity = 0
    local d, wide = ms("duration_normal"), seam() * 2
    play(b, a, node, d, {
      step(shell, "radius", math.min(a[3], a[4]) / 2, "spring_snappy"),
      { node = content, property = "opacity", to = 0, duration = math.floor(d * 0.3), easing = tok("easing_in") },
      { node = field, property = "blend", duration = d, keyframes = {
        { at = 0, value = 0 }, { at = 0.5, value = wide }, { at = 1, value = wide } } },
      { node = mouth, property = "opacity", to = node and 1 or 0, delay = math.floor(d * 0.5),
        duration = math.floor(d * 0.4) },
      { node = field, property = "opacity", to = 0, delay = math.floor(d * 0.55), duration = math.floor(d * 0.45),
        easing = tok("easing_in") } })
  end
  local function size() return { 0, 0, holder.layout_width or 0, holder.layout_height or 0 } end
  morf.effect("material.dialog.pour." .. tostring(field), function()
    local now = t.open == true
    local b = size()
    if now == was or b[3] <= 0 or b[4] <= 0 then return end
    was = now
    field.opacity = 1
    if still() then
      stop()
      show_plain(1)
      content.opacity, field.visible = now and 1 or 0, false
    elseif now then
      token = token + 1
      local mine = token
      morf.time.timer(32, function() if mine == token then open(size()) end end, false)
    else shut(b) end
  end, { owner = holder })
  return holder
end

-- ------------------------------------------------------------- reveal --

--- Content revealed behind a liquid front: while the control grows to it
--- the part under the header (`o.header` px, kept whole) wears a mask
--- whose bottom bulges in the middle, melted on by the skin's seam, and
--- fades in on the emphasised curve; shrinking, it fades out and the mask
--- goes once it settles. A revealer's (`o.edge = "top"`) pours as the
--- base skin's does.
function M.reveal(base, t, node, o)
  o = o or {}
  if o.edge == "top" then return base(t, node, o) end
  local H = o.header or 0
  local owner = ui.Item {}
  local was = t.expanded
  morf.effect("material.reveal." .. tostring(owner), function()
    local now = t.expanded
    if now == was then return end
    was = now
    if still() or not node then return end
    local function W() return node.layout_width or 0 end
    local function below() return math.max(0, (node.layout_height or 0) - H) end
    local lip = 14
    local part = ui.Sdf { anchors = { fill = true, top_margin = H }, fill_color = "#ffffff", blend = seam(),
      opacity = now and 0 or 1,
      ui.SdfShape { shape = "box", x = -lip, y = -lip, width = function() return W() + 2 * lip end,
        height = function() return math.max(1, below() - lip) end },
      ui.SdfShape { shape = "ellipse", operation = "smooth_union", x = function() return W() * 0.12 end,
        width = function() return W() * 0.76 end, y = function() return math.max(0, below() - 2 * lip) end,
        height = 2 * lip } }
    local mask = ui.Item { anchors = { fill = true },
      ui.Sdf { anchors = { left = true, right = true, top = true }, height = H, fill_color = "#ffffff",
        ui.SdfShape { shape = "box", anchors = { fill = true } } }, part }
    node.mask = mask
    morf.animation.play { { node = part, property = "opacity", to = now and 1 or 0,
      duration = now and ms("duration_normal") or ms("duration_short"),
      easing = tok(now and "easing_out" or "easing_in") },
      on_finished = function() if node.mask == mask then node.mask = nil end end }
  end, { owner = owner })
  return owner
end

-- --------------------------------------------------------------- swap --

--- A page giving way to the next on M3's shared axis: the one going fades
--- out over the first third as it drifts 30 px back, the one coming fades
--- in after it from 30 px ahead (from 0.92 of its size when nothing moves
--- it sideways), both on the emphasised curve over `o.duration` or the
--- page duration; `o.duration = 0` swaps at once.
function M.swap(_, t, spec, o)
  local latest
  return function(from, to, direction, done)
    latest = to
    direction = direction or 1
    done = done or function() end
    local function reset(node) node.translate_x, node.translate_y, node.opacity, node.scale, node.z = 0, 0, 1, 1, 0 end
    local d = o.duration or ms("duration_page")
    if still() or not from or d <= 0 then
      reset(to)
      if from and from ~= to then from.visible = false reset(from) end
      return done()
    end
    local slide = (o.in_x or 0) ~= 0 or o.over or o.pour
    local shift = slide and 30 * direction or 0
    local ease = tok("easing_out")
    to.z, from.z = 1, 0
    to.translate_x, to.opacity, to.scale = shift, 0, slide and 1 or 0.92
    local out = math.floor(d * 0.35)
    morf.animation.play { { parallel = {
      { node = from, property = "opacity", to = 0, duration = out, easing = tok("easing_in") },
      { node = from, property = "translate_x", to = -shift, duration = d, easing = ease },
      { node = to, property = "opacity", to = 1, delay = out, duration = d - out, easing = ease },
      { node = to, property = "translate_x", to = 0, duration = d, easing = ease },
      { node = to, property = "scale", to = 1, duration = d, easing = ease } } },
      on_finished = function()
        if from ~= latest then from.visible = false reset(from) end
        if to == latest then to.z = 0 end
        done()
      end }
  end
end

-- -------------------------------------------------------------- cover --

local PETALS = 9
--- Covers `root` with its old look and opens a hole through it from
--- `o.x`, `o.y` (its centre): M3's cookie, a disc with nine petals melted
--- onto its rim, that turns as it widens and draws its petals in until it
--- is round, over the long and the normal durations. `o.picture` the held
--- frame (a scrim until it shows), `o.width`, `o.height` the root's
--- size, `o.held` (it waits for `go()`), `o.on_done()` once it is gone.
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
  if still() or W <= 0 or H <= 0 then
    finish()
    return { stop = function() end, go = function() end }
  end
  local cx, cy = o.x or W / 2, o.y or H / 2
  local reach = 0
  for _, c in ipairs { { 0, 0 }, { W, 0 }, { 0, H }, { W, H } } do
    reach = math.max(reach, math.sqrt((c[1] - cx) ^ 2 + (c[2] - cy) ^ 2))
  end
  reach = reach * 1.15
  local d = ms("duration_long") + ms("duration_normal")
  local grow = curve("easing_out")
  local keys = {}
  local hole = ui.SdfShape { shape = "circle" }
  local shapes = { hole }
  for i = 1, PETALS do shapes[i + 1] = ui.SdfShape { shape = "circle", operation = "smooth_union" } end
  for s = 0, SAMPLES do
    local u = s / SAMPLES
    local r = math.max(1e-3, reach * grow(u))
    for k, value in pairs { x = cx - r, y = cy - r, width = 2 * r, height = 2 * r } do key(keys, hole, k, u, value) end
    for i = 1, PETALS do
      local a = (i / PETALS) * 2 * math.pi + u * 2.2
      local p = r * 0.5 * (1 - u)
      local px, py = cx + r * 0.92 * math.cos(a), cy + r * 0.92 * math.sin(a)
      for k, value in pairs { x = px - p, y = py - p, width = 2 * p, height = 2 * p } do
        key(keys, shapes[i + 1], k, u, math.abs(value) < 1e-3 and 1e-3 or value)
      end
    end
  end
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000, mask_invert = true,
    mask = ui.Sdf { blend = math.max(8, math.min(W, H) * 0.04), blend_profile = "circular", fill_color = "#ffffff",
      table.unpack(shapes) },
    ui.Rect { anchors = { fill = true }, color = role("scrim"),
      visible = function() return picture == nil or picture.status ~= "ready" end } }
  if picture then ui.reparent(picture, cover) end
  ui.reparent(cover, root)
  local tracks = tracks_of(keys, d)
  local running, started
  local function done()
    if cover then ui.destroy(cover, true) cover = nil end
    finish()
  end
  local function go()
    if started or not cover then return end
    started = true
    running = morf.animation.play { { parallel = tracks }, on_finished = function() running = nil done() end }
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end

-- ------------------------------------------------------------- change --

-- The loading indicator's poses: each petal's size as a share of the
-- disc's radius, eight around it -- a soft burst, a four-leaf cookie, an
-- oval, a disc, and back.
local POSES = {
  { 0.42, 0.42, 0.42, 0.42, 0.42, 0.42, 0.42, 0.42 },
  { 0.62, 0.05, 0.62, 0.05, 0.62, 0.05, 0.62, 0.05 },
  { 0.7, 0.05, 0.05, 0.05, 0.7, 0.05, 0.05, 0.05 },
  { 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05 },
}

--- M3 Expressive's loading indicator, `size` across in `color` (the
--- accent): a disc with eight petals melted onto it that turns while its
--- petals swell and shrink, so it morphs from a soft burst to a cookie, an
--- oval and a disc and back, on the spatial curve; with motion reduced a
--- still burst. `props.active()` runs it; stopped, it rests as the burst.
function M.busy(_, size, color, props)
  props = props or {}
  local active = props.active or function() return true end
  color = color or role("accent_fill")
  local R = size * 0.3
  local petals = {}
  local turn = ui.Sdf { anchors = { fill = true }, fill_color = color, blend = size * 0.12 }
  local core = ui.SdfShape { shape = "circle" }
  disc(core, size / 2, size / 2, 2 * R)
  ui.reparent(core, turn)
  for i = 1, 8 do
    petals[i] = ui.SdfShape { shape = "circle", operation = "smooth_union" }
    ui.reparent(petals[i], turn)
  end
  local function pose(keys, u, sizes)
    for i, share in ipairs(sizes) do
      local a = (i - 1) / 8 * 2 * math.pi
      local p = R * share
      local px, py = size / 2 + R * 0.95 * math.cos(a), size / 2 + R * 0.95 * math.sin(a)
      if keys then
        for k, value in pairs { x = px - p, y = py - p, width = 2 * p, height = 2 * p } do key(keys, petals[i], k, u, value) end
      else disc(petals[i], px, py, 2 * p) end
    end
  end
  pose(nil, 0, POSES[1])
  local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
    visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading", turn }
  if still() then return node end
  local keys, period, spatial = {}, 4 * ms("duration_long"), tok("easing_spatial")
  for n = 0, #POSES do pose(keys, n / #POSES, POSES[n % #POSES + 1]) end
  for _, properties in pairs(keys) do
    for _, list in pairs(properties) do for _, frame in ipairs(list) do frame.easing = spatial end end
  end
  local tracks = tracks_of(keys, period)
  tracks[#tracks + 1] = { node = turn, property = "rotation", duration = period, keyframes = {
    { at = 0, value = 0 }, { at = 1, value = 360 } } }
  local running
  morf.effect("material.spinner." .. tostring(node), function()
    local on = active() and (props.visible == nil or get(props.visible) ~= false)
    if on and not running then
      running = morf.animation.play { loops = "forever", { parallel = tracks } }
    elseif not on and running then
      running:stop() running = nil
    end
  end, { owner = node })
  return node
end

--- A busy bar, `W` along a track `th` thick: two capsules of `color` that
--- run across one after the other, the second catching the first and
--- melting into it through the skin's seam, on the emphasised curve.
--- Returns the field and its tracks.
function M.busy_bar(_, W, th, color)
  local first = ui.SdfShape { shape = "capsule" }
  local second = ui.SdfShape { shape = "capsule", operation = "smooth_union" }
  local ease, keys = curve("easing_out"), {}
  for s = 0, SAMPLES do
    local u = s / SAMPLES
    local a, b = ease(math.min(1, u / 0.7)), ease(math.max(0, (u - 0.3) / 0.7))
    local la, ra = W * (a * 1.2 - 0.35), W * a * 1.2
    local lb, rb = W * (b * 1.2 - 0.2), W * b * 1.15
    for k, value in pairs { x = la, y = 0, width = math.max(1e-3, ra - la), height = th } do key(keys, first, k, u, value) end
    for k, value in pairs { x = lb, y = 0, width = math.max(1e-3, rb - lb), height = th } do key(keys, second, k, u, value) end
  end
  local field = ui.Sdf { anchors = { fill = true }, clip = true, fill_color = color, blend = th * 1.5, first, second }
  return field, tracks_of(keys, 4 * ms("duration_long"))
end

--- How a moving body squashes and stretches: springier than the base
--- skin's, from the spatial springs; none with motion reduced.
function M.stretch(_, kind)
  if still() then return nil end
  local s = tok(kind == "knob" and "spring_snappy" or "spring")
  if type(s) ~= "table" or not s.stiffness then return nil end
  if kind == "knob" then return { stiffness = s.stiffness, damping = math.sqrt(s.stiffness) * 0.8, scale = 0.1, max = 0.32 } end
  return { stiffness = s.stiffness, damping = math.sqrt(s.stiffness), scale = 0.14, max = 0.26 }
end

-- ------------------------------------------------------------ gesture --

--- A surface swiped away: it follows the finger, fading and settling to
--- 0.92 of its size as it nears gone, on the spatial spring.
function M.dismiss(_, node, o)
  local along = o.axis == "y" and "translate_y" or "translate_x"
  local gone = math.min(1, o.progress or 0)
  return gesture.pose(node, { [along] = o.offset, opacity = 1 - gone ^ 1.5, scale = 1 - 0.08 * gone }, o.release,
    tok("spring"))
end

--- A view pulled past its end stretches from the edge pulled (as
--- Android's overscroll does), running on half as far, up to 8 % longer;
--- let go, it springs back on the spatial spring.
function M.overscroll(_, view, o)
  local sideways = o.property == "content_x"
  local pull = o.offset or 0
  view[sideways and "transform_origin_x" or "transform_origin_y"] = pull > 0 and 0 or 1
  local stretch = 1 + math.min(0.08, math.abs(pull) / 1500)
  return gesture.pose(view, { [o.property] = o.rest - pull * 0.5, [sideways and "scale_x" or "scale_y"] = stretch },
    o.release, tok("spring"))
end

-- The shape and gesture verbs, sharing these helpers.
local helpers = { tok = tok, ms = ms, still = still, role = role, get = get, seam = seam, step = step, disc = disc }
require("skins.material.motion.shape")(M, helpers)
require("skins.material.motion.gesture")(M, helpers)

return M
