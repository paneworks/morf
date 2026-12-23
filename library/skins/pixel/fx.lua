-- The pixel skin's one piece of motion: a front of pixels. Its two shapes
-- (ui.sdf_shape) cut a layer into square cells that swell from nothing to
-- whole as the front passes them, in the order of an ordered dither: a
-- wipe crosses the layer one way, a burst opens from a point. Held still,
-- a front is a dithered fade; moved, it dissolves a popup in, crosses from
-- one page or word to the next, runs out from under a press or carries a
-- plate to where it goes. Timings are the tokens' (M.ms).
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

--- The parts of each layer made here, by node, for the specs.
M.parts = setmetatable({}, { __mode = "k" })

local function get(v) if type(v) == "function" then return v() end return v end
M.get = get

M.CELLS = { 2, 3, 4, 6, 8, 12, 16 }
-- How many cells deep a front fades, unless a wipe says its own.
M.DEPTH = 8

-- The cell under a point, its place in an 8 x 8 ordered dither (0 to 1),
-- and the cell drawn at the share of its size the front has reached.
local HEAD = [[
    local q = p + half
    local g = floor(q / %d)
    local c = (g + 0.5) * %d
    local h = floor(g * 0.5)
    local k = floor(g * 0.25)
    local t = fract(g.x * 0.5 + g.y * g.y * 0.75) + fract(h.x * 0.5 + h.y * h.y * 0.75) * 0.25
      + fract(k.x * 0.5 + k.y * k.y * 0.75) * 0.0625
]]
local TAIL = [[
    local on = clamp((at - along) / fade - t, 0, 0.25) * 4
    if band > 0 then
      on = min(on, 1 - clamp((at - band - along) / fade - t, 0, 0.25) * 4)
    end
    local m = abs(q - c)
    return max(m.x, m.y) - on * %g + 0.5
  end
]]
for _, cell in ipairs(M.CELLS) do
  local head, tail = HEAD:format(cell, cell), TAIL:format(cell / 2 + 1)
  ui.sdf_shape("pixel_wipe_" .. cell, { params = { at = 0, band = 0, fuzz = cell * M.DEPTH, turn = 0 },
    lua = "function distance(p, half, at, band, fuzz, turn)\n" .. head .. [[
    local w = cos(turn)
    local v = sin(turn)
    local along = (c.x - half.x) * w + (c.y - half.y) * v + half.x * abs(w) + half.y * abs(v)
    local fade = max(fuzz, 0.01)
]] .. tail })
  ui.sdf_shape("pixel_burst_" .. cell, { params = { at = 0, band = 0, ox = 0, oy = 0 },
    lua = "function distance(p, half, at, band, ox, oy)\n" .. head .. ([[
    local along = length(c - vec2(ox, oy))
    local fade = %d
]]):format(cell * M.DEPTH) .. tail })
end

--- The way a front goes, as a wipe's turn.
M.WAY = { right = 0, down = math.pi / 2, left = math.pi, up = -math.pi / 2 }

--- The cell for a front over a box w by h: fine on a control, coarse
--- on a screen.
function M.cell(w, h)
  local least = math.min(w or 0, h or 0)
  if least <= 28 then return 2 elseif least <= 56 then return 3 elseif least <= 160 then return 4
  elseif least <= 420 then return 6 elseif least <= 900 then return 8 end
  return 12
end

--- A wipe layer: cell (4), at how far the front has come in px, band
--- how much is kept behind it (0: all), fuzz how deep it fades, turn
--- its way (M.WAY).
function M.wipe(props)
  local cell = props.cell or 4
  props.cell = nil
  props.shape = "pixel_wipe_" .. cell
  if props.fuzz == nil then props.fuzz = cell * M.DEPTH end
  return ui.SdfShape(props)
end

--- A burst layer: as a wipe, opening from (ox, oy).
function M.burst(props)
  local cell = props.cell or 4
  props.cell = nil
  props.shape = "pixel_burst_" .. cell
  return ui.SdfShape(props)
end

--- How far a wipe's front goes to have passed the whole of a box.
function M.across(turn, w, h, fuzz)
  return math.abs(math.cos(turn)) * w + math.abs(math.sin(turn)) * h + 1.25 * fuzz
end

--- How far a burst from (x, y) goes to have passed the whole of a box.
function M.around(x, y, w, h, cell)
  return math.sqrt(math.max(x, w - x) ^ 2 + math.max(y, h - y) ^ 2) + 1.25 * cell * M.DEPTH
end

local function kit()
  local ok, made = pcall(require, "kit")
  return ok and type(made) == "table" and made or nil
end

--- A motion token of the installed kit in ms, 0 with motion reduced.
function M.ms(name)
  local installed = kit()
  local motion = installed and installed.tokens and installed.tokens.motion
  local v = motion and motion[name]
  if v == nil then v = require("skins.pixel.tokens").motion(false)[name] end
  return tonumber(v) or 0
end

--- The curves a front runs on: out (it slows as it lands) and through.
M.OUT = { x1 = 0.22, y1 = 0.7, x2 = 0.3, y2 = 1 }
M.THROUGH = { x1 = 0.45, y1 = 0.1, x2 = 0.35, y2 = 1 }
--- A pixel's hop, in three held steps.
M.HOP = "steps(3)"

--- An SdfShape box of props cut as the tokens cut size class size.
function M.box(props, size, radius)
  local installed = kit()
  local box = installed and installed.draw and installed.draw.box
  if box then return box(props, size, radius) end
  props.shape, props.radius = "box", type(radius) == "function" and radius() or radius or 4
  return ui.SdfShape(props)
end

-- A field of hard cells.
local function field(props)
  props.edge = "hard"
  return ui.Sdf(props)
end
M.field = field

-- --------------------------------------------------------------- masks --

local owned = setmetatable({}, { __mode = "k" })
--- Puts mask on node, or its inverse; clear takes it off if it is
--- still the one there.
function M.wear(node, mask, invert)
  owned[node] = mask
  node.mask, node.mask_invert = mask, invert == true
end
function M.clear(node, mask)
  if mask and owned[node] == mask then
    owned[node] = nil
    pcall(function() node.mask, node.mask_invert = nil, false end)
  end
end

-- A front over a box w by h of the plan o (turn, or from, a
-- function of w, h giving where it opens), in cell cells: its layer's
-- props, and how far it goes.
local function plan(o, w, h, cell)
  if o.from then
    local x, y = o.from(w, h)
    return function(props) props.ox, props.oy, props.cell = x, y, cell return M.burst(props) end, M.around(x, y, w, h, cell)
  end
  local turn, fuzz = o.turn or M.WAY.down, o.fuzz or cell * M.DEPTH
  return function(props) props.turn, props.fuzz, props.cell = turn, fuzz, cell return M.wipe(props) end,
    M.across(turn, w, h, fuzz)
end

--- node dissolving in behind a front and out behind it again: turn or
--- from, cell, ink the colour its leading cells are lit in, open and
--- shut the durations' names. play(open, done, delay) turns back from
--- where a front still running stands; stop() and finish() land it.
function M.dissolve(node, o)
  o = o or {}
  local h, running, mask, lit, waiting, token = {}, nil, nil, nil, nil, 0
  local front
  -- The lit cells go with the node when it was destroyed first.
  local function drop()
    if lit then pcall(ui.destroy, lit, true) lit = nil end
  end
  local function clear()
    token = token + 1
    if waiting then waiting:cancel() waiting = nil end
    if running then local r = running running = nil r:stop() end
    drop()
    M.clear(node, mask)
    mask, front = nil, nil
  end
  local function run(open, done, mine, from)
    if mine ~= token then return end
    M.clear(node, mask)
    mask = nil
    local W, H = node.layout_width or 0, node.layout_height or 0
    local d = M.ms(open and (o.open or "duration_long") or (o.shut or "duration_normal"))
    if W <= 0 or H <= 0 or d <= 0 then if done then done() end return end
    local cell = o.cell or M.cell(W, H)
    local layer, far = plan(o, W, H, cell)
    local first, last = from and from * far or (open and 0 or far), open and far or 0
    d = math.max(1, d * math.min(1, math.abs(last - first) / far))
    local cut = layer { width = W, height = H, at = first }
    mask = field { width = W, height = H, fill_color = "#ffffff", cut }
    M.wear(node, mask)
    local tracks = { { node = cut, property = "at", to = last, duration = d, easing = open and M.OUT or M.THROUGH } }
    if o.ink then
      local edge = layer { width = W, height = H, at = first, band = cell * 3 }
      lit = field { z = 2000, width = W, height = H, fill_color = o.ink, edge }
      ui.reparent(lit, node)
      tracks[2] = { node = edge, property = "at", to = last, duration = d, easing = tracks[1].easing }
    end
    front = { cut = cut, far = far }
    M.parts[node] = { cut = cut, lit = lit }
    running = morf.animation.play { { parallel = tracks }, on_finished = function()
      if mine ~= token then return end
      running = nil
      drop()
      if open then M.clear(node, mask) mask, front = nil, nil end
      if done then done() end
    end }
  end
  function h.play(open, done, delay)
    local was = front
    local held = was and running and (node.layout_width or 0) > 0 and was.cut.at / was.far or nil
    clear()
    local mine = token
    if held then
      require("lib.kit.props").untracked(function() run(open, done, mine, held) end)
      return
    end
    -- Hidden until its size has held for a beat, as a node made this turn
    -- is laid out over the next few.
    if open and M.ms("duration_long") > 0 then
      mask = ui.Item {}
      M.wear(node, mask)
    end
    -- A wait of a few frames settles it as well.
    local w, tall, beats = -1, -1, (delay or 0) >= 40 and 5 or 0
    local function beat()
      waiting = nil
      local alive, W, H = pcall(function() return node.layout_width or 0, node.layout_height or 0 end)
      if not alive then return end
      beats = beats + 1
      if open and beats < 6 and (W ~= w or H ~= tall or W <= 0) then
        w, tall = W, H
        waiting = morf.time.timer(16, beat, false)
        return
      end
      require("lib.kit.props").untracked(function() run(open, done, mine) end)
    end
    waiting = morf.time.timer(math.max(16, delay or 0), beat, false)
  end
  -- Landed at once, whole.
  h.stop, h.finish = clear, clear
  return h
end

--- One node giving way to another in the same box w by h: the new one
--- shown behind the front, the old one only past it, so what they share
--- holds still. o as M.dissolve's, with duration in ms. Returns the
--- tracks, and settle(), which takes everything off.
function M.cross(old, new, w, h, o)
  local cell = o.cell or M.cell(w, h)
  local layer, far = plan(o, w, h, cell)
  local d, easing = o.duration, o.easing or M.THROUGH
  local tracks, masks, lit = {}, {}, nil
  local function run(shape) tracks[#tracks + 1] = { node = shape, property = "at", to = far, duration = d, easing = easing } return shape end
  for i, node in ipairs { new, old } do
    masks[i] = field { width = w, height = h, fill_color = "#ffffff", run(layer { width = w, height = h, at = 0 }) }
    M.wear(node, masks[i], i == 2)
  end
  if o.ink then
    lit = field { z = 2000, width = w, height = h, fill_color = o.ink,
      run(layer { width = w, height = h, at = 0, band = o.band or cell * 4 }) }
    ui.reparent(lit, new)
  end
  return tracks, function()
    M.clear(new, masks[1])
    M.clear(old, masks[2])
    if lit then ui.destroy(lit, true) lit = nil end
  end
end

-- ------------------------------------------------------------- pointer --

--- A press over t's box in tone (a binding): cells run out from where
--- it went down; let go, a hole opens behind them from the same point.
--- Cut as size class size, at radius when given; made at the first press.
function M.press(t, o)
  local holder = ui.Item { anchors = { fill = true } }
  local node, burst, running, was
  local function make()
    burst = M.burst { cell = 3, operation = "intersect", x = 0, y = 0,
      width = function() return t.width or 0 end, height = function() return t.height or 0 end }
    node = field { anchors = { fill = true }, fill_color = o.tone, visible = false,
      M.box({ anchors = { fill = true } }, o.size or "small", o.radius), burst }
    ui.reparent(node, holder)
    M.parts[holder] = { field = node, burst = burst }
  end
  morf.effect("pixel.press." .. tostring(holder), function()
    local on = t.down == true
    if on == was then return end
    was = on
    if not node then
      if not on then return end
      make()
    end
    if running then running:stop() running = nil end
    local W, H = t.width or 0, t.height or 0
    if on then
      local x, y = t.press_x or -1, t.press_y or -1
      if x < 0 or x > W then x = W / 2 end
      if y < 0 or y > H then y = H / 2 end
      local far, d = M.around(x, y, W, H, 3), M.ms("duration_normal")
      node.visible, burst.ox, burst.oy, burst.band = true, x, y, 0
      if d <= 0 then burst.at = far return end
      burst.at = 6
      running = morf.animation.play { { node = burst, property = "at", to = far, duration = d, easing = M.OUT },
        on_finished = function() running = nil end }
    else
      local d = M.ms("duration_long")
      if d <= 0 then node.visible = false return end
      local far = M.around(burst.ox, burst.oy, W, H, 3)
      burst.band = far
      running = morf.animation.play { { node = burst, property = "at", to = 2 * far, duration = d, easing = M.THROUGH },
        on_finished = function(reason)
          running = nil
          if reason == "completed" and not was then node.visible = false end
        end }
    end
  end, { owner = holder })
  return holder
end

local CORNERS = { { "left", "top", 1, 1 }, { "right", "top", -1, 1 }, { "right", "bottom", -1, -1 }, { "left", "bottom", 1, -1 } }

--- What a control wears under the pointer (t its live state): cells of
--- ink light up round the pointer and go with it, and a pixel hops out
--- to each corner. Hidden off the control.
function M.halo(t, ink)
  local REACH, PX = 46, 3
  local spot = M.burst { cell = 3, at = 0, operation = "intersect", x = 0, y = 0,
    width = function() return t.width or 0 end, height = function() return t.height or 0 end,
    ox = function() local x = t.pointer_x or -1 return x >= 0 and x or (t.width or 0) / 2 end,
    oy = function() local y = t.pointer_y or -1 return y >= 0 and y or (t.height or 0) / 2 end }
  local glow = field { anchors = { fill = true }, opacity = 0.2, fill_color = ink, M.box({ anchors = { fill = true } }, "small"), spot }
  local pixels, corners = {}, { anchors = { fill = true, margins = -4 }, fill_color = ink }
  for i, at in ipairs(CORNERS) do
    pixels[i] = ui.SdfShape { shape = "box", width = PX, height = PX,
      anchors = { [at[1]] = true, [at[2]] = true, [at[1] .. "_margin"] = 3, [at[2] .. "_margin"] = 3 } }
    corners[i] = pixels[i]
  end
  local marks = field(corners)
  local node = ui.Item { anchors = { fill = true }, z = 30, visible = false, glow, marks }
  local running, was, leaving
  morf.effect("pixel.halo." .. tostring(node), function()
    local over = t.hovered == true and t.enabled ~= false
    if over == was then return end
    was = over
    if running then running:stop() running = nil end
    if leaving then leaving:cancel() leaving = nil end
    local d = M.ms("duration_normal")
    if d <= 0 then node.visible, spot.at = over, over and REACH or 0 return end
    if over then node.visible = true end
    local tracks = { { node = spot, property = "at", to = over and REACH or 0, duration = d, easing = M.OUT },
      { node = marks, property = "opacity", to = over and 1 or 0, duration = over and 60 or d / 2 } }
    if over then
      for i, at in ipairs(CORNERS) do
        local pixel = pixels[i]
        pixel.translate_x, pixel.translate_y = 9 * at[3], 9 * at[4]
        for _, property in ipairs { "translate_x", "translate_y" } do
          tracks[#tracks + 1] = { node = pixel, property = property, duration = d, to = 0, easing = M.HOP, delay = (i - 1) * 30 }
        end
      end
    end
    running = morf.animation.play { { parallel = tracks }, on_finished = function(reason)
      running = nil
      if reason == "completed" and not was then node.visible = false end
    end }
  end, { owner = node })
  M.parts[node] = { spot = spot, pixels = pixels }
  return node
end

return M
