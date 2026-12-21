-- The base skin's field verbs (lib.kit.motion): `drag`, `page`, `notify`,
-- `unlock` and `workspace` pose a surface's named layers
-- (draw.surface_of) `o.progress` of the way between two ends -- its place
-- and size, seam blend, corner radius, outline trim and displacement --
-- at once while a gesture or the kit feeds the progress, and carry it
-- there on the gentle spring once `o.release` (lib.kit.gesture) is given.
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")

return function(theme, draw, verbs)
  local rests = setmetatable({}, { __mode = "k" })
  local edges = setmetatable({}, { __mode = "k" })

  local function mix(a, b, p) return a + (b - a) * p end
  local function clamp(p) return math.max(0, math.min(1, p or 0)) end

  -- The surface `target` stands for: a handle, the one drawn as a node or
  -- for a control, or a node's own with no layers.
  local function surface(target)
    if type(target) == "table" and target.layers then return target end
    return draw.surface_of(target) or { node = target, layers = {} }
  end

  -- The field of a surface handle: its own, or its region's.
  local function field_of(h) return h.field or (h.region and h.node) or nil end

  -- What a verb moves: the node it was given, else the handle's own node
  -- (none for a region's member, whose field is shared).
  local function body(h, target)
    if target ~= h then return target end
    return not h.region and h.node or nil
  end

  -- Where `node`'s `property` rests: as it stood when a verb first moved it.
  local function rest(node, property)
    local own = rests[node]
    if not own then own = {} rests[node] = own end
    if own[property] == nil then own[property] = tonumber(node[property]) or 0 end
    return own[property]
  end

  -- Poses each part `{ node, props }` at once, or with `release` on the
  -- gentle spring; `release.on_done` runs once, after the last lands.
  local function pose(parts, release)
    if not release then
      for _, part in ipairs(parts) do gesture.pose(part[1], part[2]) end
      return
    end
    local left = #parts
    local function landed()
      left = left - 1
      if left == 0 and release.on_done then release.on_done() end
    end
    if left == 0 then left = 1 return landed() end
    for _, part in ipairs(parts) do
      gesture.pose(part[1], part[2], { velocity = release.velocity, delay = release.delay, land = release.land,
        on_done = landed }, theme.motion.spring_gentle or theme.motion.spring)
    end
  end

  --- Something held: `o.progress` how far it is lifted (0 at rest, 1
  --- held), `o.x` and `o.y` how far it is carried from its place. It
  --- grows a little, its plate wavers and a region's seam pulls open.
  function verbs.drag(target, o)
    local h, p = surface(target), clamp(o.progress)
    local parts = {}
    local node = body(h, target)
    if node then parts[1] = { node, { scale = mix(1, 1.04, p), translate_x = o.x, translate_y = o.y } } end
    if h.layers.plate then
      parts[#parts + 1] = { h.layers.plate, { noise_amplitude = 1.5 * p, noise_speed = 0.6, noise_scale = 24 } }
    end
    if h.region then parts[#parts + 1] = { h.node, { blend = rest(h.node, "blend") + 12 * p } } end
    return pose(parts, o.release)
  end

  -- The edge of a page in front: a field under its content, cut as size
  -- class `large`, casting the page's shade on what is behind.
  local function edge_of(page)
    local made = edges[page]
    if made then return made end
    local box = draw.box({ anchors = { fill = true }, fill_color = "transparent" }, "large")
    local field = ui.Sdf(draw.edged { anchors = { fill = true }, z = -1, visible = false, opacity = 0,
      fill_color = "transparent", shadow_blur = 18, shadow_offset_y = 2,
      shadow_color = function() local p = theme.P() return p.shade:alpha(p.dark and 0.5 or 0.18) end, box })
    ui.reparent(field, page)
    made = { field = field, box = box, radius = rest(box, "radius") }
    edges[page] = made
    return made
  end

  --- A paged view between two pages: `pages.from` going and `pages.to`
  --- coming, `o.progress` 0 while `from` shows and 1 once `to` does;
  --- `o.direction` 1 brings `to` in front, -1 takes `from` away in front.
  --- The page in front stands lifted, its corners cut and its shade cast,
  --- and settles flat as it lands; a page's own surface draws its outline in.
  function verbs.page(pages, o)
    local p = clamp(o.progress)
    local front, lift = pages.to, 1 - p
    if (o.direction or 1) < 0 then front, lift = pages.from, p end
    local parts, release = {}, o.release
    if front then
      local edge = edge_of(front)
      local settled = p == 0 or p == 1
      -- Flat again, or gone with its page: the edge put away.
      local function put_away()
        edge.field.visible, edge.field.opacity, edge.box.radius = false, 0, edge.radius
      end
      edge.field.visible = true
      if release then
        local done = release.on_done
        release = { velocity = release.velocity, delay = release.delay, land = release.land, on_done = function()
          if settled then put_away() end
          if done then done() end
        end }
      end
      parts[1] = { edge.field, { opacity = lift } }
      parts[2] = { edge.box, { radius = edge.radius * lift } }
      if not release and lift == 0 then
        pose(parts)
        put_away()
        parts = {}
      end
    end
    local own = pages.to and draw.surface_of(pages.to)
    local field = own and field_of(own)
    if field then parts[#parts + 1] = { field, { stroke_trim_end = rest(field, "stroke_trim_end") * p } } end
    return pose(parts, release)
  end

  -- Where each side brings a notification in from.
  local FROM = { right = { 32, 0 }, left = { -32, 0 }, top = { 0, -24 }, bottom = { 0, 24 } }

  --- A notification arriving: `o.progress` 0 before it is there, 1 at
  --- rest in its list, coming from `o.from` (`"right"`, `"left"`, `"top"`,
  --- `"bottom"`). It slides and fades in, its plate's corners settle
  --- from round to its own and its outline draws in.
  function verbs.notify(target, o)
    local h, p = surface(target), clamp(o.progress)
    local from = FROM[o.from or "right"] or FROM.right
    local parts = {}
    local node = body(h, target)
    if node then
      parts[1] = { node, { translate_x = from[1] * (1 - p), translate_y = from[2] * (1 - p), scale = mix(0.94, 1, p),
        opacity = p } }
    end
    local plate = h.layers.plate
    if plate then
      local r = rest(plate, "radius")
      parts[#parts + 1] = { plate, { radius = mix(r * 3, r, p) } }
    end
    local field = field_of(h)
    if field then parts[#parts + 1] = { field, { stroke_trim_end = rest(field, "stroke_trim_end") * p } } end
    return pose(parts, o.release)
  end

  --- A lock giving way: `o.progress` 0 while locked, 1 once open and
  --- gone. It swells and rises as it fades, its corners round out and its
  --- plate breaks up.
  function verbs.unlock(target, o)
    local h, p = surface(target), clamp(o.progress)
    local parts = {}
    local node = body(h, target)
    if node then parts[1] = { node, { scale = mix(1, 1.08, p), translate_y = -24 * p, opacity = 1 - p } } end
    local plate = h.layers.plate
    if plate then
      local r = rest(plate, "radius")
      parts[#parts + 1] = { plate, { radius = r + 24 * p, noise_amplitude = 4 * p, noise_speed = 1, noise_scale = 18 } }
    end
    return pose(parts, o.release)
  end

  --- A switch of workspace, its indicator's surface: `o.progress` 0 as it
  --- leaves `o.from`, 1 once at `o.to` (`o.direction` 1 for a later
  --- one). The mark shrinks and wavers as it sets off and grows back and
  --- settles as it arrives.
  function verbs.workspace(target, o)
    local h, p = surface(target), clamp(o.progress)
    local parts = {}
    local node = body(h, target)
    if node then parts[1] = { node, { scale = mix(0.6, 1, p) } } end
    if h.layers.plate then
      parts[#parts + 1] = { h.layers.plate, { noise_amplitude = 2 * (1 - p), noise_speed = 1.2, noise_scale = 8 } }
    end
    return pose(parts, o.release)
  end
end
