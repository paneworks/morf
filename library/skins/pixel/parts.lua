-- The pixel skin's pieces every drawing is built from: the motion tokens'
-- held steps, its lines, the foot a raised thing stands on, the hard shadow
-- of what floats, its grounds (a bar's, a card's, a floating one's, an
-- osd's, a sunk field's) and rows of blocks for meters and levels. Made once
-- per kit, as `draw.pixel`.
local morf = require("morf")
local ui = require("morf.ui")

return function(theme, draw)
  if draw.pixel then return draw.pixel end
  local P = theme.P
  local held = (theme.motion or {}).held or {}
  local px = { GRID = (theme.shape or {}).edge_grid or 2 }
  local GRID = px.GRID
  local black = morf.color("#000000")

  --- Motion `name`'s held tween: `{ duration, easing }` from the tokens.
  function px.held(name) return held[name] or held.tone end

  --- The line round what is pressed, typed in or floats.
  function px.line() local p = P() return p.strong and p.border or p.line_strong end

  --- The quieter line round what only holds things, and between them.
  function px.rule() local p = P() return p.strong and p.border or p.line end

  --- What floats casts: a hard shadow `deep` cells down and right (2),
  --- taken away while `shown()` is false.
  function px.shadow(shown, deep)
    local step = GRID * (deep or 2)
    return { "shadow", offset_x = step, offset_y = step, color = function()
      local p = P()
      if p.strong or (shown and not shown()) then return black:alpha(0) end
      return black:alpha(p.dark and 0.55 or 0.22)
    end }
  end

  --- A raised thing's foot: the cell inside its bottom line, shaded by
  --- `amount` (0.3); while `sunk()` the shade falls from the top instead.
  function px.foot(sunk, amount)
    local function down() if type(sunk) == "function" then return sunk() end return sunk == true end
    return { "inner", offset_y = function() return down() and 2 * GRID or -2 * GRID end, color = function()
      local p = P()
      if p.strong then return black:alpha(0) end
      return black:alpha(math.min(0.6, (amount or 0.3) * (p.dark and 1.4 or 1)))
    end }
  end

  local FILL = {
    bar = function(p) return p.headerbar_bg or p.window_bg end,
    card = function(p) return p.card_bg or p.surface_raised end,
    float = function(p) return p.popover_bg or p.card_bg end,
    osd = function(p) return p.surface_inverse or black end,
    sunk = function(p) return p.field or p.surface_side end,
  }
  local SIZE = { bar = "none", card = "large", float = "medium", osd = "small", sunk = "small" }
  local LINE = { card = px.rule, float = px.line, sunk = px.line }
  local PLACE = { "id", "x", "y", "z", "width", "height", "anchors", "visible", "opacity" }

  --- A ground filling what it is in: `kind` "bar", "card", "float",
  --- "osd" or "sunk"; `props` over a surface's. A card is lined quietly, a
  --- floating ground in the strong line on its shadow, a sunk one shaded
  --- under its top line.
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
    if LINE[kind] and props.border == nil then props.border = { color = LINE[kind] } end
    if props.depth == nil then
      if kind == "float" then props.depth = px.shadow() elseif kind == "sunk" then props.depth = px.foot(true, 0.12) end
    end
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
