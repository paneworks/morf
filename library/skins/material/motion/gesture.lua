-- The material skin's gesture verbs (skins.material.motion), posed
-- `o.progress` of the way while a gesture or the kit feeds it, carried
-- home on the springs once let go (`o.release`, lib.kit.gesture).
local gesture = require("lib.kit.gesture")

return function(M, H)
  local tok, seam, get = H.tok, H.seam, H.get
  local rests = setmetatable({}, { __mode = "k" })
  local function mix(a, b, p) return a + (b - a) * p end
  local function clamp(p) return math.max(0, math.min(1, p or 0)) end

  -- The surface `target` stands for: a handle, the installed kit's for a
  -- node, or the node alone with no layers.
  local function surface(target)
    if type(target) == "table" and target.layers then return target end
    local kit = package.loaded.kit
    local of = type(kit) == "table" and type(kit.draw) == "table" and kit.draw.surface_of
    return (of and of(target)) or { node = target, layers = {} }
  end
  local function field_of(h) return h.field or (h.region and h.node) or nil end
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

  --- Poses parts `{ node, props, spring }` at once, or with `release` on
  --- their spring tokens (gentle by default), `on_done` after the last.
  local function pose(parts, release)
    if not release then
      for _, part in ipairs(parts) do gesture.pose(part[1], part[2]) end
      return
    end
    local left = math.max(1, #parts)
    local function landed()
      left = left - 1
      if left == 0 and release.on_done then release.on_done() end
    end
    if #parts == 0 then return landed() end
    for _, part in ipairs(parts) do
      gesture.pose(part[1], part[2], { velocity = release.velocity, delay = release.delay, land = release.land,
        on_done = landed }, tok(part[3] or "spring_gentle"))
    end
  end

  --- Something held (`o.progress`; `o.x`, `o.y` carried): it swells, its
  --- plate rounds toward a pill and a region's seam pulls wide.
  function M.drag(_, target, o)
    local h, p = surface(target), clamp(o.progress)
    local parts = {}
    local node = body(h, target)
    if node then parts[1] = { node, { scale = mix(1, 1.05, p), translate_x = o.x, translate_y = o.y }, "spring" } end
    local plate = h.layers.plate
    if plate then parts[#parts + 1] = { plate, { radius = rest(plate, "radius") + 10 * p } } end
    if h.region then parts[#parts + 1] = { h.node, { blend = rest(h.node, "blend") + seam() * p } } end
    return pose(parts, o.release)
  end

  --- Pages `from` to `to` (`o.progress`, `o.direction`): the one in front
  --- shrinks to a round card while lifted; `to`'s outline draws in.
  function M.page(_, pages, o)
    local p = clamp(o.progress)
    local front, lift = pages.to, 1 - p
    if (o.direction or 1) < 0 then front, lift = pages.from, p end
    local parts = {}
    if front then
      parts[1] = { front, { scale = mix(1, 0.94, lift) }, "spring" }
      local plate = surface(front).layers.plate
      if plate then parts[2] = { plate, { radius = rest(plate, "radius") + 28 * lift } } end
    end
    local own = pages.to and surface(pages.to)
    local field = own and field_of(own)
    if field then parts[#parts + 1] = { field, { stroke_trim_end = rest(field, "stroke_trim_end") * p } } end
    return pose(parts, o.release)
  end

  local FROM = { right = { 1, 0 }, left = { -1, 0 }, top = { 0, -1 }, bottom = { 0, 1 } }

  --- A notification arriving from `o.from`: it slides in and swells, its
  --- plate settling from a pill to its card's corners, its outline drawn in.
  function M.notify(_, target, o)
    local h, p = surface(target), clamp(o.progress)
    local from = FROM[o.from or "right"] or FROM.right
    local parts = {}
    local node = body(h, target)
    if node then
      local far = 40 * (1 - p)
      parts[1] = { node, { translate_x = from[1] * far, translate_y = from[2] * far, scale = mix(0.9, 1, p) },
        "spring" }
      parts[2] = { node, { opacity = math.min(1, p * 1.5) }, "effects" }
    end
    local plate = h.layers.plate
    if plate then
      local r = rest(plate, "radius")
      parts[#parts + 1] = { plate, { radius = mix(math.max(r, (plate.height or 0) / 2), r, p) }, "spring" }
    end
    local field = field_of(h)
    if field then parts[#parts + 1] = { field, { stroke_trim_end = rest(field, "stroke_trim_end") * p } } end
    return pose(parts, o.release)
  end

  --- A lock giving way: it rises, swells and fades as a drop let go, its
  --- plate rounding to a pill, a region's seam melting it away.
  function M.unlock(_, target, o)
    local h, p = surface(target), clamp(o.progress)
    local parts = {}
    local node = body(h, target)
    if node then
      parts[1] = { node, { scale = mix(1, 1.12, p), translate_y = -40 * p }, "spring" }
      parts[2] = { node, { opacity = 1 - p }, "effects" }
    end
    local plate = h.layers.plate
    if plate then
      local r = rest(plate, "radius")
      local round = math.max(r, math.min(plate.width or 0, plate.height or 0) / 2)
      parts[#parts + 1] = { plate, { radius = mix(r, round, p) } }
    end
    if h.region then parts[#parts + 1] = { h.node, { blend = rest(h.node, "blend") + seam() * p } } end
    return pose(parts, o.release)
  end

  --- A workspace mark leaving `o.from` for `o.to`: it sets off stretched
  --- into a liquid pill and draws back round as it lands.
  function M.workspace(_, target, o)
    local h, p = surface(target), clamp(o.progress)
    local parts = {}
    local node = body(h, target)
    if node then parts[1] = { node, { scale_x = mix(1.6, 1, p), scale_y = mix(0.8, 1, p) }, "spring" } end
    if h.region then parts[#parts + 1] = { h.node, { blend = rest(h.node, "blend") + seam() * (1 - p) } } end
    return pose(parts, o.release)
  end

  --- A drawer's travel settles on the spatial spring.
  function M.drawer() return tok("spring") end

  --- Parts `{ node, hidden, rest, order }` `o.progress` of the way to rest;
  --- let go, each lands on the spatial spring `o.lead` + `order` * `o.stagger`
  --- late.
  function M.arrive(_, parts, o)
    local progress, release = o.progress or 1, o.release
    local left = #parts
    local function landed()
      left = left - 1
      if left == 0 and release.on_done then release.on_done() end
    end
    local stagger = o.stagger or H.ms("duration_short") / 6
    for i, part in ipairs(parts) do
      local hidden, at_rest, props = get(part.hidden), get(part.rest), {}
      for property, value in pairs(at_rest) do
        local from = hidden[property] or value
        props[property] = from + (value - from) * progress
      end
      local own = release and { velocity = release.velocity, land = release.land, on_done = landed,
        delay = (o.lead or 0) + (part.order or i - 1) * stagger }
      gesture.pose(part.node, props, own, tok("spring"))
    end
    if release and #parts == 0 and release.on_done then release.on_done() end
  end
end
