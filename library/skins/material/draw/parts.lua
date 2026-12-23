-- What the material skin's drawings share: its grounds and lifts, the
-- state layer's tone, a shape morph of a surface's corners on the snappy
-- spring, a node's side along a panel's edge, and a shake. Made once a
-- kit: `require("skins.material.draw.parts")(theme, draw)`.
local morf = require("morf")

return function(theme, draw)
  if draw.material_parts then return draw.material_parts end
  local P, fade, get = theme.P, draw.fade, draw.get
  local R = theme.radius
  local motion = theme.motion
  local H = { get = get, effects = motion.effects or motion.spring, spatial = motion.spring,
    snappy = motion.spring_snappy }
  H.LIFT = { "shadow", offset_y = 2, blur = 8, opacity = 0.2 }
  H.HIGH = { "shadow", offset_y = 4, blur = 16, opacity = 0.24 }

  function H.ink() return P().ink end
  function H.dim() return P().ink_dim end
  --- The state layer: the ink (or `over()`) at `share`.
  function H.layer(share, over) return function() return fade(over and over() or P().ink, share) end end

  --- A spring token as an animation's easing; nil when motion is reduced.
  function H.easing(s)
    if type(s) == "table" and s.stiffness then
      return { spring = { mass = s.mass or 1, stiffness = s.stiffness, damping = s.damping } }
    end
  end

  --- A ground filling what it is in: `kind` "bar" (the header tone),
  --- "card" (raised, lifted), "float" (the container, lifted higher),
  --- "top" (the high container); `props` over it, a surface's.
  function H.ground(kind, props)
    props = props or {}
    props.anchors = props.anchors or { fill = true }
    props.size = props.size or (kind == "bar" and "none" or "large")
    if props.radius == nil and kind ~= "bar" then props.radius = kind == "card" and R.large or 22 end
    props.fill = props.fill or function()
      local p = P()
      if kind == "bar" then return p.header end
      if kind == "card" then return p.surface_raised end
      if kind == "top" then return p.surface_top end
      return p.surface_float
    end
    props.fill_motion = props.fill_motion or H.effects
    if kind ~= "bar" and props.depth == nil then props.depth = kind == "card" and H.LIFT or H.HIGH end
    props.border = props.border or { width = function() return P().strong and 2 or (kind == "bar" and 0 or 1) end,
      color = function() local p = P() return p.strong and p.ink or p.line end }
    return draw.surface(props)
  end

  --- Morphs every layer of surface `node` to the shape `shape()` gives (a
  --- radius, how far its corners are squared, the state it is for) on the
  --- snappy spring when the state changes; the first shape, one for a new
  --- size and every one with motion reduced are put at once.
  function H.morph(node, shape)
    local layers = {}
    for _, layer in pairs(draw.surface_of(node).layers) do
      layer.corner, layer.corner_mix = "square", 0
      layers[#layers + 1] = layer
    end
    local running, last_r, last_m, last_state
    morf.effect("material.morph." .. tostring(node), function()
      local r, m, state = shape()
      if r == last_r and m == last_m then return end
      local moved = last_state ~= nil and state ~= last_state
      last_r, last_m, last_state = r, m, state
      if running then running:stop() running = nil end
      local curve = H.easing(H.snappy)
      if not moved or not curve then
        for _, layer in ipairs(layers) do layer.radius, layer.corner_mix = r, m end
        return
      end
      local steps = {}
      for _, layer in ipairs(layers) do
        steps[#steps + 1] = { node = layer, property = "radius", to = r, easing = curve }
        steps[#steps + 1] = { node = layer, property = "corner_mix", to = m, easing = curve }
      end
      running = morf.animation.play { { parallel = steps } }
    end, { owner = node })
    return node
  end

  --- Anchors along the side of a panel or dock at `edge` that faces the
  --- screen (`inner`) or the screen's edge, and that side.
  function H.side(edge, inner)
    local opposite = { top = "bottom", bottom = "top", left = "right", right = "left" }
    local at = inner and (opposite[edge] or "bottom") or (edge or "bottom")
    local across = (at == "top" or at == "bottom") and { left = true, right = true } or { top = true, bottom = true }
    across[at] = true
    return across, at
  end

  --- A node that shakes sideways each time `count()` goes up, over the
  --- normal duration.
  function H.shake(node, count)
    local last = count()
    morf.effect("material.shake." .. tostring(node), function()
      local now = count()
      if now == last then return end
      last = now
      if theme.reduced or now == 0 then return end
      morf.animation.play { { node = node, property = "translate_x", duration = theme.duration.normal, keyframes = {
        { at = 0, value = 0 }, { at = 0.2, value = -8 }, { at = 0.45, value = 8 }, { at = 0.7, value = -4 },
        { at = 1, value = 0, easing = theme.ease.standard } } } }
    end, { owner = node })
    return node
  end

  draw.material_parts = H
  return H
end
