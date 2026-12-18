-- The adwaita skin's motion verbs: subtle, understated libadwaita transitions
-- using crisp timed easing without liquid SDF morphs, ripples, or overshoot.
local morf = require("morf")
local ui = require("morf.ui")

local M = { needs_pointer = false, has_feedback = false }

local function reduced() return require("lib.kit.appearance").reduced() end
local function get(v) if type(v) == "function" then return v() end return v end
local function tokens() return require("lib.kit.tokens") end

local function arc_path(cx, cy, r, from, sweep)
  local function at(deg)
    local a = math.rad(deg)
    return cx + r * math.sin(a), cy - r * math.cos(a)
  end
  local x, y = at(from)
  local d = { ("M%.3f %.3f"):format(x, y) }
  local pieces = math.max(1, math.ceil(sweep / 90))
  for i = 1, pieces do
    local ex, ey = at(from + sweep * i / pieces)
    d[#d + 1] = ("A%.3f %.3f 0 0 1 %.3f %.3f"):format(r, r, ex, ey)
  end
  return table.concat(d, " ")
end

--- Moves `node` from box `a` to box `b` with a clean ease-out curve.
function M.travel(_, node, a, b, duration)
  local d = math.max(140, math.min(duration or 190, 220))
  local tracks = {}
  for i, property in ipairs { "x", "y", "width", "height" } do
    node[property] = a[i]
    tracks[i] = { node = node, property = property, to = b[i], duration = d, easing = "out_cubic" }
  end
  return morf.animation.play { { parallel = tracks } }
end

--- Clean rectangular plate riding `o.track` with optional stroke and subtle shadow.
function M.body(_, o)
  local track = o.track or ui.Item { visible = o.visible }
  local radius = o.radius or 0
  local plate_props = { anchors = { fill = true }, z = -1, color = o.color,
    radius = type(radius) == "function" and function() return radius(track.height or track.layout_height or 0) end or radius,
    border_width = o.stroke and 1 or 0, border_color = o.stroke or "transparent" }
  if o.depth then
    plate_props.shadow_color = function()
      local style = require("lib.kit.style")
      if style.high_contrast() then return morf.color("#000000"):alpha(0) end
      return morf.color("#000000"):alpha(style.dark() and 0.28 or 0.09)
    end
    plate_props.shadow_blur = 2 + o.depth * 2
    plate_props.shadow_offset_y = o.depth
  end
  ui.reparent(ui.Rect(plate_props), track)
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
    duration = math.max(150, math.min(duration or 190, 220))
    running = M.travel(nil, track, a, b, duration)
    return duration
  end
  return h
end

--- Subtle in-place hover fade without chasing between rows.
function M.hover(_, o)
  local plate = M.body(nil, { radius = o.radius, color = o.color })
  local node = ui.Item { anchors = { fill = true }, opacity = 0, visible = false,
    behavior = { opacity = { duration = reduced() and 0 or 120, easing = "out_cubic" } }, plate.node }
  local was, hiding
  morf.effect("adwaita.hover." .. tostring(node), function()
    local box, key = o.at()
    if not box then
      if was ~= nil then
        was = nil
        node.opacity = 0
        if hiding then hiding:cancel() end
        hiding = morf.time.timer(reduced() and 0 or 130, function() hiding = nil node.visible = false end, false)
      end
      return
    end
    if hiding then hiding:cancel() hiding = nil end
    key = key or true
    plate.place(box)
    node.visible, node.opacity, was = true, 1, key
  end, { owner = node })
  return node
end

--- Subtle opacity crossfade for active press tone.
function M.press(_, t, radius, down, up)
  return ui.Rect { anchors = { fill = true }, radius = radius,
    color = function()
      local top, under = down(), up()
      if top.a >= 0.999 or under.a >= 0.999 then return top end
      return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
    end,
    opacity = function() return t.down and 1 or 0 end,
    behavior = { opacity = { duration = reduced() and 0 or 110, easing = "out_cubic" } } }
end

function M.feedback() return nil end

--- Covers focus disc immediately; Adwaita's text fields use a plain fading border.
function M.focus(_, node, disc, o)
  morf.effect("adwaita.focus." .. tostring(node), function()
    local on = o.on() == true
    local w, h = o.size()
    local cx, cy = w / 2, h / 2
    local reach = on and (2 * math.sqrt(cx * cx + cy * cy) + 8) or 0
    disc.x, disc.y, disc.width, disc.height = cx - reach / 2, cy - reach / 2, reach, reach
  end, { owner = node })
end

local ALONG = { start = 0, center = 0.5, ["end"] = 1 }
local ANCHORED = { popover_menu = true, popover_menu_bar = true, popover = true, tooltip = true, dropdown = true }
local CENTERED = { dialog = true, alert_dialog = true, about_dialog = true, preferences_dialog = true, shortcuts_dialog = true }

--- Subtle libadwaita popup appearance without overshoot springs.
function M.appear(_, widget, spec, state)
  local red = reduced()
  local side, align = tostring(spec.placement or "center"):match("^(%a+)%-?(%a*)$")
  side, align = side or "center", (align ~= nil and align ~= "") and align or "center"
  local ox, oy, tx, ty, s, op = 0.5, 0.5, 0, 0, 1, 0
  local ms, linger = 160, 170
  if ANCHORED[widget] then
    s = 0.97
    ms, linger = 140, 150
    if side == "bottom" then oy, ty, ox = 0, -4, ALONG[align]
    elseif side == "top" then oy, ty, ox = 1, 4, ALONG[align]
    elseif side == "right" then ox, tx, oy = 0, -4, ALONG[align]
    elseif side == "left" then ox, tx, oy = 1, 4, ALONG[align] end
  elseif CENTERED[widget] then
    s = 0.96
    ms, linger = 180, 190
  elseif widget == "bottom_sheet" then
    local h = tonumber(get(spec.height)) or 280
    ty, op = h + 24, 1
    ms, linger = 220, 230
  elseif widget == "toast" then
    ty, s = 14, 0.98
    ms, linger = 180, 190
  elseif widget == "notification" then
    tx, s = 28, 0.99
    ms, linger = 180, 190
  else
    s = 0.96
  end
  local ease = red and { duration = 0 } or { duration = ms, easing = "out_cubic" }
  local beak = (widget == "popover" or widget == "popover_menu" or widget == "dropdown") and spec.has_arrow ~= false
  return {
    linger = red and 0 or linger,
    gap = beak and 10 or nil,
    behavior = { scale = ease, translate_x = ease, translate_y = ease,
      opacity = red and { duration = 0 } or { duration = math.floor(ms * 0.85), easing = "out_cubic" } },
    transform_origin_x = ox, transform_origin_y = oy,
    scale = function() return state.open() and 1 or s end,
    translate_x = function() return state.open() and 0 or tx end,
    translate_y = function() return state.open() and 0 or ty end,
    opacity = function() return (state.open() or op == 1) and 1 or 0 end,
  }
end

--- Dialog ground stays solid and relies on `appear`'s subtle fade and scale.
function M.pour(_, _, spec, o)
  o.plain.opacity = 1
  if o.frame then o.frame.opacity = 1 end
  if spec.pour and spec.pour.content then spec.pour.content.opacity = 1 end
  return ui.Item { anchors = { fill = true }, o.plain }
end

local owned_mask = setmetatable({}, { __mode = "k" })

--- Clean opacity fade for disclosed content without liquid drips.
function M.reveal(_, t, node, o)
  o = o or {}
  local H = o.header or 0
  local was = t.expanded == true
  local active_mask, running
  local owner = ui.Item { on_destroyed = function()
    if running then running:stop() running = nil end
    if active_mask and owned_mask[node] == active_mask then
      owned_mask[node] = nil
      pcall(function() node.mask = nil end)
    end
    active_mask = nil
  end }
  if o.edge == "top" then return owner end
  morf.effect("adwaita.reveal." .. tostring(owner), function()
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
    running = morf.animation.play {
      { node = part, property = "opacity", to = now and 1 or 0, duration = now and 180 or 120,
        easing = now and "out_cubic" or "linear" },
      on_finished = function()
        running = nil
        if owned_mask[node] == mask then owned_mask[node] = nil node.mask = nil end
        if active_mask == mask then active_mask = nil end
      end }
  end, { owner = owner })
  return owner
end

--- Drawers slide with a straight edge.
function M.edge() end

--- Calm page transitions: crossfade for view stacks, straight slide for navigation.
function M.swap(_, t, spec, o)
  local latest
  local function width(node) return tonumber(get(spec.width)) or (node and node.layout_width) or t.width or 400 end
  return function(from, to, direction, done)
    latest = to
    direction = direction or 1
    done = done or function() end
    local function reset(node) node.translate_x, node.translate_y, node.opacity, node.scale, node.z = 0, 0, 1, 1, 0 end
    if reduced() or not from or from == to or o.duration == 0 then
      reset(to)
      if from and from ~= to then from.visible = false reset(from) end
      return done()
    end
    local W = width(to)
    local steps = {}
    local function go(node, prop, a, b, duration, easing, delay)
      node[prop] = a
      steps[#steps + 1] = { node = node, property = prop, to = b, duration = duration,
        easing = easing or "out_cubic", delay = delay }
    end
    local cleanup = {}
    if o.pour then
      local d = math.min(o.duration or 180, 200)
      reset(to)
      to.z, from.z = 1, 0
      go(to, "opacity", 0, 1, d, "out_cubic")
      go(from, "opacity", 1, 0, d, "out_cubic")
    elseif o.over then
      local d = math.min(o.duration or 240, 260)
      local under = o.under or 0.25
      local front, back = to, from
      if direction < 0 then front, back = from, to end
      front.z, back.z = 1, 0
      local dark = require("lib.kit.style").dark()
      local dim = ui.Rect { anchors = { fill = true }, z = 1000,
        color = morf.color("#000006"):alpha(dark and 0.16 or 0.06) }
      ui.reparent(dim, back)
      cleanup[#cleanup + 1] = dim
      go(dim, "opacity", direction > 0 and 0 or 1, direction > 0 and 1 or 0, d, "out_cubic")
      if direction > 0 then
        go(to, "translate_x", W, 0, d, "out_cubic")
        go(from, "translate_x", 0, -W * under, d, "out_cubic")
      else
        go(from, "translate_x", 0, W, d, "out_cubic")
        go(to, "translate_x", -W * under, 0, d, "out_cubic")
      end
      to.opacity, from.opacity = 1, 1
    else
      local d = math.min(o.duration or 220, 260)
      go(to, "translate_x", direction * W * (o.in_x or 0), 0, d, o.easing or "out_cubic")
      go(to, "translate_y", o.in_y or 0, 0, d, o.easing or "out_cubic")
      go(to, "opacity", o.in_opacity or 1, 1, o.fade_in or d, "out_cubic", o.delay)
      go(to, "scale", o.in_scale or 1, 1, d, o.easing or "out_cubic")
      steps[#steps + 1] = { node = from, property = "translate_x", to = -direction * W * (o.out_x or 0),
        duration = d, easing = o.easing or "out_cubic" }
      steps[#steps + 1] = { node = from, property = "translate_y", to = o.out_y or 0, duration = d, easing = "out_cubic" }
      steps[#steps + 1] = { node = from, property = "opacity", to = o.out_opacity or 1, duration = o.fade_out or d,
        easing = "out_cubic" }
      steps[#steps + 1] = { node = from, property = "scale", to = o.out_scale or 1, duration = d, easing = "out_cubic" }
    end
    morf.animation.play { { parallel = steps }, on_finished = function()
      for _, node in ipairs(cleanup) do ui.destroy(node, true) end
      if from ~= latest then from.visible = false reset(from) end
      if to == latest then to.z = 0 end
      done()
    end }
  end
end

--- Crisp tabular-numeral digits without glyph SDF morphing.
function M.morph(_, o)
  local tk = tokens().all()
  local fs = o.font_size or (tk.size and tk.size.normal) or 14.67
  local function value() return tostring(o.text() or "") end
  local function height() return get(o.height) or math.ceil(fs * 1.3) end
  local text = ui.Text { text = value, font_family = tk.font, font_size = fs, font_weight = o.font_weight or 400,
    color = o.color or tokens().color("window_fg"),
    width = o.width, height = height, vertical_alignment = "center", horizontal_alignment = o.align or "left" }
  local node = ui.Item { width = o.width, height = height, text }
  return node, function() return value() ~= "" end
end

--- AdwSpinner: clean round-capped arc turning smoothly over a faint ring.
function M.busy(_, size, color, props)
  props = props or {}
  local active = props.active or function() return true end
  local stroke = math.max(2, size / 10.5)
  local r = size / 2 - stroke * 0.7
  color = color or tokens().color("window_fg")
  local ring = ui.Path { anchors = { fill = true }, view_box = { 0, 0, size, size },
    d = arc_path(size / 2, size / 2, r, 0, 360), fill_color = "transparent", stroke_width = stroke,
    stroke_color = function()
      local c = get(color)
      return c:alpha((c.a or 1) * 0.15)
    end }
  local sweep = ui.Path { anchors = { fill = true }, view_box = { 0, 0, size, size },
    d = arc_path(size / 2, size / 2, r, 0, 110), fill_color = "transparent", stroke_width = stroke,
    stroke_cap = "round", stroke_color = color, visible = function() return active() end }
  local rotor = ui.Item { anchors = { fill = true }, sweep }
  local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
    visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading",
    ring, rotor }
  if reduced() then return node end
  local running
  local tracks = { { node = rotor, property = "rotation", from = 0, to = 360, duration = 1000, easing = "linear" } }
  morf.effect("adwaita.spinner." .. tostring(rotor), function()
    local on = active() and (props.visible == nil or get(props.visible) ~= false)
    if on and not running then
      running = morf.animation.play { loops = "forever", { parallel = tracks } }
    elseif not on and running then
      running:stop() running = nil
    end
  end, { owner = rotor })
  return node
end

--- Indeterminate GtkProgressBar pulse: smooth rounded pill gliding end to end.
function M.busy_bar(_, W, th, color)
  local L = math.max(28, math.floor(W * 0.25))
  local travel = math.max(0, W - L)
  local pill = ui.Rect { x = 0, width = L, height = th, radius = th / 2, color = color }
  local node = ui.Item { anchors = { fill = true }, clip = true, pill }
  local tracks = { { node = pill, property = "x", duration = 1600, keyframes = {
    { at = 0, value = 0 },
    { at = 0.5, value = travel, easing = "in_out_sine" },
    { at = 1, value = 0, easing = "in_out_sine" },
  } } }
  return node, tracks
end

--- Adwaita controls do not squash or stretch.
function M.stretch() return nil end

--- Calm opacity crossfade when switching skins.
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
  if reduced() or W <= 0 or H <= 0 then
    finish()
    return { stop = function() end, go = function() end }
  end
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000, opacity = 1,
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
    running = morf.animation.play {
      { node = cover, property = "opacity", to = 0, duration = 200, easing = "out_cubic" },
      on_finished = function() running = nil done() end }
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end

return M
