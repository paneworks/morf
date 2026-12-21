-- The material skin's shape verbs (skins.material.motion): `body`, a
-- liquid plate that travels as a drop and drags a droplet of itself after
-- it through a round seam; `focus`, a ring swelling out of where focus
-- came in on the spatial spring; `edge`, a drawer's lip that bulges as a
-- drop and flattens on the spatial curve; `morph` and `text_morph`,
-- base's melting glyphs, each new value landing with a spring's bounce.
local morf = require("morf")
local ui = require("morf.ui")

return function(M, H)
  local tok, ms, still, get, seam, step = H.tok, H.ms, H.still, H.get, H.seam, H.step

  --- A liquid body of `o.color` and `o.radius` (a number, or a function
  --- of its height) riding `o.track` (made when not given), edged by
  --- `o.stroke`, raised `o.depth`, `o.extra` riding it. On a journey it
  --- travels as a drop while a droplet of itself follows on the gentle
  --- spring, melted to it by the skin's seam until it lands. Returns
  --- `{ node, track, go(box[, duration]), place(box) }`.
  function M.body(_, o)
    local track = o.track or ui.Item { visible = o.visible }
    track.stretch = M.stretch(nil, "body")
    for _, node in ipairs(o.extra or {}) do ui.reparent(node, track) end
    local drop = ui.Item {}
    local function r()
      if type(o.radius) == "function" then return o.radius(track.height or 0) end
      return o.radius or 0
    end
    local field = { anchors = { fill = true }, fill_color = o.color, blend = 0, blend_profile = "circular",
      ui.SdfShape { shape = "box", track = track, radius = r },
      ui.SdfShape { shape = "box", track = drop, operation = "smooth_union",
        radius = function() return math.min(drop.width or 0, drop.height or 0) / 2 end } }
    if o.stroke then field.stroke_color, field.stroke_width = o.stroke, 1 end
    if o.depth then
      field.shadow_color = H.role("shade")
      field.shadow_blur, field.shadow_offset_y = 2 + o.depth * 2, o.depth
    end
    local sdf = ui.Sdf(field)
    local h = { track = track, node = ui.Item { anchors = { fill = true }, sdf, track, drop } }
    local running, moving
    local function inner(b) return { b[1] + b[3] * 0.2, b[2] + b[4] * 0.2, b[3] * 0.6, b[4] * 0.6 } end
    local function stop()
      if running then running:stop() running = nil end
      if moving then moving:stop() moving = nil end
    end
    function h.place(b)
      stop()
      local i = inner(b)
      sdf.blend = 0
      track.x, track.y, track.width, track.height = b[1], b[2], b[3], b[4]
      drop.x, drop.y, drop.width, drop.height = i[1], i[2], i[3], i[4]
    end
    function h.go(b, duration)
      local a = { track.x or b[1], track.y or b[2], track.width or b[3], track.height or b[4] }
      if a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] then return end
      if still() then return h.place(b) end
      stop()
      local d, i = duration or ms("duration_long"), inner(b)
      local steps = { { node = sdf, property = "blend", duration = d, keyframes = {
        { at = 0, value = 0 }, { at = 0.2, value = seam() }, { at = 0.7, value = seam() }, { at = 1, value = 0 } } } }
      for k, property in ipairs { "x", "y", "width", "height" } do
        steps[#steps + 1] = step(drop, property, i[k], "spring_gentle")
      end
      running = morf.animation.play { { parallel = steps } }
      moving = M.travel(nil, track, a, b, d)
      return d
    end
    return h
  end

  --- Focus arriving at `node`: `disc`, the shape cutting its ring, swells
  --- out of `o.x()` across the middle of `o.size()` on the spatial spring
  --- while `o.on()`, and drains back on the effects spring once not.
  function M.focus(_, node, disc, o)
    local was, running
    morf.effect("material.focus." .. tostring(node), function()
      local on = o.on() == true
      if on == was then return end
      was = on
      local w, h = o.size()
      local cx = math.max(0, math.min(w, o.x()))
      local cy = h / 2
      local reach = 2 * math.sqrt(math.max(cx, w - cx) ^ 2 + cy ^ 2) + 8
      if running then running:stop() running = nil end
      if on and still() then return H.disc(disc, cx, cy, reach) end
      if on then disc.x, disc.y, disc.width, disc.height = cx, cy, 0, 0 end
      local D = on and reach or 0
      local steps = {}
      for property, value in pairs { x = cx - D / 2, y = cy - D / 2, width = D, height = D } do
        steps[#steps + 1] = step(disc, property, value, on and "spring" or "effects")
      end
      running = morf.animation.play { { parallel = steps } }
    end, { owner = node })
  end

  --- A drawer's leading edge as it slides (`o.width`, `o.height`,
  --- `o.lead_left`, `o.opening`, `o.duration`): a mask on `node` whose
  --- middle bulges ahead of its corners through a round seam, flattening on
  --- the spatial curve as it lands and bowing again as it leaves.
  local lips = setmetatable({}, { __mode = "k" })
  function M.edge(_, node, o)
    if still() then return end
    local w, h, opening = o.width, o.height, o.opening
    if w <= 0 or h <= 0 then return end
    local c = math.max(18, math.min(44, w * 0.16))
    local mask = ui.Sdf { fill_color = "#ffffff", blend = c, blend_profile = "circular" }
    local box = ui.SdfShape { shape = "box", y = -40, height = h + 80 }
    local lens = ui.SdfShape { shape = "ellipse", operation = "smooth_union", y = h * 0.04, height = h * 0.92 }
    ui.reparent(box, mask)
    ui.reparent(lens, mask)
    local from, to = opening and c or 0, opening and 0 or c
    local d, easing = o.duration or ms("duration_long"), tok(opening and "easing_spatial" or "easing_out")
    local steps = {}
    local function go(shape, property, a, b)
      shape[property] = a
      steps[#steps + 1] = { node = shape, property = property, from = a, to = b, duration = d, easing = easing }
    end
    if o.lead_left then
      go(box, "x", from, to)
      go(lens, "x", 0, 0)
    else
      box.x = -40
      go(lens, "x", w - 2 * from, w - 2 * to)
    end
    go(box, "width", w + 40 - from, w + 40 - to)
    go(lens, "width", 2 * from, 2 * to)
    lips[node] = (lips[node] or 0) + 1
    local mine = lips[node]
    node.mask, node.mask_invert = mask, false
    pcall(morf.animation.play, { { parallel = steps }, on_finished = function()
      if lips[node] == mine then node.mask = nil end
    end })
  end

  -- Each new value of `text` (a binding) lands on `node` with a dip that
  -- springs back on the spatial spring.
  local function bounce(node, text, depth)
    local last = tostring(get(text) or "")
    morf.effect("material.bounce." .. tostring(node), function()
      local now = tostring(get(text) or "")
      if now == last then return end
      last = now
      if still() then return end
      node.translate_y = depth
      morf.animation.play { step(node, "translate_y", 0, "spring") }
    end, { owner = node })
  end

  --- Digits that melt into their new ones (base's `morph`), each value
  --- landing with a dip that springs back.
  function M.morph(base, o)
    local node, drawn = base(o)
    bounce(node, o.text, math.max(2, (o.font_size or 14) * 0.2))
    return node, drawn
  end

  --- Text whose outline melts into its next value (base's `text_morph`),
  --- each value landing with a dip that springs back.
  function M.text_morph(base, props)
    local source = props.text
    local node = base(props)
    bounce(node, source, math.max(2, (props.font_size or 14) * 0.15))
    return node
  end
end
