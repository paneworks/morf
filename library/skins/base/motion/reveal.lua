-- The base skin's reveal verb (lib.kit.motion): content shown or hidden
-- as a control grows or shrinks to it. `reveal(t, node, o)`: with
-- `o.edge = "top"` the content pours down from its top edge in drops;
-- otherwise it fades under a header `o.header` px tall. `edge(node, o)`: a
-- drawer's leading edge bowing as it slides. `arrive(parts, o)`: parts
-- coming in from where they hide, one after another.
local morf = require("morf")
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")

return function(theme, draw, verbs)
  local seq = 0
  local function key(name) seq = seq + 1 return "kit.default.disclosure." .. name .. "." .. seq end

  --- The content fading as it is revealed or hidden: a mask on `node`
  --- (the control) while it moves -- the header whole, the content part
  --- fading in after the header (or out) -- taken away once it settles.
  --- Returns a node to put in a slot, which owns the watch.
  local function reveal(t, node, H)
    local owner = ui.Item {}
    local was = t.expanded
    morf.effect(key("reveal"), function()
      local now = t.expanded
      if now == was then return end
      was = now
      if theme.reduced or not node then return end
      local part = ui.Rect { anchors = { fill = true, top_margin = H }, color = "#ffffff", opacity = now and 0 or 1 }
      local mask = ui.Item { anchors = { fill = true },
        ui.Rect { anchors = { left = true, right = true, top = true }, height = H, color = "#ffffff" }, part }
      node.mask = mask
      morf.animation.play { { node = part, property = "opacity", to = now and 1 or 0,
        duration = now and 320 or 140, easing = now and theme.ease.decelerate or "linear" },
        on_finished = function() if node.mask == mask then node.mask = nil end end }
    end, { owner = owner })
    return owner
  end

  --- A revealer's content pouring down from its top edge as it grows, and
  --- draining back up as it shrinks: while it moves, the control wears a
  --- mask of liquid whose front hangs in drops just short of the edge the
  --- control has reached; at rest it wears none.
  local DRIPS = { { 0.1, 0.7, 16 }, { 0.29, 1, 22 }, { 0.5, 0.6, 15 }, { 0.7, 0.9, 20 }, { 0.9, 0.65, 16 } }
  local function pour(t, node)
    local owner = ui.Item {}
    local full, last, settle, shapes = 0, nil, nil, nil
    -- The front: how far the drops hang below the body at height `h`.
    local function hang(h)
      if full <= 0 then return 0 end
      return math.min(h, 20 * math.sin(math.pi * math.max(0, math.min(1, h / full))))
    end
    local function shape(h)
      local W, drop = node.layout_width or 0, hang(h)
      local level = h - drop
      local body = shapes[1]
      body.x, body.y, body.width, body.height = -4, -4, W + 8, math.max(1e-3, level + 4)
      for i, drip in ipairs(DRIPS) do
        local s, d = shapes[i + 1], drip[3]
        s.x, s.y, s.width, s.height = W * drip[1] - d / 2, level - d, d, math.max(1e-3, d + drop * drip[2])
      end
    end
    -- (Made afresh each time: taking a mask away destroys it.)
    local function make()
      shapes = { ui.SdfShape { shape = "box" } }
      for _ = 1, #DRIPS do shapes[#shapes + 1] = ui.SdfShape { shape = "capsule", operation = "smooth_union" } end
      return ui.Sdf { fill_color = "#ffffff", blend = 14, table.unpack(shapes) }
    end
    -- Masked from the first frame it moves until it has kept still a moment;
    -- the height it rests at open is the one its drops are scaled to.
    morf.effect(key("pour"), function()
      local now, open = node.layout_height or 0, t.expanded
      if last == nil then
        last = now
        if open then full = now end
        return
      end
      if now == last then return end
      last = now
      if not shapes then node.mask = make() end
      shape(now)
      if settle then settle:cancel() end
      settle = morf.time.timer(60, function()
        settle, shapes = nil, nil
        node.mask = nil
        if t.expanded then full = node.layout_height or 0 end
      end, false)
    end, { owner = owner })
    return owner
  end

  function verbs.reveal(t, node, o)
    o = o or {}
    if o.edge == "top" then return pour(t, node) end
    return reveal(t, node, o.header or 0)
  end

  --- A drawer's leading edge as it slides: a distance-field mask on `node`
  --- whose middle runs ahead of its corners, flattening as it lands and
  --- bowing again as it leaves. `o`: `width`, `height`, `lead_left`,
  --- `opening`, `duration`.
  local lips = setmetatable({}, { __mode = "k" })
  function verbs.edge(node, o)
    if theme.reduced then return end
    local w, h, opening = o.width, o.height, o.opening
    if w <= 0 or h <= 0 then return end
    local c = math.max(16, math.min(36, w * 0.14))
    local mask = ui.Sdf { fill_color = "#ffffff", blend = c * 0.8 }
    local box = ui.SdfShape { shape = "box", y = -40, height = h + 80 }
    local lens = ui.SdfShape { shape = "ellipse", operation = "smooth_union", y = h * 0.06, height = h * 0.88 }
    ui.reparent(box, mask)
    ui.reparent(lens, mask)
    local from, to = opening and c or 0, opening and 0 or c
    local d, easing = o.duration, opening and "in_out_cubic" or "out_cubic"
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

  --- Parts `{ node, hidden, rest, order }` standing `o.progress` of the way
  --- from hidden to rest; with `o.release` carried there, each `o.lead` +
  --- `order` * `o.stagger` ms late, `on_done` once the last has landed.
  function verbs.arrive(parts, o)
    local progress, release = o.progress or 1, o.release
    local left = #parts
    local function landed()
      left = left - 1
      if left == 0 and release.on_done then release.on_done() end
    end
    for i, part in ipairs(parts) do
      local hidden, rest, props = draw.get(part.hidden), draw.get(part.rest), {}
      for property, value in pairs(rest) do
        local from = hidden[property] or value
        props[property] = from + (value - from) * progress
      end
      local own = release and { velocity = release.velocity, land = release.land, on_done = landed,
        delay = (o.lead or 0) + (part.order or i - 1) * (o.stagger or 35) }
      gesture.pose(part.node, props, own, theme.motion.spring_gentle)
    end
    if release and #parts == 0 and release.on_done then release.on_done() end
  end
end
