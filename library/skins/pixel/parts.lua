-- The pixel skin's pieces every drawing is built from: the motion tokens'
-- held steps, the hard shadow and bevel a raised field wears, its grounds
-- (a bar's, a card's, a floating one's, an osd's, a sunk trough's) and
-- rows of blocks for meters and levels. Made once per kit, as `draw.pixel`.
local morf = require("morf")
local ui = require("morf.ui")

return function(theme, draw)
  if draw.pixel then return draw.pixel end
  local P, fade = theme.P, draw.fade
  local held = (theme.motion or {}).held or {}
  local px = { GRID = (theme.shape or {}).edge_grid or 2 }
  local black, white = morf.color("#000000"), morf.color("#ffffff")

  --- Motion `name`'s held tween: `{ duration, easing }` from the tokens.
  function px.held(name) return held[name] or held.tone end

  --- The hard shadow a grid step down and right; `shown()` takes it away.
  function px.shadow(shown, deep)
    local step = px.GRID * (deep or 1)
    return { "shadow", offset_x = step, offset_y = step, color = function()
      local p = P()
      if p.strong or (shown and not shown()) then return black:alpha(0) end
      return p.dark and black:alpha(0.42) or fade(p.ink, 0.16)
    end }
  end

  --- The bevel's foot: a grid step of shade inside the bottom edge.
  function px.foot(sunk)
    return { "inner", offset_y = sunk and px.GRID or -px.GRID, color = function()
      local p = P()
      if p.strong then return black:alpha(0) end
      return black:alpha(p.dark and 0.26 or 0.1)
    end }
  end

  --- The bevel's catch light along the top edge of field `props`.
  function px.light(props, shown)
    props.rim_angle, props.rim_width = 0, 1
    props.rim_color = function()
      local p = P()
      if p.strong or (shown and not shown()) then return white:alpha(0) end
      return white:alpha(p.dark and 0.08 or 0.5)
    end
    return props
  end

  local FILL = {
    bar = function(p) return p.headerbar_bg or p.window_bg end,
    card = function(p) return p.card_bg or p.surface_raised end,
    float = function(p) return p.popover_bg or p.card_bg end,
    osd = function(p) return (p.surface_inverse or black):alpha(p.strong and 1 or 0.92) end,
    sunk = function(p) return p.field or p.surface_side end,
  }
  local SIZE = { bar = "none", card = "large", float = "medium", osd = "medium", sunk = "small" }
  local PLACE = { "id", "x", "y", "z", "width", "height", "anchors", "visible", "opacity" }

  --- A ground filling what it is in: `kind` "bar", "card", "float",
  --- "osd" or "sunk"; `props` over a surface's. A card and a floating
  --- ground are edged and raised on the hard shadow; a sunk one is shaded
  --- under its top edge.
  function px.ground(kind, props)
    props = props or {}
    if props[1] ~= nil then
      local holder = {}
      for _, key in ipairs(PLACE) do holder[key], props[key] = props[key], nil end
      for i = 1, #props do holder[i + 1], props[i] = props[i], nil end
      holder[1] = px.ground(kind, props)
      holder.anchors = holder.anchors or { fill = true }
      return ui.Item(holder)
    end
    props.anchors = props.anchors or { fill = true }
    props.size = props.size or SIZE[kind]
    local fill = FILL[kind] or FILL.card
    props.fill = props.fill or function() return fill(P()) end
    if kind ~= "bar" and kind ~= "osd" and props.border == nil then
      props.border = { color = function() local p = P() return p.strong and p.border or (p.line or p.border) end }
    end
    if props.depth == nil then
      if kind == "card" or kind == "float" then props.depth = { px.shadow(nil, kind == "float" and 2 or 1), px.foot() }
      elseif kind == "sunk" then props.depth = px.foot(true) end
    end
    if kind == "card" or kind == "float" then px.light(props) end
    return draw.surface(props)
  end

  --- One field of square blocks `o.block` px, `o.gap` apart, in `o.color`
  --- along `o.width`; `o`'s other keys place it.
  function px.row(o)
    local props = { height = o.block, fill_color = o.color,
      ui.SdfShape { shape = "box", anchors = { fill = true }, repeat_cell = o.block, repeat_gap = o.gap } }
    for key, value in pairs(o) do
      if key ~= "block" and key ~= "gap" and key ~= "color" then props[key] = value end
    end
    return ui.Sdf(draw.edged(props))
  end

  draw.pixel = px
  return px
end
