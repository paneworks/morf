-- The tsugumori skin's pieces of motion, after halo's Tsugumori
-- (halo-protocol styles/themes.css, halo-bff tsugumori.js) and eva's port of
-- it, every one a distance field: four corner brackets joined by the
-- tokens' chamfer seam, which travel out to their control's corners in held
-- steps; the wash and glint a control wears under the pointer; the flash
-- and cover a press sends across it; the boot pass a popup comes in under
-- (an outline that traces itself in, a scanline shutter, brackets that lock
-- on); corner ticks that engage. Timings are the tokens' (`M.ms`), held
-- in steps (`M.stepped`).
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

--- The parts of each reticle and press made, by node, for the specs.
M.parts = setmetatable({}, { __mode = "k" })

local function get(v) if type(v) == "function" then return v() end return v end

--- halo's --ts-ease, --ts-snap and the uncovering curve.
M.EASE = { 0.33, 1, 0.68, 1 }
M.SNAP = { 0.25, 1.4, 0.45, 1 }
M.OUT = { 0.16, 1, 0.3, 1 }

-- Outward, per corner: top left, top right, bottom left, bottom right.
local OUTWARD = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
M.OUTWARD = OUTWARD
local SIDES = { { "left", "top" }, { "right", "top" }, { "left", "bottom" }, { "right", "bottom" } }

local function kit_tokens()
  local ok, tokens = pcall(function() return require("lib.kit.tokens").all() end)
  return ok and tokens or nil
end

--- A motion token of the installed kit: a duration in ms (0 with motion
--- reduced), or the step count.
function M.ms(name)
  local tokens = kit_tokens()
  local v = tokens and tokens.motion and tokens.motion[name]
  if v == nil then v = require("skins.tsugumori.tokens").motion(false)[name] end
  return tonumber(v) or 0
end

--- A keyframe track behind a pause of its `delay`.
function M.timed(track)
  local d = track.delay
  if not track.keyframes or not d or d <= 0 then return track end
  track.delay = nil
  return { sequence = { { pause = d }, track } }
end

--- A ruler's path data, `len` long and `size` tall: a tick each 8 px,
--- every fifth one tall.
function M.ruler(len, size)
  local w = math.max(1, math.floor((tonumber(len) or 1) + 0.5))
  local h = math.max(1, math.floor((tonumber(size) or 4) + 0.5))
  local minor = math.max(1, math.floor(h * 0.5))
  local n = math.max(4, math.floor(w / 8))
  local out = {}
  for k = 0, n do
    out[#out + 1] = ("M%d 0 h1 v%d h-1 Z "):format(math.floor((w - 1) * k / n + 0.5), (k % 5 == 0) and h or minor)
  end
  return table.concat(out)
end

--- An easing of `n` held steps, the tokens' count when not given.
function M.stepped(n)
  if n == nil then n = M.ms("steps") end
  return ("steps(%d)"):format(math.max(1, math.floor(n)))
end

-- The installed shape tokens.
local function shape()
  local tokens = kit_tokens()
  return (tokens and tokens.shape and tokens.shape.corner) and tokens.shape or require("skins.tsugumori.tokens").shape
end

--- Field `props` edged as the tokens edge every field.
function M.edged(props)
  local s = shape()
  if s.edge and s.edge ~= "smooth" then props.edge, props.edge_grid = s.edge, s.edge_grid end
  return props
end

--- Field `props` joined by the tokens' seam, `blend` px when given.
function M.seamed(props, blend)
  local seam = shape().seam or {}
  props.blend = blend or seam.blend or 0
  if seam.profile and seam.profile ~= "quadratic" then props.blend_profile = seam.profile end
  return M.edged(props)
end

--- An SdfShape box of `props`, cut as the tokens cut size class `size`.
function M.box(props, size)
  local c = shape().corner[size or "small"] or shape().corner.small
  props.shape = "box"
  if props.radius == nil then props.radius = c.radius end
  if c.kind ~= "round" then props.corner = c.kind end
  return ui.SdfShape(props)
end

-- Each corner's bracket as an SVG drawing `l` px a leg, `w` thick.
local drawings = {}
local function bracket(i, l, w)
  local key = i .. ":" .. l .. ":" .. w
  if drawings[key] then return drawings[key] end
  local d
  if i == 1 then d = ("M0 0H%gV%gH%gV%gH0Z"):format(l, w, w, l)
  elseif i == 2 then d = ("M0 0H%gV%gH%gV%gH0Z"):format(l, l, l - w, w)
  elseif i == 3 then d = ("M0 0H%gV%gH%gV%gH0Z"):format(w, l - w, l, l)
  else d = ("M%g 0H%gV%gH0V%gH%gZ"):format(l - w, l, l, l - w, l - w) end
  drawings[key] = ("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 %g %g'><path d='%s'/></svg>"):format(l, l, d)
  return drawings[key]
end

--- Corner brackets as one field: legs `o.leg` px, `o.weight` thick
--- (1.5), in `o.ink`, resting `o.gap` px outside the box they fill
--- (inside it when negative), each a layer tracking a corner of its own,
--- joined by the tokens' chamfer seam (`o.seam` px) where they meet;
--- `o.reach` px of room round the box for them to travel in, `o.glow` a
--- glow round them. `o.at` lists the corners drawn (1 top left, 2 top
--- right, 3 bottom left, 4 bottom right; all four unless given): `{ 1, 4 }`
--- are registration marks on the box's diagonal. `o.id` and `o.opacity`
--- go to the node. Returns `{ node, field, corners, at }`: move a corner
--- (its `translate_x`, `translate_y`) and its bracket follows.
function M.brackets(o)
  local l, w, gap = math.floor(o.leg + 0.5), o.weight or 1.5, o.gap or 0
  local room = math.max(0, (o.reach or 0) + gap + (o.glow and 6 or 0))
  local field = ui.Sdf(M.seamed({ anchors = { fill = true, margins = -room }, fill_color = o.ink,
    glow_color = o.glow, glow_radius = o.glow and 4 or nil, glow_falloff = o.glow and 2 or nil }, o.seam))
  local node = ui.Item { id = o.id, anchors = { fill = true }, z = o.z, visible = o.visible, opacity = o.opacity, field }
  local at, corners = o.at or { 1, 2, 3, 4 }, {}
  for k, i in ipairs(at) do
    local side = SIDES[i]
    corners[i] = ui.Item { width = l, height = l, anchors = { [side[1]] = true, [side[2]] = true,
      [side[1] .. "_margin"] = -gap, [side[2] .. "_margin"] = -gap } }
    ui.reparent(corners[i], node)
    ui.reparent(ui.SdfShape { source = bracket(i, l, w), fit = "canvas", track = corners[i],
      operation = k > 1 and "smooth_union" or nil }, field)
  end
  return { node = node, field = field, corners = corners, at = at }
end

--- Where each corner of brackets `b` (`l` px legs, `gap` out) stands
--- when all four meet in the middle of a `W` x `H` box.
local function middle(i, W, H, l, gap)
  return -OUTWARD[i][1] * (W / 2 - l / 2 + gap), -OUTWARD[i][2] * (H / 2 - l / 2 + gap)
end
M.middle = middle

--- Tracks moving brackets `b` from their pose `from(i)` (x, y) to rest
--- in held steps over `ms`, `delay` ms on.
function M.travel(b, from, ms, steps, delay)
  local tracks = {}
  for _, i in ipairs(b.at or { 1, 2, 3, 4 }) do
    local corner = b.corners[i]
    local x, y = from(i)
    corner.translate_x, corner.translate_y = x, y
    tracks[#tracks + 1] = { node = corner, property = "translate_x", to = 0, duration = ms, delay = delay,
      easing = M.stepped(steps) }
    tracks[#tracks + 1] = { node = corner, property = "translate_y", to = 0, duration = ms, delay = delay,
      easing = M.stepped(steps) }
  end
  return tracks
end

--- The reticle a control wears while the pointer is on it (`t` its live
--- state), halo's ts-reticle as fields: a wash of `wash` (`ink` unless
--- given), 5.5 % under the pointer and 18 % pressed; four brackets of `ink`
--- meeting in its middle that travel out to its corners in held steps,
--- joined by chamfer seams until they part; a slanted glint that crosses it
--- once in steps. Hidden off the control, so an idle one costs nothing.
function M.reticle(t, ink, wash)
  local function leg() return math.max(4, math.min(10, math.min(t.width or 30, t.height or 30) / 3)) end
  local tint = M.box({ anchors = { fill = true }, opacity = 0 }, "small")
  local tint_field = ui.Sdf(M.edged { anchors = { fill = true }, fill_color = wash or ink, tint })
  local glint = ui.SdfShape { shape = "box", x = -36, y = -8, width = 10, rotation = 24,
    height = function() return (t.height or 30) + 16 end }
  local glint_field = ui.Sdf(M.edged { anchors = { fill = true }, fill_color = ink, opacity = 0, glint })
  local b = M.brackets { leg = leg(), ink = ink, gap = 2, glow = function() return get(ink):alpha(0.45) end }
  b.node.visible = false
  local node = ui.Item { anchors = { fill = true }, z = 30, tint_field, glint_field, b.node }
  local hovered, closing, sweeping, leaving
  morf.effect("tsugumori.reticle." .. tostring(node), function()
    local over, down = t.hovered == true and t.enabled ~= false, t.down == true
    local entering = over and not hovered
    hovered = over
    tint.opacity = down and 0.18 or (over and 0.055 or 0)
    if leaving then leaving:cancel() leaving = nil end
    if not (over or down) then
      if closing then closing:stop() closing = nil end
      b.node.visible = false
      return
    end
    b.node.visible = true
    if not entering then return end
    local ms, W, H, l = M.ms("duration_normal"), t.width or 0, t.height or 0, leg()
    if closing then closing:stop() closing = nil end
    if ms <= 0 then
      for _, corner in ipairs(b.corners) do corner.translate_x, corner.translate_y = 0, 0 end
      return
    end
    closing = morf.animation.play { { parallel = M.travel(b, function(i) return middle(i, W, H, l, 2) end, ms) },
      on_finished = function() closing = nil end }
    if sweeping then sweeping:stop() end
    local sweep = M.ms("duration_long")
    sweeping = morf.animation.play { { parallel = {
      { node = glint, property = "x", from = -36, to = W + 24, duration = sweep, easing = M.stepped(6) },
      { node = glint_field, property = "opacity", duration = sweep, keyframes = {
        { at = 0, value = 0 }, { at = 0.13, value = 0.33 }, { at = 0.65, value = 0.27 }, { at = 1, value = 0 } } },
    } }, on_finished = function() sweeping = nil end }
  end, { owner = node })
  M.parts[node] = { brackets = b, tint = tint, glint = glint }
  return node
end

--- A press as Tsugumori answers it, over `t`'s box: the pressed tone
--- (`o.tone`, a binding) covers it from where the press went down out to
--- both edges in held steps while it is held, and `o.ink` flashes over it
--- from 19 %; let go, the cover goes in steps. Cut as size class `o.size`
--- is (at `o.radius` when given); made at the first press.
function M.press(t, o)
  local tone, ink, size, radius = o.tone, o.ink, o.size, o.radius
  local holder = ui.Item { anchors = { fill = true } }
  local parts, cover, field, flash, running, was = {}, nil, nil, nil, nil, nil
  local function make()
    cover = M.box({ y = 0, width = 0, height = function() return t.height or 0 end, radius = radius }, size)
    field = ui.Sdf(M.edged { anchors = { fill = true }, fill_color = tone, visible = false, cover })
    flash = ui.Sdf(M.edged { anchors = { fill = true }, fill_color = ink, opacity = 0,
      M.box({ anchors = { fill = true }, radius = radius }, size) })
    ui.reparent(field, holder)
    ui.reparent(flash, holder)
    parts.cover, parts.field, parts.flash = cover, field, flash
  end
  morf.effect("tsugumori.press." .. tostring(holder), function()
    local on = t.down == true
    if on == was then return end
    was = on
    if not cover then make() end
    if running then running:stop() running = nil end
    local W = t.width or 0
    local ms = M.ms("duration_short")
    if on then
      local x = t.press_x or -1
      if x < 0 or x > W then x = W / 2 end
      field.visible, field.opacity = true, 1
      if ms <= 0 then cover.x, cover.width = 0, W return end
      cover.x, cover.width = x, 0
      running = morf.animation.play { { parallel = {
        { node = cover, property = "x", to = 0, duration = ms, easing = M.stepped() },
        { node = cover, property = "width", to = W, duration = ms, easing = M.stepped() },
        { node = flash, property = "opacity", duration = M.ms("duration_long"), keyframes = {
          { at = 0, value = 0.19 }, { at = 1, value = 0, easing = M.stepped(3) } } },
      } }, on_finished = function() running = nil end }
    else
      if ms <= 0 then field.visible = false return end
      running = morf.animation.play { { node = field, property = "opacity", to = 0, duration = ms,
        easing = M.stepped(3) }, on_finished = function(reason)
          running = nil
          if reason == "completed" and not was then field.visible = false end
        end }
    end
  end, { owner = holder })
  M.parts[holder] = parts
  return holder
end

--- Path data for halo's danger hatch over `w` x `h`: 1 px lines rising at
--- 55 degrees, 4 px apart.
function M.hatch(w, h)
  local run = h / math.tan(math.rad(55))
  local parts = {}
  local x = -run
  while x < w do
    parts[#parts + 1] = ("M%.2f %.2fL%.2f 0L%.2f 0L%.2f %.2fZ"):format(x, h, x + run, x + run + 1.2, x + 1.2, h)
    x = x + 4.9
  end
  return table.concat(parts, " ")
end

-- ------------------------------------------------------------- boot --

local owned_mask = setmetatable({}, { __mode = "k" })
local function set_mask(node, mask)
  owned_mask[node] = mask
  node.mask = mask
end
local function clear_mask(node, mask)
  if mask and owned_mask[node] == mask then
    owned_mask[node] = nil
    pcall(function() node.mask = nil end)
  end
end

--- `node` (a popup) booting in, as eva's Tsugumori brings its panels in:
--- an outline in `o.ink` that traces itself in from its top (trim 0 to
--- 1), a shutter of scanlines in `o.fill` over it that withdraws downward
--- under a lit edge, and four brackets that lock onto its corners from
--- `o.reach` (12) px out; all in held steps. Shutting, the shutter comes
--- back up and the brackets leave. Cut as size class `o.size` ("large").
--- `play(open)`, `stop()`.
function M.boot(node, o)
  o = o or {}
  local size, reach = o.size or "large", o.reach or 12
  local h, parts, running, waiting, token, mask = {}, nil, nil, nil, 0, nil
  local function build()
    local outline = M.box({ anchors = { fill = true } }, size)
    local trace = ui.Sdf(M.edged { anchors = { fill = true }, z = 2001, fill_color = "transparent",
      stroke_color = o.ink, stroke_width = 1.5, stroke_alignment = "inside", stroke_trim_end = 0, outline })
    local shutter = M.box({ anchors = { left = true, right = true, bottom = true }, height = 0,
      scanline_period = 3, scanline_strength = 0.7 }, size)
    local lit = ui.SdfShape { shape = "box", anchors = { left = true, right = true }, height = 2, y = 0 }
    local scan = ui.Sdf(M.edged { anchors = { fill = true }, z = 2000, fill_color = o.fill,
      glow_color = o.ink, glow_radius = 3, shutter, lit })
    local b = M.brackets { leg = 10, ink = o.ink, gap = 0, reach = reach, z = 2002 }
    parts = { trace = trace, outline = outline, shutter = shutter, lit = lit, scan = scan, brackets = b }
    M.parts[node] = parts
    for _, piece in ipairs { trace, scan, b.node } do
      piece.visible = false
      ui.reparent(piece, node)
    end
  end
  local function hide()
    if not parts then return end
    for _, piece in ipairs { parts.trace, parts.scan, parts.brackets.node } do piece.visible = false end
  end
  local function clear()
    token = token + 1
    if waiting then waiting:cancel() waiting = nil end
    if running then local r = running running = nil r:stop() end
    clear_mask(node, mask)
    mask = nil
    hide()
  end
  local function run(open, mine)
    if mine ~= token then return end
    clear_mask(node, mask)
    mask = nil
    local W, H = node.layout_width or 0, node.layout_height or 0
    local ms = M.ms("duration_long")
    if W <= 0 or H <= 0 or ms <= 0 then return end
    if not parts then build() end
    local p, steps = parts, M.stepped(8)
    for _, piece in ipairs { p.trace, p.scan, p.brackets.node } do piece.visible = true end
    local tracks
    if open then
      p.trace.stroke_trim_end, p.trace.opacity, p.shutter.height, p.lit.y = 0, 1, H, 0
      tracks = {
        { node = p.trace, property = "stroke_trim_end", to = 1, duration = ms, easing = steps },
        { node = p.trace, property = "opacity", duration = ms * 2, keyframes = {
          { at = 0, value = 1 }, { at = 0.6, value = 1 }, { at = 1, value = 0, easing = M.stepped(3) } } },
        { node = p.shutter, property = "height", to = 0, duration = ms, easing = steps },
        { node = p.lit, property = "y", to = H - 2, duration = ms, easing = steps },
        { node = p.scan, property = "opacity", duration = ms, keyframes = {
          { at = 0, value = 1 }, { at = 0.85, value = 1 }, { at = 1, value = 0 } } },
        { node = p.brackets.node, property = "opacity", duration = ms * 2, keyframes = {
          { at = 0, value = 1 }, { at = 0.6, value = 1 }, { at = 1, value = 0, easing = M.stepped(3) } } },
      }
      for _, track in ipairs(M.travel(p.brackets, function(i)
        return OUTWARD[i][1] * reach, OUTWARD[i][2] * reach end, math.floor(ms * 0.6), 3)) do
        tracks[#tracks + 1] = track
      end
    else
      local quick = M.ms("duration_short")
      p.trace.stroke_trim_end, p.trace.opacity, p.scan.opacity, p.brackets.node.opacity = 1, 1, 1, 1
      p.shutter.height, p.lit.y = 0, H - 2
      tracks = {
        { node = p.shutter, property = "height", to = H, duration = quick, easing = M.stepped(3) },
        { node = p.lit, property = "y", to = 0, duration = quick, easing = M.stepped(3) },
        { node = p.trace, property = "stroke_trim_start", from = 0, to = 1, duration = quick, easing = M.stepped(3) },
      }
      for i, corner in ipairs(p.brackets.corners) do
        tracks[#tracks + 1] = { node = corner, property = "translate_x", to = OUTWARD[i][1] * reach, duration = quick,
          easing = M.stepped(3) }
        tracks[#tracks + 1] = { node = corner, property = "translate_y", to = OUTWARD[i][2] * reach, duration = quick,
          easing = M.stepped(3) }
      end
    end
    running = morf.animation.play { { parallel = tracks }, on_finished = function()
      if mine ~= token then return end
      running = nil
      p.trace.stroke_trim_start = 0
      if open then hide() end
    end }
  end
  function h.play(open)
    clear()
    local mine = token
    -- Hidden, then a beat late, so a popup made this turn is laid out.
    if open and M.ms("duration_long") > 0 then
      mask = ui.Item {}
      set_mask(node, mask)
    end
    waiting = morf.time.timer(16, function()
      waiting = nil
      require("lib.kit.props").untracked(function() run(open, mine) end)
    end, false)
  end
  h.stop = clear
  return h
end

--- `node` (a small popup) opening from a band across its middle in held
--- steps (halo's ts-lock), as a mask; shutting, closing back to it.
--- `play(open)`, `stop()`.
function M.lock(node)
  local h, running, mask, waiting, token = {}, nil, nil, nil, 0
  local function clear()
    token = token + 1
    if waiting then waiting:cancel() waiting = nil end
    if running then local r = running running = nil r:stop() end
    clear_mask(node, mask)
    mask = nil
  end
  local function run(open, mine)
    if mine ~= token then return end
    clear_mask(node, mask)
    mask = nil
    local W, H = node.layout_width or 0, node.layout_height or 0
    local d = M.ms(open and "duration_normal" or "duration_short")
    if W <= 0 or H <= 0 or d <= 0 then return end
    local band = ui.SdfShape { shape = "box", x = 0, width = W, y = open and H * 0.47 or 0, height = open and H * 0.06 or H }
    mask = ui.Sdf { width = W, height = H, fill_color = "#ffffff", band }
    set_mask(node, mask)
    local steps = M.stepped(open and 3 or 2)
    running = morf.animation.play { { parallel = {
      { node = band, property = "y", to = open and 0 or H * 0.47, duration = d, easing = steps },
      { node = band, property = "height", to = open and H or H * 0.06, duration = d, easing = steps },
    } }, on_finished = function()
      if mine ~= token then return end
      running = nil
      if open then clear_mask(node, mask) mask = nil end
    end }
  end
  function h.play(open)
    clear()
    local mine = token
    if open and M.ms("duration_normal") > 0 then
      mask = ui.Item {}
      set_mask(node, mask)
    end
    waiting = morf.time.timer(16, function()
      waiting = nil
      require("lib.kit.props").untracked(function() run(open, mine) end)
    end, false)
  end
  h.stop = clear
  return h
end

-- Ticks drawn since the last page swap, and each page's ticks by its node.
local fresh, pages = {}, setmetatable({}, { __mode = "k" })

--- `ticks` engaging as their card is first drawn: a page that is swapping
--- in claims them (M.claim) and engages them as it uncovers (M.engage);
--- unclaimed, they engage on the next frame.
function M.arrive(ticks)
  fresh[#fresh + 1] = ticks
  if #fresh > 1 then return end
  morf.time.timer(16, function()
    for _, each in ipairs(fresh) do pcall(each.play) end
    fresh = {}
  end, false)
end

--- Claims the ticks drawn since the last swap for `page`.
function M.claim(page)
  local own = pages[page] or setmetatable({}, { __mode = "v" })
  for _, each in ipairs(fresh) do own[#own + 1] = each end
  pages[page], fresh = own, {}
end

--- Engages `page`'s ticks.
function M.engage(page)
  for _, each in pairs(pages[page] or {}) do pcall(each.play) end
end

--- Corner ticks of `leg` px on `node`'s box in `ink`, `z` over it, that
--- engage (halo's ts-engage) when `play()` is called: from 10 px out in
--- held steps onto the corners. Returns `{ node, play }`.
function M.ticks(node, ink, leg, z)
  local b = M.brackets { leg = leg or 9, weight = 1, ink = ink, reach = 10, z = z or 41 }
  ui.reparent(b.node, node)
  local running
  local h = { node = b.node }
  function h.play()
    local ms = M.ms("duration_long")
    if running then running:stop() running = nil end
    if ms <= 0 then return end
    running = morf.animation.play { { parallel = M.travel(b, function(i)
      return OUTWARD[i][1] * 10, OUTWARD[i][2] * 10 end, ms, 3) }, on_finished = function() running = nil end }
  end
  return h
end

return M
