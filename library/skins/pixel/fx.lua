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
local owned_mask = setmetatable({}, { __mode = "k" })

local function set_mask(node, mask, invert)
  owned_mask[node] = mask
  node.mask = mask
  if invert ~= nil then node.mask_invert = invert end
end

local function clear_mask(node, mask)
  if mask and owned_mask[node] == mask then
    owned_mask[node] = nil
    pcall(function() node.mask = nil node.mask_invert = false end)
  end
end

function M.form(node, o)
  o = o or {}
  local wave = o.wave or 96
  local h, running, band, mask, waiting, defer, token = {}, nil, nil, nil, nil, nil, 0
  local function clear()
    token = token + 1
    if defer then defer:cancel() defer = nil end
    if waiting then waiting:dispose() waiting = nil end
    if running then local r = running running = nil r:stop() end
    if band then ui.destroy(band, true) band = nil end
    clear_mask(node, mask)
    mask = nil
  end
  local function size_of()
    local W, H = node.layout_width or 0, node.layout_height or 0
    if W <= 0 then W = tonumber(node.width) or (o and o.width) or 0 end
    if H <= 0 then H = tonumber(node.height) or (o and o.height) or 0 end
    return W, H
  end
  local function run(open, done, mine)
    if mine ~= token then return end
    local W, H = size_of()
    if W <= 0 or H <= 0 then
      if open then mask = ui.Item {} set_mask(node, mask, o.invert == true) end
      local eff
      eff = morf.effect("pixel.form.wait." .. tostring(node) .. "." .. mine, function()
        local w, ht = node.layout_width or 0, node.layout_height or 0
        if w > 0 and ht > 0 and mine == token then
          if waiting == eff then waiting = nil end
          if eff then eff:dispose() eff = nil end
          if open and o.defer ~= false then
            defer = morf.time.timer(32, function()
              defer = nil
              require("lib.kit.props").untracked(function() run(open, done, mine) end)
            end, false)
          else
            require("lib.kit.props").untracked(function() run(open, done, mine) end)
          end
        end
      end, { owner = node })
      waiting = eff
      return
    end
    local top, bottom = -(H + wave), 0
    local mover = ui.Item { y = open and top or bottom, width = W, height = H + wave,
      ui.Rect { width = W, height = H, color = "#ffffff" },
      ui.Path { y = H, width = W, height = wave, view_box = { 0, 0, W, wave }, d = M.rain(W, wave),
        fill_color = "#ffffff" } }
    mask = ui.Item { width = W, height = H, mover }
    set_mask(node, mask, o.invert == true)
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
      if open then clear_mask(node, mask) mask = nil end
      if done then done(reason) end
    end }
  end
  function h.play(open, done)
    clear()
    local mine = token
    if open and o.defer ~= false then
      mask = ui.Item {}
      set_mask(node, mask, o.invert == true)
      defer = morf.time.timer(32, function()
        defer = nil
        require("lib.kit.props").untracked(function() run(open, done, mine) end)
      end, false)
      return
    end
    run(open, done, mine)
  end
  h.stop = clear
  return h
end

-- ------------------------------------------------------------- feedback --

--- Keyframes through `points` ({ at, value }), each stretch between two
--- held in `n` steps as a stylesheet's steps(n) holds it.
function M.stepped(points, n)
  local keys = {}
  for k = 1, #points - 1 do
    local a, b = points[k], points[k + 1]
    for i = 0, n - 1 do
      local v = a[2] + (b[2] - a[2]) * i / n
      keys[#keys + 1] = { at = a[1] + (b[1] - a[1]) * i / n, value = v }
      keys[#keys + 1] = { at = a[1] + (b[1] - a[1]) * (i + 1) / n - 1e-3, value = v }
    end
  end
  keys[#keys + 1] = { at = points[#points][1], value = points[#points][2] }
  return keys
end

local SHIMMER = M.stepped({ { 0, 0.84 }, { 0.55, 0.46 }, { 1, 0.84 } }, 4)
local DROP_FADE = M.stepped({ { 0, 0 }, { 0.24, 1 }, { 1, 0 } }, 7)
local DROP_FALL = M.stepped({ { 0, 0 }, { 1, 14 } }, 7)
M.TAP = M.stepped({ { 0, 0 }, { 0.32, -2 }, { 0.74, 1 }, { 1, 0 } }, 3)

--- A mask opaque along the top and bottom edges and `low` between `from`
--- and `to` (halo's px-edges).
local function edges(low, from, to)
  return { gradient = { angle = 180, stops = { 1, { low, from }, { low, to }, 1 } } }
end

--- A blob of `ink` (a binding) at `alpha` in its middle, fading out to its
--- `rx` by `ry` ellipse.
local function blob(rx, ry, ink, alpha)
  return ui.Rect { width = 2 * rx, height = 2 * ry,
    gradient = function()
      local c = get(ink)
      return { kind = "radial", at = { 0.5, 0.5 }, radius = 0.5, stops = { c:alpha(alpha or 1), c:alpha(0) } }
    end }
end

-- halo's px-specks: a 32 x 20 tile of squares, { x, y, size, half }.
local SPECKS = {
  { 1, 1, 3 }, { 17, 5, 2 }, { 9, 13, 3 }, { 25, 17, 2 },
  { 9, 1, 2, true }, { 25, 1, 3, true }, { 5, 9, 2, true }, { 21, 13, 2, true }, { 13, 17, 2, true },
  { 29, 9, 2, true },
}

--- Path data for the specks of one weight (`half`) tiled over `w` x `h`,
--- the tile scaled by `s`.
local function specks(w, h, s, half)
  local parts, tw, th = {}, 32 * s, 20 * s
  for ty = 0, math.ceil(h / th) - 1 do
    for tx = 0, math.ceil(w / tw) - 1 do
      for _, p in ipairs(SPECKS) do
        if (p[4] == true) == half then
          local x, y, d = tx * tw + p[1] * s, ty * th + p[2] * s, p[3] * s
          if x < w and y < h then parts[#parts + 1] = ("M%g %gh%gv%gh%gz"):format(x, y, d, d, -d) end
        end
      end
    end
  end
  return table.concat(parts, " ")
end

--- A mask of the specks, the tile scaled by `s`, and its sizer.
local function speck_mask(s)
  local full = ui.Path { fill_color = "#ffffff" }
  local half = ui.Path { fill_color = "#ffffff80" }
  return ui.Item { full, half }, function(W, H)
    for _, p in ipairs { full, half } do p.width, p.height, p.view_box = W, H, { 0, 0, W, H } end
    full.d, half.d = specks(W, H, s, false), specks(W, H, s, true)
  end
end

--- Path data for halo's px-check: a 4 px checker over `w` x `h`.
local function checker(w, h)
  local parts = {}
  for j = 0, math.ceil(h / 4) - 1 do
    for i = 0, math.ceil(w / 4) - 1 do
      if (i + j) % 2 == 1 then parts[#parts + 1] = ("M%d %dh4v4h-4z"):format(i * 4, j * 4) end
    end
  end
  return table.concat(parts, " ")
end

--- What the pointer raises on a control (halo's pixel-feedback), in `ink`
--- (a binding), round where it is (`t.pointer_x`, `t.pointer_y`): a glow
--- line along the top and a faint spark, specks lit (revealed downwards in
--- eight steps, shimmering in four), and a flash of finer specks as it comes
--- over, which a press takes away. Shown while hovered or focused from the
--- keyboard, and not disabled.
function M.hover(t, ink)
  local glow, spark = blob(42, 2, ink), blob(64, 32, ink, 0.12)
  glow.y = -2
  local before = ui.Item { clip = true, glow, spark }
  local lit = blob(78, 48, ink)
  local lit_mask, lit_size = speck_mask(1)
  local lit_in = ui.Item { mask = lit_mask, lit }
  local shine = ui.Item { mask = edges(0.067, 0.32, 0.68), opacity = 0.84, lit_in }
  local after = ui.Item { clip = true, shine }
  local flash = blob(68, 1, ink)
  local flash_mask, flash_size = speck_mask(0.75)
  local flash_in = ui.Item { mask = flash_mask, flash }
  local span = ui.Item { mask = edges(0.067, 0.32, 0.68), opacity = 0, flash_in }
  local fresh = ui.Item { clip = true, span }
  local node = ui.Item { anchors = { fill = true }, z = 29, visible = false, before, after, fresh }
  local running, shimmer, size, was
  local function place(x, y)
    if not size then return end
    local W, H = size[1], size[2]
    if (x or -1) < 0 or (y or -1) < 0 then x, y = W / 2, H / 2 end
    glow.x = x - 42
    spark.x, spark.y = x - 64, y - 32
    lit.x, lit.y = x - 78, y - 48
    flash.x, flash.y = x - 68, y - H
  end
  morf.effect("pixel.hover.at." .. tostring(node), function() place(t.pointer_x, t.pointer_y) end, { owner = node })
  morf.effect("pixel.hover.down." .. tostring(node), function() if t.down == true then fresh.visible = false end end,
    { owner = node })
  morf.effect("pixel.hover." .. tostring(node), function()
    local on = (t.hovered == true or t.visual_focus == true) and t.enabled ~= false
    local W, H = t.width or 0, t.height or 0
    if on and W > 0 and H > 0 and (not size or size[1] ~= W or size[2] ~= H) then
      size = { W, H }
      lit_size(W, H)
      flash_size(W, H)
      for _, n in ipairs { lit_in, shine, flash_in, span } do n.width, n.height = W, H end
      before.width, after.width, fresh.width = W, W, W
      flash.height = 2 * H
      place(t.pointer_x, t.pointer_y)
    end
    if on == was then return end
    was = on
    if running then running:stop() running = nil end
    if shimmer then shimmer:stop() shimmer = nil end
    node.visible = on
    if not on or not size then return end
    before.height, after.height, fresh.height = 0, 0, 0
    fresh.visible, span.opacity = true, 0.46
    running = morf.animation.play { { parallel = {
      { node = before, property = "height", from = 0, to = H, duration = 200, easing = M.steps(8) },
      { node = after, property = "height", from = 0, to = H, duration = 280, easing = M.steps(8) },
      { node = fresh, property = "height", from = 0, to = H, duration = 300, easing = M.steps(10) },
      { node = span, property = "opacity", from = 0.46, to = 0, duration = 400, easing = M.steps(6) },
    } }, on_finished = function() running = nil end }
    shimmer = morf.animation.play { loops = "forever",
      { node = shine, property = "opacity", duration = 1800, keyframes = SHIMMER } }
  end, { owner = node })
  return node
end

--- A press as halo's Pixel answers it, in `ink` (a binding): a checker scan
--- lit round where it went down (`t.press_x`), revealed downwards in eight
--- steps and faded in five, and five pixels falling out of the control's
--- foot. Made at the first press.
function M.press(t, ink)
  local holder = ui.Item { anchors = { fill = true }, z = 30 }
  local hit, cells, inner, scan, reveal, drops, running, was, size
  local function make()
    hit = blob(60, 1, ink)
    cells = ui.Path { fill_color = "#ffffff" }
    inner = ui.Item { mask = cells, hit }
    scan = ui.Item { mask = edges(0.267, 0.36, 0.64), opacity = 0, inner }
    reveal = ui.Item { clip = true, scan }
    ui.reparent(reveal, holder)
    drops = {}
    for k = 1, 5 do
      local s = k % 2 == 1 and 2 or 3
      drops[k] = ui.Rect { width = s, height = s, color = ink, opacity = 0 }
      ui.reparent(drops[k], holder)
    end
  end
  morf.effect("pixel.press." .. tostring(holder), function()
    local on = t.down == true
    if on == was then return end
    was = on
    if not on then return end
    if not hit then make() end
    local W, H = t.width or 0, t.height or 0
    if W <= 0 or H <= 0 then return end
    if not size or size[1] ~= W or size[2] ~= H then
      size = { W, H }
      cells.width, cells.height, cells.view_box, cells.d = W, H, { 0, 0, W, H }, checker(W, H)
      inner.width, inner.height, scan.width, scan.height = W, H, W, H
      hit.height = 2 * H
    end
    local x = t.press_x or -1
    if x < 0 then x = W / 2 end
    hit.x, hit.y = x - 60, -H / 2
    reveal.width, reveal.height, scan.opacity = W, 0, 0.46
    local tracks = {
      { node = reveal, property = "height", from = 0, to = H, duration = 200, easing = M.steps(8) },
      { node = scan, property = "opacity", from = 0.46, to = 0, duration = 290, easing = M.steps(5) },
    }
    local at = math.max(W * 0.2, math.min(W * 0.8, x))
    local pitch = math.min(W * 0.09, 8)
    for k, drop in ipairs(drops) do
      local s = drop.width
      drop.x, drop.y, drop.translate_y, drop.opacity = at + (k - 3) * pitch - 2 + (3 - s) / 2, H - 3 + (3 - s) / 2, 0, 0
      local d = k % 3 == 0 and 250 or 350
      local delay = k % 2 == 1 and 50 or 0
      tracks[#tracks + 1] = { node = drop, property = "translate_y", duration = d, delay = delay, keyframes = DROP_FALL }
      tracks[#tracks + 1] = { node = drop, property = "opacity", duration = d, delay = delay, keyframes = DROP_FADE }
    end
    if running then running:stop() end
    running = morf.animation.play { { parallel = tracks }, on_finished = function() running = nil end }
  end, { owner = holder })
  return holder
end

return M
