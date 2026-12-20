-- The base skin's change verbs (lib.kit.motion): `morph`, digits that
-- melt into their new ones; `text_morph`, text whose outline melts into
-- its next value; `busy`, the spinner's liquid arc; `busy_bar`, a busy
-- bar's slug; `stretch`, how a moving body squashes and stretches.
local morf = require("morf")
local ui = require("morf.ui")

-- SVG path data for an arc of `sweep` degrees clockwise from `from` (0 at
-- twelve o'clock), radius `r` about `(cx, cy)`.
local function arc(cx, cy, r, from, sweep)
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

return function(theme, draw, verbs)
  local P = theme.P
  local get = draw.get

  --- Digits as the letters of one distance field (`o.text`, a binding):
  --- when the number changes each digit morphs into its new one, counted
  --- from the end, as they slide to where they sit; one that comes or goes
  --- fades. `o.width`, `o.height`, `o.align` ("left", "center",
  --- "right"), `o.font_size`, `o.font_weight`, `o.color`, `o.max` (6
  --- digits). Returns the node and `drawn()`: whether the field shows the
  --- text, which it does while it is only digits.
  function verbs.morph(o)
    local fs, weight, N = o.font_size or theme.size.normal, o.font_weight or 400, o.max or 6
    local cap, room = fs * 0.73, fs * 1.4
    local function ok(s) return #s > 0 and #s <= N and s:match("^%d+$") ~= nil end
    local function at(s, j) local k = #s - j + 1 return k >= 1 and s:sub(k, k) or "" end
    local function value() return tostring(o.text() or "") end
    local key = tostring(o)
    local now_text = value()
    local function height() return (type(o.height) == "function" and o.height() or o.height) or math.ceil(fs * 1.3) end
    local node = ui.Item { width = o.width, height = height }
    local active = morf.signal("kit.digits.active." .. key, false)
    local target, progress, probes, shapes, fresh, field
    local busy, pending, sliding, moving = false, nil, false, nil
    local glide = { duration = theme.reduced and 0 or 280, easing = "in_out_cubic" }
    local start
    local function build(initial)
      target = morf.signal("kit.digits.target." .. key, initial)
      progress = morf.signal("kit.digits.morph." .. key, 0)
      probes, shapes, fresh = {}, {}, {}
      for k = 1, N do
        probes[k] = draw.text { text = function() local s = target:get() return k <= #s and s:sub(1, k) or "" end,
          font_size = fs, font_weight = weight, opacity = 0, accessible_hidden = true }
        local c = at(initial, k)
        if not ok(initial) or c == "" then c = "0" end
        shapes[k] = ui.SdfShape { shape = "glyph", glyph = c, glyph_morph_to = c, font_family = theme.font,
          font_weight = weight, width = room, height = cap, y = function() return (height() - cap) / 2 end,
          visible = function() return k <= #target:get() + 1 end,
          opacity = function() local s = target:get() return (ok(s) and at(s, k) ~= "") and 1 or 0 end,
          behavior = { opacity = { duration = theme.reduced and 0 or 140 } } }
      end
      local list = { anchors = { fill = true }, fill_color = o.color or function() return P().window_fg end,
        visible = function() return ok(target:get()) end,
        morph_progress = function() return progress:get() end,
        behavior = { morph_progress = { duration = glide.duration, easing = glide.easing, on_finished = function()
          if progress:get() < 1 then return end
          for j = 1, N do shapes[j].glyph = shapes[j].glyph_morph_to end
          progress:set(0)
          busy = false
          if pending then
            local text = pending
            pending = nil
            morf.time.timer(16, function() if text ~= now_text and not busy then start(text) end end, false)
          else
            active:set(false)
          end
        end } } }
      for j = 1, N do list[j] = shapes[j] end
      field = ui.Sdf(list)
      morf.effect("kit.digits.place." .. key, function()
        local n = #now_text
        local widths = { [0] = 0 }
        for k = 1, math.min(n, N) do
          local w = probes[k].layout_width
          if w == nil then return end
          widths[k] = w > 0 and w or (k * fs * 0.58)
        end
        if not ok(now_text) then return end
        local W = (type(o.width) == "function" and o.width() or o.width) or 0
        local off = 0
        if o.align == "right" then off = W - widths[n] elseif o.align == "center" then off = (W - widths[n]) / 2 end
        if moving then moving:stop() moving = nil end
        local tracks = {}
        for j = 1, n do
          local k = n - j + 1
          local x = off + (widths[k - 1] + widths[k]) / 2 - room / 2
          if sliding and not fresh[j] then
            tracks[#tracks + 1] = { node = shapes[j], property = "x", to = x, duration = glide.duration,
              easing = glide.easing }
          else shapes[j].x = x end
        end
        sliding, fresh = false, {}
        if #tracks > 0 then moving = morf.animation.play { { parallel = tracks }, on_finished = function() moving = nil end } end
      end, { owner = field })
      for k = 1, N do ui.reparent(probes[k], node) end
      ui.reparent(field, node)
    end
    start = function(text)
      local was = ok(now_text) and now_text or ""
      now_text = text
      local digits = ok(text)
      for j = 1, N do
        local c, before = digits and at(text, j) or "", at(was, j)
        fresh[j] = before == "" and c ~= ""
        if c == "" then shapes[j].glyph_morph_to = shapes[j].glyph
        elseif fresh[j] or theme.reduced then shapes[j].glyph, shapes[j].glyph_morph_to = c, c
        else shapes[j].glyph_morph_to = c end
      end
      sliding = digits and was ~= "" and not theme.reduced
      target:set(text)
      if not sliding then
        active:set(false)
        return
      end
      active:set(true)
      busy = true
      progress:set(1)
    end
    morf.effect("kit.digits." .. key, function()
      local text = value()
      if text == now_text then pending = nil return end
      if now_text == "" then now_text = text return end
      if not field then
        require("lib.kit.props").untracked(function()
          build(now_text)
          active:set(true)
          start(text)
        end)
        return
      end
      if busy then pending = text return end
      start(text)
    end, { owner = node })
    return node, function() return active:get() and target ~= nil and ok(target:get()) end
  end

  -- The spinner's arc: a uniform round-capped ring segment that stretches and
  -- gathers as it turns.
  local PERIOD, SAMPLES, LEAD, REST = 1600, 48, 270, 20
  local function in_out(u) return u < 0.5 and 4 * u ^ 3 or 1 - (-2 * u + 2) ^ 3 / 2 end
  local function ends(u)
    return 90 * u + LEAD * in_out(math.min(1, u / 0.55)), 90 * u + LEAD * in_out(math.max(0, (u - 0.45) / 0.55)) - REST
  end
  local function liquid_arc(size, stroke, color, rc)
    local c, o = size / 2, rc + stroke / 2
    local ring = ui.SdfShape { shape = "ring", x = c - o, y = c - o, width = 2 * o, height = 2 * o, thickness = stroke }
    local pie = ui.SdfShape { shape = "pie", operation = "intersect", x = 0, y = 0, width = size, height = size }
    local tail = ui.SdfShape { shape = "circle", operation = "union", width = stroke, height = stroke }
    local head_cap = ui.SdfShape { shape = "circle", operation = "union", width = stroke, height = stroke }
    local keys = {}
    local function key(node, property, u, value)
      keys[node] = keys[node] or {}
      keys[node][property] = keys[node][property] or {}
      table.insert(keys[node][property], { at = u, value = value })
    end
    local function on_ring(theta, d)
      local a = math.rad(theta - 90)
      return c + rc * math.cos(a) - d / 2, c + rc * math.sin(a) - d / 2
    end
    for s = 0, SAMPLES do
      local u = s / SAMPLES
      local head, back = ends(u)
      key(pie, "rotation", u, (head + back) / 2)
      key(pie, "angle", u, head - back)
      local tx, ty = on_ring(back, stroke)
      key(tail, "x", u, tx)
      key(tail, "y", u, ty)
      local hx, hy = on_ring(head, stroke)
      key(head_cap, "x", u, hx)
      key(head_cap, "y", u, hy)
    end
    local tracks = {}
    for node, properties in pairs(keys) do
      for property, list in pairs(properties) do
        node[property] = list[1].value
        tracks[#tracks + 1] = { node = node, property = property, duration = PERIOD, keyframes = list }
      end
    end
    return ui.Sdf { anchors = { fill = true }, fill_color = color, blend = 0, ring, pie, tail, head_cap }, tracks
  end

  --- libadwaita's spinner, `size` across, in `color` (the window's ink): an arc
  --- of liquid on a faint ring that draws out and gathers as it turns
  --- (with motion reduced, a still arc). `props.active()` runs it; stopped,
  --- it rests as the faint ring.
  function verbs.busy(size, color, props)
    props = props or {}
    local active = props.active or function() return true end
    local stroke = math.max(2, size / 9)
    local r = size / 2 - stroke * 0.7
    local ink = (theme.extra or {}).spinner_ink or "window_fg"
    color = color or function() return P()[ink] end
    local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
      visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading",
      ui.Path { anchors = { fill = true }, view_box = { 0, 0, size, size }, d = arc(size / 2, size / 2, r, 0, 360),
        fill_color = "transparent", stroke_width = stroke, stroke_color = function() return draw.fade(get(color), 0.15) end } }
    if theme.reduced then
      ui.reparent(ui.Path { anchors = { fill = true }, view_box = { 0, 0, size, size }, d = arc(size / 2, size / 2, r, 0, 100),
        visible = function() return active() end,
        fill_color = "transparent", stroke_width = stroke, stroke_cap = "round", stroke_color = color }, node)
      return node
    end
    local sdf, tracks = liquid_arc(size, stroke, color, r)
    sdf.visible = function() return active() end
    ui.reparent(sdf, node)
    local running
    morf.effect("kit.default.spinner." .. tostring(sdf), function()
      local on = active() and (props.visible == nil or get(props.visible) ~= false)
      if on and not running then
        running = morf.animation.play { loops = "forever", { parallel = tracks } }
      elseif not on and running then
        running:stop() running = nil
      end
    end, { owner = sdf })
    return node
  end

  -- A busy bar's slug of liquid, `W` along a track `th` thick: it runs to
  -- the far end and back, drawing out as it sets off with its tail lagging
  -- and gathering against the end, thinner the longer it is; a bead lags
  -- behind on a thread and runs back in as it stops.
  local SLUG_PERIOD, SLUG_SAMPLES = 1800, 36
  function verbs.busy_bar(W, th, color)
    local L = math.max(24, W * 0.22)
    local travel = math.max(0, W - L)
    local body = ui.SdfShape { shape = "capsule" }
    local thread = ui.SdfShape { shape = "capsule", operation = "smooth_union" }
    local bead = ui.SdfShape { shape = "circle", operation = "smooth_union" }
    local keys = {}
    local function key(node, property, u, value)
      keys[node] = keys[node] or {}
      keys[node][property] = keys[node][property] or {}
      table.insert(keys[node][property], { at = u, value = value })
    end
    for s = 0, SLUG_SAMPLES do
      local u = s / SLUG_SAMPLES
      local back = u * 2 > 1
      local half = back and u * 2 - 1 or u * 2
      local lead = in_out(math.min(1, half / 0.94))
      local tail = in_out(math.max(0, (half - 0.06) / 0.94))
      local drag = in_out(math.max(0, (half - 0.15) / 0.85))
      local left, right, bx
      if back then
        left, right, bx = travel * (1 - lead), L + travel * (1 - tail), L + travel * (1 - drag)
      else
        left, right, bx = travel * tail, L + travel * lead, travel * drag
      end
      local h = th * math.max(0.62, math.min(1, math.sqrt(L / math.max(1, right - left))))
      for property, value in pairs { x = left, y = (th - h) / 2, width = right - left, height = h } do
        key(body, property, u, value)
      end
      local cx = back and bx - th * 0.6 or bx + th * 0.6
      local near = back and right or left
      local out = math.max(0, math.min(1, (math.abs(near - cx) - th * 0.6) / (th * 1.5)))
      local d, t = math.max(1e-3, th * 0.75 * out), math.max(1e-3, th * 0.3 * out)
      for property, value in pairs { x = cx - d / 2, y = (th - d) / 2, width = d, height = d } do
        key(bead, property, u, value)
      end
      for property, value in pairs { x = math.min(cx, near), y = (th - t) / 2, width = math.max(1e-3, math.abs(near - cx)), height = t } do
        key(thread, property, u, value)
      end
    end
    local tracks = {}
    for node, properties in pairs(keys) do
      for property, list in pairs(properties) do
        node[property] = list[1].value
        tracks[#tracks + 1] = { node = node, property = property, duration = SLUG_PERIOD, keyframes = list }
      end
    end
    return ui.Sdf { anchors = { fill = true }, fill_color = color, blend = th * 0.7, body, thread, bead }, tracks
  end

  --- The squash and stretch of a body riding a track: `"body"`, a liquid
  --- body's; `"knob"`, a scale's knob, none with motion reduced.
  local morphs = 0
  --- Text that turns into its next value: `props` as `draw.text`'s, its
  --- `text` a value or a binding. On a change the new words stand at once
  --- and the old ones' outline melts into them over the normal duration;
  --- with motion reduced they only change. Returns the node.
  function verbs.text_morph(props)
    local source = props.text
    local function wanted() return tostring(get(source) or "") end
    local shown = wanted()
    props.text = shown
    local node = draw.text(props)
    local token = 0
    morphs = morphs + 1
    morf.effect("kit.default.text_morph." .. morphs, function()
      local now = wanted()
      if now == shown then return end
      node.morph_to, node.morph_progress, node.text = shown, 1, now
      shown = now
      token = token + 1
      local mine, d = token, theme.duration.normal
      if d <= 0 then
        node.morph_to, node.morph_progress = "", 0
        return
      end
      morf.animation.play { { node = node, property = "morph_progress", to = 0, duration = d,
        easing = theme.ease.standard }, on_finished = function(reason)
        if reason == "completed" and mine == token then node.morph_to = "" end
      end }
    end, { owner = node })
    return node
  end

  function verbs.stretch(kind)
    if kind == "knob" then
      return not theme.reduced and { stiffness = 420, damping = 14, scale = 0.08, max = 0.3 } or nil
    end
    return { stiffness = 300, damping = 18, scale = 0.1, max = 0.2 }
  end
end
