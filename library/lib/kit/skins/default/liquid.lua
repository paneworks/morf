-- The default kit's liquid motion: a body drawn as one distance field
-- that, moving between two boxes, stretches out of the one like a drop,
-- thins as it goes and pools into the other. Selections' plates, a
-- switch's knob and anything else that travels between places share it.
local morf = require("morf")
local ui = require("morf.ui")

return function(_, theme, draw)
  local P = theme.P

  local function ease_out(u, power) return 1 - (1 - u) ^ (power or 3) end
  local N = 20
  --- Moves `node` from box `a` to box `b` ({x, y, w, h}) as a liquid
  --- would: on each axis the leading edge leaves first (the first 55 % of
  --- the time) and the trailing one follows from a fifth of the way in, and
  --- across the way it mostly goes the body thins as it stretches, keeping
  --- its area, to no less than half nor by more than 24 px; it is never
  --- more than `reach` longer than it rests, so a long way is a drop.
  function draw.travel(node, a, b, duration)
    local dx = math.abs((b[1] + b[3] / 2) - (a[1] + a[3] / 2))
    local dy = math.abs((b[2] + b[4] / 2) - (a[2] + a[4] / 2))
    local main = dx >= dy and 1 or 2
    local across = 3 - main
    local reach = math.max(24, math.min(a[main + 2], b[main + 2]) * 1.5, math.min(a[across + 2], b[across + 2]) * 0.5)
    local keys = { {}, {}, {}, {} }
    for i = 0, N do
      local u = i / N
      local box = {}
      for axis = 1, 2 do
        local l0, r0, l1, r1 = a[axis], a[axis] + a[axis + 2], b[axis], b[axis] + b[axis + 2]
        local forward = l1 + r1 >= l0 + r0
        local function edge(from, to, leading)
          local k = leading and ease_out(math.min(1, u / 0.55), 3) or ease_out(math.max(0, (u - 0.2) / 0.8), 2)
          return from + (to - from) * k
        end
        local l, r = edge(l0, l1, not forward), edge(r0, r1, forward)
        if axis == main then
          local most = (a[axis + 2] + (b[axis + 2] - a[axis + 2]) * u) + reach
          if r - l > most then
            if forward then l = r - most else r = l + most end
          end
        end
        box[axis], box[axis + 2] = l, math.max(0, r - l)
      end
      local rest = a[main + 2] + (b[main + 2] - a[main + 2]) * u
      local long = box[main + 2] / math.max(1, rest)
      if long > 1 then
        local cross = box[across + 2]
        local size = math.max(cross * 0.5, cross / long, cross - 24)
        box[across] = box[across] + (cross - size) / 2
        box[across + 2] = size
      end
      for k = 1, 4 do keys[k][#keys[k] + 1] = { at = u, value = box[k] } end
    end
    local tracks = {}
    for k, property in ipairs { "x", "y", "width", "height" } do
      tracks[#tracks + 1] = { node = node, property = property, duration = duration, keyframes = keys[k] }
    end
    return morf.animation.play { { parallel = tracks } }
  end

  --- A liquid body: one field in `o.color` of three boxes of `o.radius`
  --- (a number, or a function of the track's height for a shape that
  --- keeps its own): the body riding `o.track` (made when not given), a
  --- cup where it set out and one where it lands. On a journey the cup it
  --- leaves fades out and the one it lands in fades in, all three melted
  --- by a seam most of the box wide that is gone again when it lands, and
  --- a plain box's corners round off on the way. `o.stroke` (a colour)
  --- and `o.depth` (a shadow) dress the field; `o.extra` nodes ride the
  --- track. Returns `{ node, track, go(box[, duration]), place(box) }`.
  function draw.liquid(o)
    local track = o.track or ui.Item { visible = o.visible }
    track.stretch = { stiffness = 300, damping = 18, scale = 0.1, max = 0.2 }
    for _, node in ipairs(o.extra or {}) do ui.reparent(node, track) end
    local radius, round = o.radius, type(o.radius) ~= "function"
    local function r(h) if round then return radius end return radius(h or track.height or 0) end
    local cups = {}
    for i = 1, 2 do cups[i] = ui.SdfShape { shape = "box", operation = "smooth_union", opacity = 0, radius = r } end
    cups[3] = ui.SdfShape { shape = "box", track = track, radius = round and radius or function() return r() end }
    local field = { anchors = { fill = true }, fill_color = o.color, blend = 0, cups[3], cups[1], cups[2] }
    if o.stroke then field.stroke_color, field.stroke_width = o.stroke, 1 end
    if o.depth then
      field.shadow_color = function()
        local p = P()
        return p.strong and p.window_fg:alpha(0) or morf.color("#000000"):alpha(p.dark and 0.3 or 0.1)
      end
      field.shadow_blur, field.shadow_offset_y = 2 + o.depth * 2, o.depth
    end
    local sdf = ui.Sdf(field)
    local h = { track = track, node = ui.Item { anchors = { fill = true }, sdf, track } }
    local running, moving, token = nil, nil, 0
    local function stop()
      if running then running:stop() running = nil end
      if moving then moving:stop() moving = nil end
    end
    function h.place(b)
      stop()
      sdf.blend, cups[1].opacity, cups[2].opacity = 0, 0, 0
      if round then cups[3].radius = radius end
      track.x, track.y, track.width, track.height = b[1], b[2], b[3], b[4]
    end
    function h.go(b, duration)
      local a = { track.x or b[1], track.y or b[2], track.width or b[3], track.height or b[4] }
      if a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] then return end
      if theme.reduced then return h.place(b) end
      stop()
      duration = duration or math.floor(math.min(520, 280 + (math.abs(b[1] - a[1]) + math.abs(b[2] - a[2])) * 0.5))
      moving = draw.travel(track, a, b, duration)
      cups[1].x, cups[1].y, cups[1].width, cups[1].height = a[1], a[2], a[3], a[4]
      cups[1].opacity, cups[2].opacity = 1, 0
      local seam = math.max(6, math.min(20, math.min(b[3], b[4]) * 0.55))
      local bloat = math.max(round and radius or 0, math.min(b[3], b[4]) * 0.5)
      local steps = {
        { node = sdf, property = "blend", duration = duration, keyframes = {
          { at = 0, value = 0 }, { at = 0.2, value = seam }, { at = 0.7, value = seam }, { at = 1, value = 0 } } },
        { node = cups[1], property = "opacity", to = 0, delay = math.floor(duration * 0.3),
          duration = math.floor(duration * 0.1) },
        { node = cups[2], property = "opacity", to = 1, delay = math.floor(duration * 0.4),
          duration = math.floor(duration * 0.3), easing = "out_quad" } }
      -- The cup it leaves drains to its middle; the one it lands in swells
      -- from a smaller box to the whole.
      local function shrink(box, k) local w, h = box[3] * k, box[4] * k
        return { box[1] + (box[3] - w) / 2, box[2] + (box[4] - h) / 2, w, h } end
      local drained, seed = shrink(a, 0.2), shrink(b, 0.5)
      cups[2].x, cups[2].y, cups[2].width, cups[2].height = seed[1], seed[2], seed[3], seed[4]
      for i, prop in ipairs { "x", "y", "width", "height" } do
        steps[#steps + 1] = { node = cups[1], property = prop, to = drained[i],
          duration = math.floor(duration * 0.38), easing = "in_out_quad" }
        steps[#steps + 1] = { node = cups[2], property = prop, to = b[i], delay = math.floor(duration * 0.4),
          duration = math.floor(duration * 0.6), easing = "out_cubic" }
      end
      if round then
        steps[#steps + 1] = { node = cups[3], property = "radius", duration = duration, keyframes = {
          { at = 0, value = radius }, { at = 0.25, value = bloat }, { at = 0.75, value = bloat }, { at = 1, value = radius } } }
      end
      running = morf.animation.play { { parallel = steps } }
      token = token + 1
      local mine = token
      morf.time.timer(duration + 16, function() if mine == token then cups[2].opacity = 0 end end, false)
      return duration
    end
    return h
  end

  --- A liquid hover in `o.color` of `o.radius`: a plate that runs to the
  --- box `o.at()` gives ({x, y, w, h} and a key for the place; nil off
  --- them all), settles when only the box changes, and fades a moment
  --- after nothing is under the pointer, so passing between two places is
  --- one journey. Faded out, it is hidden, so an idle one costs nothing to draw.
  function draw.hover(o)
    local plate = draw.liquid { radius = o.radius, color = o.color }
    local node = ui.Item { anchors = { fill = true }, opacity = 0, visible = false,
      behavior = { opacity = { duration = theme.reduced and 0 or 150 } }, plate.node }
    local was, leaving, hiding
    morf.effect("kit.default.hover." .. tostring(node), function()
      local box, key = o.at()
      if leaving then leaving:cancel() leaving = nil end
      if not box then
        if was ~= nil then
          leaving = morf.time.timer(80, function()
            leaving, was = nil, nil
            node.opacity = 0
            hiding = morf.time.timer(theme.reduced and 0 or 160, function() hiding = nil node.visible = false end, false)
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

  --- A press pouring out of where it went down (`t.press_x`, `t.press_y`,
  --- the middle for a key's): a disc of the pressed tone that grows to
  --- cover a control of `radius` (a function) and fades once it is let go.
  --- `down()` is the pressed tone and `up()` the one under it, so the
  --- disc adds only the difference. Made at the first press, hidden at rest.
  function draw.press_pour(t, radius, down, up)
    local holder = ui.Item { anchors = { fill = true } }
    local node, frame, disc
    local function make()
      frame = ui.SdfShape { shape = "box" }
      disc = ui.SdfShape { shape = "circle", operation = "intersect" }
      node = ui.Sdf { anchors = { fill = true }, visible = false, frame, disc,
        fill_color = function()
          local top, under = down(), up()
          if top.a >= 0.999 or under.a >= 0.999 then return top end
          return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
        end }
      ui.reparent(node, holder)
    end
    local was, running = false, nil
    morf.effect("kit.default.press_pour." .. tostring(holder), function()
      local on = t.down == true
      if on == was then return end
      was = on
      if running then running:stop() running = nil end
      if not node then make() end
      local W, H = t.width or 0, t.height or 0
      if on then
        local x, y = t.press_x or -1, t.press_y or -1
        if x < 0 or y < 0 then x, y = W / 2, H / 2 end
        local reach = 2 * math.sqrt(math.max(x, W - x) ^ 2 + math.max(y, H - y) ^ 2) + 2
        frame.x, frame.y, frame.width, frame.height, frame.radius = 0, 0, W, H, radius()
        disc.x, disc.y, disc.width, disc.height = x, y, 1e-3, 1e-3
        node.opacity, node.visible = 1, true
        running = morf.animation.play { { parallel = {
          { node = disc, property = "x", to = x - reach / 2, duration = 300, easing = "out_cubic" },
          { node = disc, property = "y", to = y - reach / 2, duration = 300, easing = "out_cubic" },
          { node = disc, property = "width", to = reach, duration = 300, easing = "out_cubic" },
          { node = disc, property = "height", to = reach, duration = 300, easing = "out_cubic" } } } }
      else
        running = morf.animation.play { { node = node, property = "opacity", to = 0, duration = 220, easing = "out_quad" },
          on_finished = function() if not was then node.visible = false end end }
      end
    end, { owner = holder })
    return holder
  end
end
