-- The pixel skin's pieces of motion, after halo's Pixel (halo-protocol
-- styles/themes.css): held keyframes, the rain of blocks a reveal forms
-- through, a press's checker scan and falling pixels, and the specks that
-- dither in under the pointer. Nothing eases; everything steps.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

local function get(v) if type(v) == "function" then return v() end return v end

--- CSS's `steps(n)`.
function M.steps(n) return ("steps(%d)"):format(n) end

--- Keyframes holding `value(u)` through each of `n` steps of 0..1.
function M.held(n, value)
  local keys = {}
  for i = 0, n do
    keys[#keys + 1] = { at = i / n, value = value(i / n) }
    if i < n then keys[#keys + 1] = { at = (i + 1) / n - 1e-3, value = value(i / n) } end
  end
  return keys
end

local BAYER = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }
--- The 4 x 4 ordered dither's threshold at cell (`i`, `j`), 0..1.
function M.bayer(i, j) return (BAYER[(j % 4) * 4 + (i % 4) + 1] + 0.5) / 16 end

-- The rain under a forming edge (halo's px-matrix): each of eight columns'
-- runs of cells, { first row, rows }, out of twelve.
local RAIN = {
  { { 0, 5 }, { 6, 1 }, { 9, 1 } }, { { 0, 2 }, { 3, 1 } }, { { 0, 7 }, { 8, 1 } },
  { { 0, 4 }, { 5, 1 }, { 10, 1 } }, { { 0, 3 }, { 4, 1 }, { 7, 1 } }, { { 0, 6 }, { 8, 1 }, { 11, 1 } },
  { { 0, 1 }, { 2, 2 } }, { { 0, 5 }, { 6, 2 } },
}

--- Path data for the rain across `w`, `wave` tall.
function M.rain(w, wave)
  local cell, parts, x = wave / 12, {}, 0
  while x < w do
    for c, runs in ipairs(RAIN) do
      local cx = x + (c - 1) * cell
      if cx >= w then break end
      for _, run in ipairs(runs) do
        parts[#parts + 1] = ("M%.2f %.2fh%.2fv%.2fh%.2fz"):format(cx, run[1] * cell, cell, run[2] * cell, -cell)
      end
    end
    x = x + 8 * cell
  end
  return table.concat(parts, " ")
end

--- `node` forming through the rain from its top (halo's pixel-form): a
--- mask whose edge falls down it in `o.steps` (15) over `o.duration` (240
--- ms) with the rain `o.wave` (96) px under the edge and, given `o.ink`, the
--- rain inked, darkest at its tips (pixel-edge); `o.invert` shows `node` only
--- where the mask is not (the page under a page forming over it). `play(open, done)` forms it, or takes it back up
--- with `open` false (in `o.out_steps` over `o.out_duration`); formed, it
--- wears no mask. `stop()`.
function M.form(node, o)
  o = o or {}
  local wave = o.wave or 96
  local h, running, band, mask, waiting, token = {}, nil, nil, nil, nil, 0
  local function clear()
    if waiting then waiting:cancel() waiting = nil end
    if running then local r = running running = nil r:stop() end
    if band then ui.destroy(band, true) band = nil end
    if mask and node.mask == mask then node.mask = nil end
    mask = nil
  end
  function h.play(open, done, tries)
    clear()
    token = token + 1
    local mine = token
    local W, H = node.layout_width or 0, node.layout_height or 0
    if W <= 0 or H <= 0 then
      -- Not laid out yet: hidden until it is.
      if open then mask = ui.Item {} node.mask = mask end
      if (tries or 0) < 8 then
        waiting = morf.time.timer(16, function() waiting = nil h.play(open, done, (tries or 0) + 1) end, false)
      elseif done then done("completed") end
      return
    end
    local top, bottom = -(H + wave), 0
    local mover = ui.Item { y = open and top or bottom, width = W, height = H + wave,
      ui.Rect { width = W, height = H, color = "#ffffff" },
      ui.Path { y = H, width = W, height = wave, view_box = { 0, 0, W, wave }, d = M.rain(W, wave),
        fill_color = "#ffffff" } }
    mask = ui.Item { width = W, height = H, mover }
    node.mask, node.mask_invert = mask, o.invert == true
    local n = open and (o.steps or 15) or (o.out_steps or o.steps or 15)
    local d = open and (o.duration or 240) or (o.out_duration or o.duration or 240)
    local tracks = { { node = mover, property = "y", to = open and bottom or top, duration = d, easing = M.steps(n) } }
    if o.ink then
      local ink = ui.Rect { width = W, height = wave, y = open and -wave or H,
        gradient = function()
          local c = get(o.ink)
          return { angle = 180, stops = { c:alpha(0), c:alpha(0.33), c:alpha(0.66), c, c } }
        end }
      band = ui.Item { z = 1000, anchors = { fill = true }, clip = true, ink }
      ui.reparent(band, node)
      tracks[2] = { node = ink, property = "y", to = open and H or -wave, duration = d, easing = M.steps(n) }
    end
    running = morf.animation.play { { parallel = tracks }, on_finished = function(reason)
      if mine ~= token then return end
      running = nil
      if band then ui.destroy(band, true) band = nil end
      if open and node.mask == mask then node.mask, node.mask_invert, mask = nil, false, nil end
      if done then done(reason) end
    end }
  end
  h.stop = clear
  return h
end

-- ---------------------------------------------------------------- press --

--- Path data for a checker of `cell` px over `w` x `h`, each cell kept where
--- `density(cx, cy)` (0..1, at its middle) beats the dither there.
local function checker(w, h, cell, density)
  local parts = {}
  for j = 0, math.ceil(h / cell) - 1 do
    for i = 0, math.ceil(w / cell) - 1 do
      if (i + j) % 2 == 0 then
        local cx, cy = (i + 0.5) * cell, (j + 0.5) * cell
        if density(cx, cy) > M.bayer(i, j) then
          parts[#parts + 1] = ("M%d %dh%dv%dh%dz"):format(i * cell, j * cell, cell, cell, -cell)
        end
      end
    end
  end
  return table.concat(parts, " ")
end

-- Bright at the top and bottom edges, faint across the middle (halo's
-- edge mask: black, 27 % between 36 and 64 %, black).
local function edges(y, h)
  local u = h > 0 and y / h or 0
  if u < 0.36 then return 1 - (1 - 0.27) * u / 0.36 end
  if u > 0.64 then return 0.27 + (1 - 0.27) * (u - 0.64) / 0.36 end
  return 0.27
end

--- A press as halo's Pixel answers it, in `ink` (a binding): a checker
--- scan dithered round where it went down (`t.press_x`), revealed downwards
--- in eight steps and faded in five, and five pixels falling out of the
--- control's foot. Made at the first press.
function M.press(t, ink)
  local holder = ui.Item { anchors = { fill = true }, z = 30 }
  local scan, path, drops, running, was
  local function make()
    path = ui.Path { fill_color = ink }
    scan = ui.Item { clip = true, opacity = 0, path }
    drops = {}
    for k = 1, 5 do
      local s = k % 2 == 1 and 3 or 2
      drops[k] = ui.Rect { width = s, height = s, color = ink, opacity = 0 }
      ui.reparent(drops[k], holder)
    end
    ui.reparent(scan, holder)
  end
  morf.effect("pixel.press." .. tostring(holder), function()
    local on = t.down == true
    if on == was then return end
    was = on
    if not on then return end
    if not scan then make() end
    local W, H = t.width or 0, t.height or 0
    if W <= 0 or H <= 0 then return end
    local x = t.press_x or -1
    if x < 0 then x = W / 2 end
    path.width, path.height, path.view_box = W, H, { 0, 0, W, H }
    path.d = checker(W, H, 4, function(cx, cy)
      return math.max(0, 1 - math.abs(cx - x) / 60) * edges(cy, H)
    end)
    scan.width, scan.height, scan.opacity = W, 0, 1
    local steps = {
      { node = scan, property = "height", from = 0, to = H, duration = 200, easing = M.steps(8) },
      { node = scan, property = "opacity", from = 0.46, to = 0, duration = 290, easing = M.steps(5) },
    }
    local at = math.max(W * 0.2, math.min(W * 0.8, x))
    local pitch = math.min(W * 0.09, 8)
    for k, drop in ipairs(drops) do
      drop.x, drop.y, drop.translate_y = at + (k - 3) * pitch - 2, H - 3, 0
      local d = k % 3 == 0 and 250 or 350
      local delay = k % 2 == 1 and 50 or 0
      steps[#steps + 1] = { node = drop, property = "translate_y", from = 0, to = 14, duration = d, delay = delay,
        easing = M.steps(7) }
      steps[#steps + 1] = { node = drop, property = "opacity", duration = d, delay = delay,
        keyframes = M.held(7, function(u) return u < 0.24 and u / 0.24 or 1 - (u - 0.24) / 0.76 end) }
    end
    if running then running:stop() end
    running = morf.animation.play { { parallel = steps }, on_finished = function() running = nil end }
  end, { owner = holder })
  return holder
end

-- ---------------------------------------------------------------- hover --

-- halo's px-specks: a 32 x 20 tile of squares, { x, y, size, half }.
local SPECKS = {
  { 1, 1, 3 }, { 17, 5, 2 }, { 9, 13, 3 }, { 25, 17, 2 },
  { 9, 1, 2, true }, { 25, 1, 3, true }, { 5, 9, 2, true }, { 21, 13, 2, true }, { 13, 17, 2, true },
  { 29, 9, 2, true },
}

--- Path data for the specks over `w` x `h` round (`cx`, `cy`): those of one
--- weight (`half`), kept where the blob (radii 78 and 48) and the edges say.
local function specks(w, h, cx, cy, half)
  local parts = {}
  for ty = 0, math.ceil(h / 20) - 1 do
    for tx = 0, math.ceil(w / 32) - 1 do
      for k, s in ipairs(SPECKS) do
        if (s[4] == true) == half then
          local x, y = tx * 32 + s[1], ty * 20 + s[2]
          if x < w and y < h then
            local dx, dy = (x - cx) / 78, (y - cy) / 48
            local blob = math.max(0, 1 - math.sqrt(dx * dx + dy * dy))
            if blob * edges(y, h) * 1.6 > M.bayer(k + tx, ty) then
              parts[#parts + 1] = ("M%d %dh%dv%dh%dz"):format(x, y, s[3], s[3], -s[3])
            end
          end
        end
      end
    end
  end
  return table.concat(parts, " ")
end

--- What the pointer raises on a control (halo's pixel-feedback): specks of
--- `ink` (a binding) dithered round its middle, revealed downwards in eight
--- steps and shimmering in four, and a glow line along its top. Shown while
--- `t.hovered` (none while pressed or disabled).
function M.hover(t, ink)
  local full = ui.Path { fill_color = ink }
  local half = ui.Path { fill_color = ink, opacity = 0.5 }
  local shine = ui.Item { opacity = 0.8, full, half }
  local reveal = ui.Item { clip = true, shine }
  local line = ui.Rect { height = 2, width = 42,
    gradient = function() local c = get(ink) return { angle = 90, stops = { c:alpha(0), c, c:alpha(0) } } end }
  local glow = ui.Item { clip = true, line }
  local node = ui.Item { anchors = { fill = true }, z = 29, visible = false, reveal, glow }
  local running, shimmer, size, was
  morf.effect("pixel.hover." .. tostring(node), function()
    local on = t.hovered == true and t.enabled ~= false
    local W, H = t.width or 0, t.height or 0
    if on and W > 0 and H > 0 and (not size or size[1] ~= W or size[2] ~= H) then
      size = { W, H }
      for _, p in ipairs { full, half } do p.width, p.height, p.view_box = W, H, { 0, 0, W, H } end
      full.d, half.d = specks(W, H, W / 2, H / 2, false), specks(W, H, W / 2, H / 2, true)
      reveal.width, glow.width = W, W
      line.x = W / 2 - 21
    end
    if on == was then return end
    was = on
    if running then running:stop() running = nil end
    if shimmer then shimmer:stop() shimmer = nil end
    node.visible = on
    if not on or not size then return end
    reveal.height, glow.height = 0, 0
    running = morf.animation.play { { parallel = {
      { node = reveal, property = "height", from = 0, to = H, duration = 280, easing = M.steps(8) },
      { node = glow, property = "height", from = 0, to = H, duration = 200, easing = M.steps(8) },
    } }, on_finished = function() running = nil end }
    shimmer = morf.animation.play { loops = "forever", { node = shine, property = "opacity", duration = 1800,
      keyframes = M.held(4, function(u) return 0.84 - 0.38 * math.sin(math.pi * u) end) } }
  end, { owner = node })
  return node
end

return M
