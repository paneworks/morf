-- The adwaita skin's motion verbs (lib.kit.motion): libadwaita's own. A
-- hover, a press and a selection are a colour fading on one field, eased
-- as its stylesheet's transitions are, with nothing moving; focus draws
-- the ring in from outside; dialogs, sheets and pages ride AdwSpringAnimation's
-- springs, toasts and stacks its timed curves; the spinner is AdwSpinner's
-- arc. Every duration, curve and spring is a motion token
-- (skins.adwaita.tokens), so reduced motion lands each at once. The field
-- verbs are skins.adwaita.motion.field's.
local morf = require("morf")
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")

local M = { needs_pointer = false, has_feedback = false }

local function reduced() return require("lib.kit.appearance").reduced() end
local function get(v) if type(v) == "function" then return v() end return v end
local function tokens() return require("lib.kit.tokens") end

local own = {}
--- A motion token of the kit in use, else the skin's own.
local function motion(name)
  local m = tokens().motion(name)
  if m ~= nil then return m end
  local key = reduced() and "reduced" or "full"
  own[key] = own[key] or require("skins.adwaita.tokens").motion(key == "reduced")
  return own[key][name]
end

--- A motion token as a behaviour: a spring's `ui.spring`, a timed one as it is.
local function behavior(m)
  if m.kind == "spring" then return ui.spring { mass = m.mass, stiffness = m.stiffness, damping = m.damping } end
  return m
end

--- Animation step `s` timed by motion token `m`.
local function step(m, s)
  if m.kind == "spring" then
    s.easing = { spring = { mass = m.mass, stiffness = m.stiffness, damping = m.damping } }
  else
    s.duration, s.easing = m.duration or 0, m.easing
  end
  return s
end

--- How long motion token `m` runs, in ms (a spring's settling, near enough).
local function span(m)
  if m.kind ~= "spring" then return m.duration or 0 end
  local zeta = m.damping / (2 * math.sqrt(m.mass * m.stiffness))
  return math.floor(4000 / (math.min(1, zeta) * math.sqrt(m.stiffness / m.mass)))
end

local function shade(alpha)
  local dark = require("lib.kit.style").dark()
  return morf.color("#000006"):alpha(alpha * (dark and 3 or 1))
end

--- The corner a plate of `o` (`radius`, a number or a function of its
--- height, or `size`, a size class) takes at height `h`.
local function corner(o, h)
  local r = o.radius
  if type(r) == "function" then return r(h) end
  if r ~= nil then return r end
  local c = (tokens().shape("corner") or {})[o.size or "small"]
  r = c and c.radius or 9
  return math.min(r, h / 2)
end

-- ------------------------------------------------------------------ flow --

--- `node` carried from box `a` to box `b` on the stylesheet's curve.
function M.travel(_, node, a, b)
  local m, tracks = motion("transition"), {}
  for i, property in ipairs { "x", "y", "width", "height" } do
    node[property] = a[i]
    tracks[i] = step(m, { node = node, property = property, to = b[i] })
  end
  return morf.animation.play { { parallel = tracks } }
end

--- A selection's plate (a toggle's, a view switcher's): one field of
--- `o.color` on `o.track` (made when not given), edged with `o.stroke` and
--- lifted by `o.depth`. A new place is a crossfade -- the plate fades out
--- where it was and in where it lands -- as AdwToggleGroup's does; `o.extra`
--- nodes ride the track. Returns `{ node, track, go(box), place(box) }`.
function M.body(_, o)
  local track = o.track or ui.Item { visible = o.visible }
  for _, node in ipairs(o.extra or {}) do ui.reparent(node, track) end
  local plate = ui.SdfShape { shape = "box", track = track, fill_color = o.color,
    radius = function() return corner(o, track.height or 0) end }
  local ghost = ui.SdfShape { shape = "box", opacity = 0, fill_color = o.color }
  local field = { anchors = { fill = true }, fill_color = "transparent", ghost, plate }
  if o.stroke then field.stroke_color, field.stroke_width, field.stroke_alignment = o.stroke, 1, "inside" end
  local h = { track = track, node = ui.Item { anchors = { fill = true }, ui.Sdf(field), track } }
  local running
  function h.place(b)
    if running then running:stop() running = nil end
    ghost.opacity, plate.opacity = 0, 1
    track.x, track.y, track.width, track.height = b[1], b[2], b[3], b[4]
  end
  function h.go(b)
    local a = { track.x or b[1], track.y or b[2], track.width or b[3], track.height or b[4] }
    if a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] then return end
    local m = motion("transition")
    if (m.duration or 0) <= 0 then return h.place(b) end
    if running then running:stop() end
    ghost.x, ghost.y, ghost.width, ghost.height, ghost.radius = a[1], a[2], a[3], a[4], corner(o, a[4])
    ghost.opacity, plate.opacity = plate.opacity or 1, 0
    track.x, track.y, track.width, track.height = b[1], b[2], b[3], b[4]
    running = morf.animation.play { { parallel = {
      step(m, { node = ghost, property = "opacity", to = 0 }), step(m, { node = plate, property = "opacity", to = 1 }) } },
      on_finished = function() running = nil end }
    return m.duration
  end
  return h
end

--- The pointer's wash over the places of a list (`o.at()`: the box under
--- the pointer and a key for it, nil off them all): one field of two boxes
--- of `o.color`, the one under the pointer fading in while the one it left
--- fades out, as each row's own background would. Hidden once faded, so an
--- idle one costs nothing to draw.
function M.hover(_, o)
  local m = motion("transition")
  local boxes = {}
  for i = 1, 2 do
    boxes[i] = ui.SdfShape { shape = "box", opacity = 0, fill_color = o.color, behavior = { opacity = behavior(m) } }
  end
  local node = ui.Sdf { anchors = { fill = true }, fill_color = "transparent", visible = false, boxes[1], boxes[2] }
  local live, was, hiding = 1, nil, nil
  morf.effect("adwaita.hover." .. tostring(node), function()
    local b, key = o.at()
    if hiding then hiding:cancel() hiding = nil end
    if not b then
      if was ~= nil then
        boxes[live].opacity, was = 0, nil
        hiding = morf.time.timer(math.max(1, span(m)), function() hiding = nil node.visible = false end, false)
      end
      return
    end
    key = key or true
    if was ~= nil and was ~= key then
      boxes[live].opacity = 0
      live = 3 - live
    end
    local box = boxes[live]
    box.x, box.y, box.width, box.height, box.radius = b[1], b[2], b[3], b[4], corner(o, b[4])
    node.visible, box.opacity, was = true, 1, key
  end, { owner = node })
  return node
end

-- ----------------------------------------------------------------- press --

--- A press: the pressed tone `down()` over `up()` on one box of radius
--- `radius` (a function), fading in while held and out once let go.
function M.press(_, t, radius, down, up)
  return ui.Sdf { anchors = { fill = true }, fill_color = "transparent",
    ui.SdfShape { shape = "box", anchors = { fill = true }, radius = radius,
      fill_color = function()
        local top, under = down(), up()
        if top.a >= 0.999 or under.a >= 0.999 then return top end
        return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
      end,
      opacity = function() return t.down and 1 or 0 end,
      behavior = { opacity = behavior(motion("transition")) } } }
end

function M.feedback() return nil end

--- Focus arriving at `node`, a ring's field: `disc`, the shape cutting it,
--- covers it at once, and the ring is drawn in from 6 px outside to its
--- edge, as libadwaita's outline-offset goes from 4 px to -2 px.
function M.focus(_, node, disc, o)
  local was, running
  node.transform_origin_x, node.transform_origin_y = 0.5, 0.5
  morf.effect("adwaita.focus." .. tostring(node), function()
    local on = o.on() == true
    local w, h = o.size()
    local reach = 2 * math.sqrt((w / 2) ^ 2 + (h / 2) ^ 2) + 8
    disc.x, disc.y, disc.width, disc.height = w / 2 - reach / 2, h / 2 - reach / 2, reach, reach
    if on == was then return end
    was = on
    if running then running:stop() running = nil end
    local m = motion("transition")
    if not on or w <= 0 or h <= 0 or (m.duration or 0) <= 0 then
      node.scale_x, node.scale_y = 1, 1
      return
    end
    node.scale_x, node.scale_y = (w + 12) / w, (h + 12) / h
    running = morf.animation.play { { parallel = {
      step(m, { node = node, property = "scale_x", to = 1 }), step(m, { node = node, property = "scale_y", to = 1 }) } } }
  end, { owner = node })
end

-- ----------------------------------------------------------------- popup --

-- How each comes in: a popover as GtkPopover does, at once; a dialog as
-- AdwDialog's floating sheet, a bottom sheet rising, a toast sliding up
-- from the window's foot, a notification dropping in as GNOME Shell's.
local HOW = {
  popover_menu = "anchored", popover_menu_bar = "anchored", popover = "anchored", tooltip = "anchored",
  dropdown = "anchored", bottom_sheet = "rise", toast = "toast", notification = "banner",
}

local function known(v, fallback) v = get(v) return (type(v) == "number" and v > 0) and v or fallback end

--- How a popup comes in and goes (lib.kit.archetypes.popup asks the
--- skin's `popup_motion`): its pose while shut and the motion carrying it.
--- A dialog scales up from 0.8 on the dialog spring; a toast slides up by
--- its height and leaves fading and shrinking to 0.95, as AdwToastOverlay's.
function M.appear(_, widget, spec, state)
  local how = HOW[widget] or "sheet"
  local h = known(spec.height, 280)
  local pose = { s = 1, tx = 0, ty = 0, op = 0 }
  local moves, fade
  if how == "sheet" then
    pose.s, moves, fade = 0.8, motion("dialog"), motion("dialog")
  elseif how == "rise" then
    pose.ty, pose.op, moves, fade = h, 1, motion("sheet"), motion("sheet")
  elseif how == "toast" then
    pose.ty, pose.op, moves, fade = h + 12, 1, motion("toast_in"), motion("toast_out")
  elseif how == "banner" then
    pose.ty, moves, fade = -h, motion("banner"), motion("banner")
  end
  local opened = false
  local function shut(key, rest)
    return function()
      if state.open() then opened = true return rest end
      if how == "toast" and opened then return ({ s = 0.95, tx = 0, ty = 0, op = 0 })[key] end
      return pose[key]
    end
  end
  local beak = (widget == "popover" or widget == "popover_menu" or widget == "dropdown") and spec.has_arrow ~= false
  local still = { duration = 0 }
  return {
    linger = moves and span(fade) or 0,
    gap = beak and 12 or nil,
    behavior = { scale = moves and behavior(how == "toast" and fade or moves) or still,
      translate_x = still, translate_y = moves and behavior(moves) or still,
      opacity = fade and behavior(fade) or still },
    transform_origin_x = 0.5, transform_origin_y = 0.5,
    scale = shut("s", 1), translate_x = shut("tx", 0), translate_y = shut("ty", 0),
    opacity = function()
      if state.open() then return 1 end
      return shut("op", 1)()
    end,
  }
end

--- A dialog's ground needs no pour: it stands as it is and `appear` brings it.
function M.pour(_, _, spec, o)
  o.plain.opacity = 1
  if o.frame then o.frame.opacity = 1 end
  if spec.pour and spec.pour.content then spec.pour.content.opacity = 1 end
  return ui.Item { anchors = { fill = true }, o.plain }
end

-- ---------------------------------------------------------------- reveal --

local owned_mask = setmetatable({}, { __mode = "k" })

--- Content shown as its control grows: a GtkRevealer's crossfade (no
--- header) fades it in and out over the revealer's curve; a slide or an
--- expander row's content is only cut by the edge as it moves.
function M.reveal(_, t, node, o)
  o = o or {}
  local owner = ui.Item {}
  if o.edge == "top" or (o.header or 0) > 0 then return owner end
  local was, running = t.expanded == true, nil
  morf.effect("adwaita.reveal." .. tostring(owner), function()
    local now = t.expanded == true
    if now == was then return end
    was = now
    local m = motion("revealer")
    if (m.duration or 0) <= 0 or not node then return end
    if running then running:stop() running = nil end
    local veil = ui.Rect { anchors = { fill = true }, color = "#ffffff", opacity = now and 0 or 1 }
    local mask = ui.Item { anchors = { fill = true }, veil }
    owned_mask[node] = mask
    node.mask = mask
    running = morf.animation.play { step(m, { node = veil, property = "opacity", to = now and 1 or 0 }),
      on_finished = function()
        running = nil
        if owned_mask[node] == mask then owned_mask[node] = nil node.mask = nil end
      end }
  end, { owner = owner })
  return owner
end

--- A drawer's edge stays straight as it slides.
function M.edge() end

-- ------------------------------------------------------------------ swap --

--- How a page gives way to the next: `o.over`, AdwNavigationView's push
--- and pop -- the page in front slides over the one behind, which stays,
--- a shadow along its edge fading as it lands, on the navigation spring;
--- `o.pour`, AdwViewStack's crossfade; otherwise a GtkStack transition to
--- `o`'s offsets (`in_x`, `out_x`, `in_opacity`, ...) over the stack's
--- curve, `spec.transition_duration` long when given.
function M.swap(_, t, spec, o)
  local latest
  local function width(node) return tonumber(get(spec.width)) or (node and node.layout_width) or t.width or 400 end
  return function(from, to, direction, done)
    latest = to
    direction = direction or 1
    done = done or function() end
    local function reset(node) node.translate_x, node.translate_y, node.opacity, node.scale, node.z = 0, 0, 1, 1, 0 end
    local m = o.over and motion("navigation") or (o.pour and motion("crossfade") or motion("stack"))
    if m.kind ~= "spring" and spec.transition_duration and (m.duration or 0) > 0 then
      m = { duration = spec.transition_duration, easing = m.easing }
    end
    if o.duration == 0 then m = { duration = 0 } end
    if not from or from == to or span(m) <= 0 then
      reset(to)
      if from and from ~= to then from.visible = false reset(from) end
      return done()
    end
    local W = width(to)
    local steps, cleanup = {}, {}
    local function go(node, prop, a, b)
      node[prop] = a
      steps[#steps + 1] = step(m, { node = node, property = prop, to = b })
    end
    if o.pour then
      reset(to)
      to.z, from.z = 1, 0
      go(to, "opacity", 0, 1)
      go(from, "opacity", 1, 0)
    elseif o.over then
      local front, back = to, from
      if direction < 0 then front, back = from, to end
      front.z, back.z = 1, 0
      to.opacity, from.opacity = 1, 1
      local edge = ui.Sdf { anchors = { fill = true }, z = -1, fill_color = "transparent",
        stroke_color = function() return shade(0.15) end, stroke_width = 1,
        ui.SdfShape { shape = "box", anchors = { fill = true } } }
      ui.reparent(edge, front)
      cleanup[1] = edge
      go(edge, "opacity", direction > 0 and 1 or 0, direction > 0 and 0 or 1)
      if direction > 0 then go(to, "translate_x", W, 0) else go(from, "translate_x", 0, W) end
    else
      go(to, "translate_x", direction * W * (o.in_x or 0), 0)
      go(to, "translate_y", o.in_y or 0, 0)
      go(to, "opacity", o.in_opacity or 1, 1)
      go(to, "scale", o.in_scale or 1, 1)
      go(from, "translate_x", 0, -direction * W * (o.out_x or 0))
      go(from, "translate_y", 0, o.out_y or 0)
      go(from, "opacity", 1, o.out_opacity or 1)
      go(from, "scale", 1, o.out_scale or 1)
    end
    morf.animation.play { { parallel = steps }, on_finished = function()
      for _, node in ipairs(cleanup) do ui.destroy(node, true) end
      if from ~= latest then from.visible = false reset(from) end
      if to == latest then to.z = 0 end
      done()
    end }
  end
end

-- ---------------------------------------------------------------- change --

--- Text in two layers, the words it held fading out under the ones it
--- holds now, over AdwViewStack's crossfade; `props` as a `ui.Text`'s.
local function crossfading(props, source)
  local function wanted() return tostring(get(source) or "") end
  local shown = wanted()
  local back = {}
  for k, v in pairs(props) do back[k] = v end
  props.text, back.text, back.opacity, back.accessible_hidden = shown, "", 0, true
  back.x, back.y, back.anchors = nil, nil, { fill = true }
  local front = ui.Text(props)
  local ghost = ui.Text(back)
  ui.reparent(ghost, front)
  local running
  morf.effect("adwaita.crossfade." .. tostring(front), function()
    local now = wanted()
    if now == shown then return end
    ghost.text, front.text = shown, now
    shown = now
    local m = motion("crossfade")
    if running then running:stop() running = nil end
    if (m.duration or 0) <= 0 then return end
    ghost.opacity = 1
    running = morf.animation.play { { parallel = { step(m, { node = ghost, property = "opacity", to = 0 }) } },
      on_finished = function() running = nil end }
  end, { owner = front })
  return front
end

local function face() return tokens().type("numeric") or tokens().type("body") or {} end

--- Digits (`o.text`, a binding) in tabular figures, a new value fading in
--- over the old. `o.width`, `o.height`, `o.align`, `o.font_size`,
--- `o.font_weight`, `o.color`. Returns the node and `drawn()`.
function M.morph(_, o)
  local f = face()
  local fs = o.font_size or f.size or 14.67
  local function value() return tostring(o.text() or "") end
  local function height() return get(o.height) or math.ceil(fs * 1.3) end
  local text = crossfading({ font_family = f.family, font_size = fs, font_weight = o.font_weight or 400,
    color = o.color or tokens().color("window_fg"), width = o.width, height = height,
    vertical_alignment = "center", horizontal_alignment = o.align or "left" }, value)
  return ui.Item { width = o.width, height = height, text }, function() return value() ~= "" end
end

--- Text (`props` as `draw.text`'s) whose new words fade in over the old.
function M.text_morph(_, props)
  local source = props.text
  props.font_family = props.font_family or (tokens().type("body") or {}).family
  props.font_size = props.font_size or (tokens().type("body") or {}).size
  if props.color == nil then props.color = tokens().color("window_fg") end
  return crossfading(props, source)
end

-- AdwSpinner's arc, in radians of a turn: its shortest and longest, how far
-- the turn goes while it extends, overlaps, contracts and idles, and where
-- it starts.
local ARC = { min = 0.015, max = 0.9, extend = 1.1, overlap = 0.7, contract = 1.35, idle = 0.9, start = 0.35 }
local CYCLE = ARC.idle + ARC.extend + ARC.contract - ARC.overlap

local function sine(u) return -(math.cos(math.pi * u) - 1) / 2 end

--- SVG path data for a circle of radius `r` about `(c, c)`, from twelve
--- o'clock clockwise.
local function circle(c, r)
  return ("M%.3f %.3f A%.3f %.3f 0 0 1 %.3f %.3f A%.3f %.3f 0 0 1 %.3f %.3f"):format(
    c, c - r, r, r, c, c + r, r, r, c, c - r)
end

--- The arc at `a` (a share of its cycle): where it starts and ends along
--- the circle, as shares of it, and how far it has turned back, in degrees.
local function arc_at(a)
  local angle = a * CYCLE
  local s = ARC.min + (ARC.max - ARC.min) * sine(math.min(1, angle / ARC.extend))
  local u = math.max(0, math.min(1, (angle - ARC.extend + ARC.overlap) / ARC.contract))
  local e = (ARC.max - ARC.min) * sine(u)
  return e / 2, s / 2, (ARC.start - angle * ARC.max / CYCLE) * 180
end

--- AdwSpinner: a faint ring and an arc that turns once a `spin`, growing
--- and shrinking as it goes, in `color` (the ink by default); a still arc
--- with motion reduced.
function M.busy(_, size, color, props)
  props = props or {}
  local active = props.active or function() return true end
  color = color or tokens().color("window_fg")
  local r = math.min(math.floor(size / 2), 32)
  local stroke = r * 2 / 8
  local d = circle(size / 2, r - stroke / 2)
  local ring = ui.Path { anchors = { fill = true }, view_box = { 0, 0, size, size }, d = d, fill_color = "transparent",
    stroke_width = stroke, stroke_color = function() local c = get(color) return c:alpha((c.a or 1) * 0.15) end }
  local e0, s0, turn0 = arc_at((ARC.extend - ARC.overlap / 2) / CYCLE)
  local sweep = ui.Path { anchors = { fill = true }, view_box = { 0, 0, size, size }, d = d, fill_color = "transparent",
    stroke_width = stroke, stroke_cap = "round", stroke_color = color, trim_start = e0, trim_end = s0, rotation = turn0,
    visible = function() return active() end }
  local rotor = ui.Item { anchors = { fill = true }, rotation = (ARC.extend - ARC.overlap / 2) * 180, sweep }
  local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
    visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading",
    ring, rotor }
  local spin = motion("spin") or 0
  if spin <= 0 then return node end
  local keys = { trim_start = {}, trim_end = {}, rotation = {} }
  for i = 0, 24 do
    local e, s, turn = arc_at(i / 24)
    keys.trim_start[#keys.trim_start + 1] = { at = i / 24, value = e }
    keys.trim_end[#keys.trim_end + 1] = { at = i / 24, value = s }
    keys.rotation[#keys.rotation + 1] = { at = i / 24, value = turn }
  end
  local period = math.floor(spin * CYCLE / 2)
  local running
  morf.effect("adwaita.spinner." .. tostring(rotor), function()
    local on = active() and (props.visible == nil or get(props.visible) ~= false)
    if on and not running then
      rotor.rotation, sweep.rotation = 0, ARC.start * 180
      running = morf.animation.play { loops = "forever", { parallel = {
        { node = rotor, property = "rotation", from = 0, to = 360, duration = spin, easing = "linear" },
        { sequence = {
          { parallel = {
            { node = sweep, property = "trim_start", duration = period, keyframes = keys.trim_start },
            { node = sweep, property = "trim_end", duration = period, keyframes = keys.trim_end },
            { node = sweep, property = "rotation", duration = period, keyframes = keys.rotation } } } } } } } }
    elseif not on and running then
      running:stop() running = nil
    end
  end, { owner = rotor })
  return node
end

--- GtkProgressBar's pulse: a pill a quarter of the bar long running to the
--- far end and back. Returns the node and its tracks.
function M.busy_bar(_, W, th, color)
  local L = math.max(28, math.floor(W * 0.25))
  local travel = math.max(0, W - L)
  local m = motion("pulse")
  local pill = ui.SdfShape { shape = "box", x = 0, y = 0, width = L, height = th, radius = th / 2 }
  local node = ui.Sdf { anchors = { fill = true }, fill_color = color, pill }
  if (m.duration or 0) <= 0 then return node, nil end
  return node, { { node = pill, property = "x", duration = m.duration, keyframes = {
    { at = 0, value = 0 }, { at = 0.5, value = travel, easing = m.easing }, { at = 1, value = 0, easing = m.easing } } } }
end

--- Nothing squashes or stretches but the workspace pill, on its spring.
function M.stretch(_, kind)
  if kind ~= "workspace" or reduced() then return nil end
  local m = motion("workspace")
  return { stiffness = m.stiffness, damping = m.damping * 0.85, scale = 0.12, max = 0.3 }
end

-- ----------------------------------------------------------------- cover --

--- A new skin under the old look, which fades away over the crossfade:
--- `o.picture` the held frame (a scrim until it shows), `o.held` waits for
--- `go()`, `o.on_done()` once it is gone. Returns `{ go, stop }`.
function M.change_skin(_, root, o)
  o = o or {}
  local finished = false
  local function finish()
    if finished then return end
    finished = true
    if o.on_done then o.on_done() end
  end
  local m = motion("crossfade")
  local W = o.width or root.layout_width or 0
  local H = o.height or root.layout_height or 0
  if (m.duration or 0) <= 0 or W <= 0 or H <= 0 then
    finish()
    return { stop = function() end, go = function() end }
  end
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000,
    ui.Rect { anchors = { fill = true }, color = tokens().role("scrim"),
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
    running = morf.animation.play { step(m, { node = cover, property = "opacity", to = 0 }),
      on_finished = function() running = nil done() end }
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end

-- --------------------------------------------------------------- gesture --

--- A swiped surface following the finger, fading as it nears gone, and
--- let go on the swipe spring.
function M.dismiss(_, node, o)
  local along = o.axis == "y" and "translate_y" or "translate_x"
  local gone = math.min(1, o.progress or 0)
  return gesture.pose(node, { [along] = o.offset, opacity = 1 - gone }, o.release, motion("swipe"))
end

--- A view pulled past its end, let go on the swipe spring.
function M.overscroll(_, view, o)
  return gesture.pose(view, { [o.property] = o.rest - o.offset }, o.release, motion("swipe"))
end

--- Parts coming in from where they hide (`o.progress` of the way while
--- held), all together on the bottom sheet's spring once let go.
function M.arrive(_, parts, o)
  local progress, release = o.progress or 1, o.release
  local left = #parts
  local function landed()
    left = left - 1
    if left == 0 and release.on_done then release.on_done() end
  end
  for _, part in ipairs(parts) do
    local hidden, rest, props = get(part.hidden), get(part.rest), {}
    for property, value in pairs(rest) do
      local from = hidden[property] or value
      props[property] = from + (value - from) * progress
    end
    local own = release and { velocity = release.velocity, land = release.land, on_done = landed }
    gesture.pose(part.node, props, own, motion("sheet"))
  end
  if release and #parts == 0 and release.on_done then release.on_done() end
end

require("skins.adwaita.motion.field")(M, motion, shade, corner)

return M
