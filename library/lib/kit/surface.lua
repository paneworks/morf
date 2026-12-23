-- Surfaces: a control's plate, border, state layers and focus ring drawn
-- as one distance field (ui.Sdf), cut, edged and joined the way the skin's
-- `shape` tokens say (contract.lua, `M.shape`). `attach(theme, draw)`
-- gives a kit's drawing helpers `draw.surface`, `draw.region` and
-- `draw.surface_of`; docs/UI.md, "Surfaces", is the reference.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

--- The state layers in the order they paint: a later one covers an earlier.
M.STATES = { "hover", "selected", "checked", "press", "disabled" }
local STATES = M.STATES

-- Each state's layer opacity, read from a control's live state `t`.
local SHOWN = {
  hover = function(t) return function() return t.hovered and 1 or 0 end end,
  selected = function(t) return function() return t.selected and 1 or 0 end end,
  checked = function(t) return function() return t.checked and 1 or 0 end end,
  press = function(t) return function() return t.down and 1 or 0 end end,
  disabled = function(t) return function() return t.enabled == false and 1 or 0 end end,
}

-- The field's own properties a holder's `behavior` gives the field.
local FIELD = { stroke_color = true, stroke_width = true, shadow_color = true, shadow_blur = true,
  shadow_spread = true, shadow_offset_x = true, shadow_offset_y = true, softness = true, blend = true }

local EMPTY = {}

-- Whether a state paints over a selected or checked tone when it shows.
local ATOP = { press = true, disabled = true }

-- Points made control `control` (lib.kit.control's) at `plate`, so it is
-- hit where the plate covers.
local function hit_by(control, plate)
  if control and plate and require("lib.kit.control").is_control(control) then control.hit_shape = plate end
end

-- Base's look, for a tokens table that names no shape.
local FALLBACK = { corner = { small = { kind = "round", radius = 6 } }, edge = "smooth", edge_grid = 1,
  seam = { profile = "quadratic", blend = 0 }, stroke = { width = 1 }, focus_ring_width = 2, depth = {} }

-- Takes a surface spec's own keys out of it, leaving the field's props.
local function own_of(spec)
  local o = { size = spec.size, radius = spec.radius, fill = spec.fill, border = spec.border, focus = spec.focus,
    focus_color = spec.focus_color, focus_width = spec.focus_width, states = spec.states, on = spec.on, t = spec.t,
    motion = spec.motion, shadow = spec.shadow, depth = spec.depth, track = spec.track, control = spec.control,
    plate = spec.plate, fill_motion = spec.fill_motion, shape = spec.shape }
  spec.size, spec.radius, spec.fill, spec.border, spec.focus, spec.focus_color = nil, nil, nil, nil, nil, nil
  spec.focus_width, spec.states, spec.on, spec.t, spec.motion, spec.shadow = nil, nil, nil, nil, nil, nil
  spec.depth, spec.track, spec.control, spec.plate, spec.fill_motion, spec.shape = nil, nil, nil, nil, nil, nil
  return o
end

function M.attach(theme, draw)
  if draw.surface then return draw end
  local shape = theme.shape or FALLBACK
  local corners = shape.corner or FALLBACK.corner
  local grid = shape.edge_grid or 1
  local edge = shape.edge or "smooth"
  local seam = shape.seam or FALLBACK.seam
  local line = shape.stroke or FALLBACK.stroke
  local stroke = line.width or 1
  local traced = line.dash ~= nil or line.trim_start ~= nil or line.trim_end ~= nil
  local depths = shape.depth or FALLBACK.depth
  local ring = shape.focus_ring_width or 2
  local flat = shape.flat == true
  local made = setmetatable({}, { __mode = "k" })

  local function get(v) if type(v) == "function" then return v() end return v end
  local fade_in
  local function quick() fade_in = fade_in or draw.quick() return fade_in end
  local function border_color() return theme.P().border end
  local function focus_color() return theme.P().focus end

  --- The corner token of a size class: `{ kind, radius }`.
  local function corner_of(size) return corners[size or "small"] or corners.small or FALLBACK.corner.small end
  draw.corner = corner_of

  -- Sets a box's corners: `token`'s kind at radius `r` (a number, binding,
  -- or four of them from the top left).
  local function cut(props, token, r)
    if type(r) == "table" then
      props.top_left_radius, props.top_right_radius = r[1] or 0, r[2] or 0
      props.bottom_right_radius, props.bottom_left_radius = r[3] or 0, r[4] or 0
    else
      props.radius = r
    end
    if token.kind ~= "round" then props.corner = token.kind end
    return props
  end

  -- A steps corner on `node` cut in as many steps as the grid fits in
  -- radius `r` (the largest of four), which half of `box`'s shorter laid
  -- out side caps, or on a pixel edge a quarter, as the field draws it.
  -- A radius other than `token`'s is cut no deeper than size class `full`
  -- nor than a third of that side, so a pill stays a bar and a dot a dot.
  local deepest = (corners.full or {}).radius or math.huge
  -- A number is set once, by the side known when it is made (`least`, or
  -- `box`'s own), and left to whoever moves it; a binding follows its box.
  local function stepped(node, r, box, token, least)
    if type(r) ~= "table" and edge ~= "pixel" and r ~= token.radius then
      local asked = r
      local function cap(v, side)
        v = math.min(v or 0, deepest)
        local third = math.floor(side / 3)
        return side <= 0 and v or third < grid and 0 or math.min(v, third)
      end
      if type(asked) == "function" then
        r = function() return cap(asked(), math.min(box.layout_width or 0, box.layout_height or 0)) end
      else
        r = cap(asked, least or math.min(box.width or 0, box.height or 0))
      end
      node.radius = r
    end
    node.corner_steps = function()
      local w, h, most = box.layout_width or 0, box.layout_height or 0, 0
      if type(r) == "table" then
        for i = 1, 4 do most = math.max(most, get(r[i]) or 0) end
      else
        most = get(r) or 0
      end
      if edge == "pixel" then
        local cells = math.floor(math.min(w, h) / grid + 0.5)
        return math.max(1, math.min(math.floor(most / grid + 0.5), math.floor(cells / 4)))
      end
      return math.max(1, math.floor(math.min(most, w / 2, h / 2) / grid + 0.5))
    end
    return node
  end

  --- An SdfShape box of `props` cut as the tokens cut size class `size`,
  --- at `radius` when given.
  function draw.box(props, size, radius)
    props.shape = props.shape or "box"
    local token = corner_of(size)
    if radius == nil then radius = token.radius end
    local node = ui.SdfShape(cut(props, token, radius))
    if token.kind == "steps" then stepped(node, radius, props.track or node, token) end
    return node
  end

  --- `props` (a ui.Sdf's) edged as the tokens edge every field.
  local function edged(props)
    if edge ~= "smooth" then props.edge, props.edge_grid = edge, grid end
    return props
  end
  draw.edged = edged

  -- One depth token on field `props`: `d` a name or `{ name, ... }` with
  -- fields over the token's. `shadow` drops a shadow, `glow` lights round
  -- the edge in the accent, `inner` shades within it.
  local function deepened(props, d)
    local name, over = d, EMPTY
    if type(d) == "table" then name, over = d[1], d end
    local token = depths[name] or EMPTY
    local opacity = over.opacity or token.opacity or 0
    if flat and name ~= "glow" then return end
    local color = over.color or function()
      local p = theme.P()
      local c = name == "glow" and (p.accent_bg or p.focus) or p.shade
      return c:alpha((c.a or 1) * get(opacity))
    end
    local blur, spread, dy = over.blur or token.blur, over.spread or token.spread, over.offset_y or token.offset_y
    local dx = over.offset_x or token.offset_x
    if name == "glow" then
      props.glow_color, props.glow_radius, props.glow_falloff = color, blur, over.falloff
    elseif name == "inner" then
      props.inner_shadow_color, props.inner_shadow_blur, props.inner_shadow_spread = color, blur, spread
      props.inner_shadow_offset_x, props.inner_shadow_offset_y = dx, dy
    else
      props.shadow_color, props.shadow_blur, props.shadow_spread = color, blur, spread
      props.shadow_offset_x, props.shadow_offset_y = dx, dy
    end
  end

  -- A width of `w` px (or a binding of one) in whole cells of a pixel edge's
  -- grid, one at least.
  local function celled(w)
    if edge ~= "pixel" then return w end
    if type(w) == "function" then return function() return celled(w()) end end
    return w > 0 and math.max(grid, math.floor(w / grid + 0.5) * grid) or w
  end

  -- A drop shadow from `shadow` (`{ color, blur, spread, offset_x,
  -- offset_y }`) and the depth tokens `depth` names: one, or a list. On a
  -- pixel edge it is hard, as far right as it falls; a flat skin casts none.
  local function lifted(props, o)
    local s, d = not flat and o.shadow or nil, o.depth
    if s ~= nil and edge == "pixel" then
      local fall = celled(s.offset_y or grid)
      props.shadow_color, props.shadow_blur, props.shadow_spread = s.color, 0, 0
      props.shadow_offset_x, props.shadow_offset_y = fall, fall
    elseif s ~= nil then
      props.shadow_color, props.shadow_blur, props.shadow_spread = s.color, s.blur, s.spread
      props.shadow_offset_x, props.shadow_offset_y = s.offset_x, s.offset_y
    end
    if type(d) == "table" and (d[2] ~= nil or type(d[1]) == "table") then
      for i = 1, #d do deepened(props, d[i]) end
    elseif d ~= nil then
      deepened(props, d)
    end
    return props
  end

  -- The outline: the border, given way to the focus ring while `focus()`,
  -- dashed and trimmed as the `stroke` token says.
  local function outlined(props, o)
    local border, focus = o.border, o.focus
    if not border and not focus then return props end
    if focus == true then
      local t = o.t
      focus = function() return t.visual_focus == true end
    end
    local bw, bc = 0, border_color
    if border then
      bw, bc = border.width, border.color or border_color
      if bw == nil then bw = stroke end
      bw = celled(bw)
    end
    props.stroke_alignment = "inside"
    if traced then
      props.stroke_dash, props.stroke_dash_offset = line.dash, line.dash_offset
      props.stroke_trim_start, props.stroke_trim_end = line.trim_start, line.trim_end
    end
    if focus then
      local fw, fc = celled(o.focus_width or ring), o.focus_color or focus_color
      props.stroke_width = function() if focus() then return fw end return get(bw) end
      props.stroke_color = function() if focus() then return get(fc) end return get(bc) end
    else
      props.stroke_width, props.stroke_color = bw, bc
    end
    return props
  end

  -- Edges, outlines and lifts field `props` as `o` (a surface's own keys) says.
  local function dressed(props, o)
    if edge ~= "smooth" then props.edge, props.edge_grid = edge, grid end
    if o.border or o.focus then outlined(props, o) end
    if o.shadow ~= nil or o.depth ~= nil then lifted(props, o) end
    return props
  end

  -- `color` over `under()`: a field's layer takes the place of what it
  -- covers, so a tone more see-through than the one below carries it along.
  local function over(color, under)
    if type(color) == "string" then color = morf.color(color) end
    if type(color) ~= "function" and (color.a or 1) >= 1 then return color end
    return function()
      local top = get(color)
      if type(top) == "string" then top = morf.color(top) end
      if top == nil or (top.a or 1) >= 1 then return top end
      local below = under()
      if type(below) == "string" then below = morf.color(below) end
      if below == nil or top.a >= (below.a or 1) then return top end
      return top:composite(below)
    end
  end

  -- The plate and the state layers of `o` (a surface's own keys), into
  -- `into` (a list), each a box at `o.track` (or filling the field).
  local function layers(o, into, join)
    local out = {}
    local track = o.track
    local token = corner_of(o.size)
    local r = o.radius
    if r == nil then r = token.radius end
    local form = o.shape
    local steps = token.kind == "steps" and form == nil
    local function box(props)
      if type(form) == "table" then
        for k, v in pairs(form) do if k ~= 1 then props[k] = v end end
        props.shape = form[1]
      elseif form then
        props.shape = form
      end
      if track then props.track = track else props.anchors = { fill = true } end
      local node = ui.SdfShape(cut(props, token, r))
      if steps then stepped(node, r, track or node, token, o.least) end
      into[#into + 1] = node
      return node
    end
    if o.plate ~= false then
      out.plate = box { shape = "box", fill_color = o.fill or "transparent", operation = join, hit = "fill",
        behavior = o.fill_motion and { fill_color = o.fill_motion } or nil }
    end
    local states = o.states
    if states then
      local on, motion, t = o.on, o.motion or quick(), o.t
      local marked = {}
      local plated = o.plate ~= false and o.fill ~= nil and o.fill ~= "transparent"
      local function plate() if plated then return get(o.fill) end end
      local function under()
        for i = #marked, 1, -1 do if marked[i].opacity() > 0 then return marked[i].tone() end end
        return plate()
      end
      for i = 1, #STATES do
        local name = STATES[i]
        local color = states[name]
        if color ~= nil then
          local when, opacity = on and on[name], nil
          if when then opacity = function() return when() and 1 or 0 end
          elseif t then opacity = SHOWN[name](t)
          else error(("surface: state %q needs `t` or `on.%s`"):format(name, name), 3) end
          local tone = color
          if plated or #marked > 0 then tone = over(color, ATOP[name] and #marked > 0 and under or plate) end
          if name == "selected" or name == "checked" then
            marked[#marked + 1] = { opacity = opacity, tone = function() return get(tone) end }
          end
          out[name] = box { shape = "box", fill_color = tone, operation = out.plate and "union" or join,
            opacity = opacity, behavior = { opacity = motion[name] or motion, fill_color = o.fill_motion } }
        end
      end
    end
    return out
  end

  --- One control's surface: `{ size, radius, shape, fill, border, focus, states,
  --- on, t, motion, shadow, depth, track, control, plate }` and the field's
  --- own placement (`anchors`, `x`, `z`, `visible`, ...). Gives the field;
  --- with children, an Item placed so holding the field and them over it.
  --- `draw.surface_of` gives its handle.
  function draw.surface(spec)
    local o = own_of(spec)
    local props, holder = spec, nil
    if spec[1] ~= nil then
      holder, props = spec, { anchors = { fill = true } }
      local mixed = holder.behavior
      if mixed then
        holder.behavior, props.behavior = {}, {}
        for k, v in pairs(mixed) do (FIELD[k] and props.behavior or holder.behavior)[k] = v end
      end
    end
    props.fill_color = "transparent"
    if type(spec.width) == "number" and type(spec.height) == "number" then o.least = math.min(spec.width, spec.height) end
    local handle = { spec = o, layers = layers(o, props) }
    local field = ui.Sdf(dressed(props, o))
    local node = field
    if holder then
      table.insert(holder, 1, field)
      node = ui.Item(holder)
    end
    handle.node, handle.field, handle.outline = node, field, props.stroke_width
    made[node] = handle
    if o.control then made[o.control] = handle end
    hit_by(o.control, handle.layers.plate)
    return node
  end

  --- A flat fill a drawing means to be one -- a hairline, a scrim, a
  --- swatch -- as a `ui.Rect` of `props`; the skin checker does not count
  --- it among the drawings still made of rectangles.
  function draw.flat(props) return ui.Rect(props) end

  --- An Item of `props` showing its children only inside a box cut as the
  --- tokens cut size class `size` (at `radius` when given): a clip with
  --- the skin's corners, a field its mask.
  function draw.clip(props, size, radius)
    props.mask = ui.Sdf(edged { anchors = { fill = true }, fill_color = "#ffffff",
      draw.box({ anchors = { fill = true } }, size, radius) })
    return ui.Item(props)
  end

  --- The handle of the surface drawn as `node`, or for control `node`:
  --- `{ node, layers = { plate, hover, selected, checked, press, disabled } }`.
  function draw.surface_of(node) return made[node] end

  --- A field neighbouring surfaces join, with the skin's seam where they
  --- meet: `seam` (`{ profile, blend }`, the tokens' by default), `border`,
  --- `shadow` or `depth`, and the field's placement. Gives the region:
  --- `region.node` is its field, `region.surface(spec)` adds a member
  --- tracking `spec.track`, `region.adopt(control)` moves a control's own
  --- surface into it.
  function draw.region(spec)
    local props = spec or {}
    local s = props.seam or seam
    props.seam = nil
    local o = own_of(props)
    local blend = s.blend or 0
    props.fill_color = "transparent"
    if blend > 0 then props.blend = blend end
    if s.profile ~= "quadratic" then props.blend_profile = s.profile end
    local field = ui.Sdf(dressed(props, o))
    local join = blend > 0 and "smooth_union" or "union"
    local region = { node = field, members = {} }
    function region.surface(member)
      local list = {}
      local handle = { node = field, region = region, layers = layers(member, list, join) }
      for _, layer in ipairs(list) do ui.reparent(layer, field) end
      region.members[#region.members + 1] = handle
      if member.control then made[member.control] = handle end
      hit_by(member.control, handle.layers.plate)
      return handle
    end
    function region.adopt(control)
      local own = made[control]
      if not own or own.region then return own end
      local member = {}
      for k, v in pairs(own.spec) do if type(k) ~= "number" then member[k] = v end end
      member.track = control
      local joined = region.surface(member)
      for name, layer in pairs(own.layers) do
        if name == "plate" then layer.fill_color = "transparent" else ui.destroy(layer, true) end
      end
      local outline = own.outline
      own.field.visible = outline ~= nil and function() return (get(outline) or 0) > 0 end or false
      joined.own = own
      made[control] = joined
      return joined
    end
    return region
  end

  --- A Panel's `frame` slot as `spec.frame` asks (nil without one): its
  --- ground over `frame.box` less `frame.opening`, cut as size class
  --- `look.size` ("large") at `look.radius`, joined to `frame.shapes` by
  --- `look.seam`, in a surface's `fill`, `border`, `shadow`, `depth`
  --- and `look.edge`, under `look.marks(field, opening, frame)`; `control`
  --- is hit by the ground, `frame.on_drawn(field, opening, marks)` told.
  function draw.frame(spec, look, control)
    local f = type(spec) == "table" and spec.frame or nil
    if type(f) ~= "table" then return nil end
    look = look or {}
    local s = look.seam or seam
    local props = { id = f.id, anchors = { fill = true },
      fill_color = look.fill or function() return theme.P().window_bg end }
    if (s.blend or 0) > 0 then props.blend = s.blend end
    if s.profile ~= "quadratic" then props.blend_profile = s.profile end
    dressed(props, { border = look.border, shadow = look.shadow, depth = look.depth })
    if look.edge then props.edge = look.edge end
    props[1] = ui.SdfShape { id = f.id and f.id .. "-ground" or nil, shape = "box", anchors = { fill = true } }
    local opening
    if type(f.opening) == "table" then
      local o = { id = f.id and f.id .. "-opening" or nil, operation = "subtract", hit = "fill" }
      for k, v in pairs(f.opening) do o[k] = v end
      local r = o.radius
      if r == nil then r = look.radius end
      opening = draw.box(o, look.size or "large", r)
      if f.opening.corner ~= nil then opening.corner = f.opening.corner end
      props[2] = opening
    end
    local field = ui.Sdf(props)
    for _, shape in ipairs(f.shapes or {}) do ui.reparent(shape, field) end
    local box = {}
    for k, v in pairs(f.box or { anchors = { fill = true } }) do box[k] = v end
    box[1] = field
    local marks = look.marks and look.marks(field, opening, f) or nil
    box[2] = marks
    local node = ui.Item(box)
    hit_by(control, field)
    if f.on_drawn then f.on_drawn(field, opening, marks) end
    return node
  end

  return draw
end

return M
