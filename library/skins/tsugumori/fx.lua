-- The tsugumori skin's pieces of motion, after halo's Tsugumori
-- (halo-protocol styles/themes.css, halo-bff tsugumori.js) and eva's port of
-- it: the reticle a control wears under the pointer (four brackets that
-- close in from further out, a wash, a glint) and the flash and scan beam a
-- press sends across it; the cover a panel arrives under, naming its unit;
-- the vertical lock a small one opens with; a danger hatch; corner ticks
-- that engage.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

local function get(v) if type(v) == "function" then return v() end return v end

--- halo's --ts-ease and --ts-snap.
M.EASE = { 0.33, 1, 0.68, 1 }
M.SNAP = { 0.25, 1.4, 0.45, 1 }
M.OUT = { 0.16, 1, 0.3, 1 }

-- Outward, per corner: top left, top right, bottom left, bottom right.
local OUTWARD = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
local CORNER = { { left = true, top = true }, { right = true, top = true }, { left = true, bottom = true },
  { right = true, bottom = true } }

--- Four corner brackets of `leg()` px legs `weight` thick in `ink` (a
--- binding), `glow` px of it round them, over a box: returns the node and
--- `marks`, one node per corner to move outward along OUTWARD.
function M.brackets(leg, weight, ink)
  local node = ui.Item { anchors = { fill = true } }
  local marks = {}
  local paths = {
    ("M0 0H%gV%gH%gV%gH0Z"):format(leg, weight, weight, leg),
    ("M0 0H%gV%gH%gV%gH0Z"):format(leg, leg, leg - weight, weight),
    ("M0 0H%gV%gH%gV%gH0Z"):format(weight, leg - weight, leg, leg),
    ("M%g 0H%gV%gH0V%gH%gZ"):format(leg - weight, leg, leg, leg - weight, leg - weight),
  }
  for i, corner in ipairs(CORNER) do
    marks[i] = ui.Path { anchors = corner, width = leg, height = leg, view_box = { 0, 0, leg, leg },
      d = paths[i], fill_color = ink }
    ui.reparent(marks[i], node)
  end
  return node, marks
end

--- A press as Tsugumori answers it, over `t`'s box in `ink`: a flash that
--- fades from 19 % and a beam -- a bright 3 px bar with a 13 px trail --
--- that crosses it left to right. Made at the first press.
function M.scan(t, ink)
  local holder = ui.Item { anchors = { fill = true }, clip = true }
  local flash, beam, running, was
  morf.effect("tsugumori.scan." .. tostring(holder), function()
    local on = t.down == true
    if on == was then return end
    was = on
    if not on then return end
    local W = t.width or 0
    if W <= 2 then return end
    if not flash then
      flash = ui.Rect { anchors = { fill = true }, color = ink, opacity = 0 }
      beam = ui.Item { x = -16, width = 16, anchors = { top = true, bottom = true }, opacity = 0,
        ui.Rect { width = 13, anchors = { top = true, bottom = true },
          gradient = function() local c = get(ink) return { angle = 90, stops = { c:alpha(0), c:alpha(0.5) } } end },
        ui.Rect { x = 13, width = 3, anchors = { top = true, bottom = true }, color = ink,
          shadow_color = function() return get(ink):alpha(0.8) end, shadow_blur = 5 } }
      ui.reparent(flash, holder)
      ui.reparent(beam, holder)
    end
    if running then running:stop() end
    running = morf.animation.play { { parallel = {
      { node = flash, property = "opacity", from = 0.19, to = 0, duration = 330, easing = M.EASE },
      { node = beam, property = "x", from = -16, to = W, duration = 320, easing = M.EASE },
      { node = beam, property = "opacity", duration = 330, keyframes = {
        { at = 0, value = 0 }, { at = 0.08, value = 1 }, { at = 0.7, value = 0.8 }, { at = 1, value = 0 } } },
    } }, on_finished = function() running = nil end }
  end, { owner = holder })
  return holder
end

--- The reticle a control wears while the pointer is on it (halo's
--- ts-reticle), in `ink` (a binding) with its wash in `wash`: brackets of
--- legs a third of its shorter side (10 at most) that close in from 12 px
--- out to 1 in and settle 2 out; a diagonal glint that crosses it once; a
--- wash of 5.5 %, 18 % while pressed, when the brackets sit on its edges.
function M.reticle(t, ink, wash)
  local function leg() return math.max(4, math.min(10, math.min(t.width or 30, t.height or 30) / 3)) end
  local tint = ui.Rect { anchors = { fill = true }, color = wash or ink, opacity = 0,
    behavior = { opacity = { duration = 140, easing = M.EASE } } }
  local glint = ui.Path { x = -36, width = 28, height = function() return math.max(1, t.height or 1) end,
    view_box = { 0, 0, 28, 100 }, d = "M20 0 H28 L8 100 H0 Z", fill_color = ink, opacity = 0 }
  local frame, marks = M.brackets(leg(), 1, ink, 3)
  frame.opacity = 0
  local node = ui.Item { anchors = { fill = true }, z = 30, tint, ui.Item { anchors = { fill = true }, clip = true, glint },
    frame, M.scan(t, ink) }
  local hovered, closing, sweeping
  morf.effect("tsugumori.reticle." .. tostring(node), function()
    local over, down = t.hovered == true and t.enabled ~= false, t.down == true
    local entering = over and not hovered
    hovered = over
    tint.opacity = down and 0.18 or (over and 0.055 or 0)
    frame.opacity = (over or down) and 1 or 0
    if closing then closing:stop() closing = nil end
    local tracks = {}
    for i, mark in ipairs(marks) do
      for axis, property in ipairs { "translate_x", "translate_y" } do
        local out = OUTWARD[i][axis]
        local rest = down and 0 or out * 2
        if entering and not down then
          tracks[#tracks + 1] = { node = mark, property = property, duration = 290, keyframes = {
            { at = 0, value = out * 12 }, { at = 0.55, value = -out, easing = M.EASE },
            { at = 1, value = rest, easing = { 0.5, 1, 0.89, 1 } } } }
        else mark[property] = rest end
      end
    end
    if #tracks > 0 then closing = morf.animation.play { { parallel = tracks }, on_finished = function() closing = nil end } end
    if entering then
      local W = t.width or 0
      if sweeping then sweeping:stop() end
      sweeping = morf.animation.play { { parallel = {
        { node = glint, property = "x", from = -36, to = W + 64, duration = 440, easing = { 0.27, 0.75, 0.45, 1 } },
        { node = glint, property = "opacity", duration = 440, keyframes = {
          { at = 0, value = 0 }, { at = 0.13, value = 0.33 }, { at = 0.65, value = 0.27 }, { at = 1, value = 0 } } },
      } }, on_finished = function() sweeping = nil end }
    end
  end, { owner = node })
  return node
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

-- --------------------------------------------------------------- panels --

--- `node` (a panel) arriving as halo's Tsugumori brings its panels in:
--- clipped in from its left over `o.hold` (140) ms under a cover of the
--- primary that names its unit (`o.unit`, `o.code`, `o.size` px) between four
--- brackets, which then uncovers to the right in 220 ms with a bar riding
--- its edge; leaving, the cover comes back in 130 ms and the panel is
--- clipped away to its left in 110. Colours: `o.fill`, `o.on_fill`, `o.bar`
--- (bindings); `o.font`, `o.mono`. `play(open)`, `stop()`.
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

function M.cover(node, o)
  local h, running, shutter, mask, waiting, defer, token = {}, nil, nil, nil, nil, nil, 0
  local function clear()
    token = token + 1
    if defer then defer:cancel() defer = nil end
    if waiting then waiting:dispose() waiting = nil end
    if running then local r = running running = nil r:stop() end
    if shutter then ui.destroy(shutter, true) shutter = nil end
    clear_mask(node, mask)
    mask = nil
  end
  local function size_of()
    local W, H = node.layout_width or 0, node.layout_height or 0
    if W <= 0 then W = tonumber(node.width) or (o and o.width) or 0 end
    if H <= 0 then H = tonumber(node.height) or (o and o.height) or 0 end
    return W, H
  end
  local function inside(W, H)
    local size = o.size or 24
    local box = ui.Item { width = W, height = H, ui.Rect { anchors = { fill = true }, color = o.fill } }
    for i, corner in ipairs(CORNER) do
      local mark = ui.Item { anchors = corner, width = 10, height = 10,
        ui.Rect { anchors = corner, width = 10, height = 2, color = o.on_fill },
        ui.Rect { anchors = corner, width = 2, height = 10, color = o.on_fill } }
      mark.translate_x, mark.translate_y = -OUTWARD[i][1] * 8, -OUTWARD[i][2] * 8
      ui.reparent(mark, box)
    end
    if H >= size + 12 and o.unit then
      ui.reparent(ui.Text { x = 0, width = W, y = H / 2 - 8 - size / 2, height = size + 4, text = o.unit,
        font_family = o.font, font_size = size, font_weight = 500, letter_spacing = 3, color = o.on_fill,
        horizontal_alignment = "center", vertical_alignment = "center" }, box)
    end
    if H >= size + 44 and o.code then
      ui.reparent(ui.Text { x = 0, width = W, y = H / 2 + (size + 10) / 2 - 6, height = 12, text = o.code,
        font_family = o.mono, font_size = 10, font_weight = 600, letter_spacing = 1.5, color = o.on_fill,
        horizontal_alignment = "center", vertical_alignment = "center" }, box)
    end
    ui.reparent(ui.Rect { width = 4, height = H, color = o.bar }, box)
    return box
  end
  local function run(open, mine)
    if mine ~= token then return end
    local W, H = size_of()
    if W <= 0 or H <= 0 then
      if open then mask = ui.Item {} set_mask(node, mask) end
      local eff
      eff = morf.effect("tsugumori.cover.wait." .. tostring(node) .. "." .. mine, function()
        local w, ht = node.layout_width or 0, node.layout_height or 0
        if w > 0 and ht > 0 and mine == token then
          if waiting == eff then waiting = nil end
          if eff then eff:dispose() eff = nil end
          if open then
            defer = morf.time.timer(32, function()
              defer = nil
              require("lib.kit.props").untracked(function() run(open, mine) end)
            end, false)
          else
            require("lib.kit.props").untracked(function() run(open, mine) end)
          end
        end
      end, { owner = node })
      waiting = eff
      return
    end
    local hold = o.hold or 140
    local reveal = ui.Rect { width = open and 0 or W, height = H, color = "#ffffff" }
    mask = ui.Item { width = W, height = H, reveal }
    set_mask(node, mask)
    shutter = ui.Item { z = 2000, clip = true, x = open and 0 or W, width = open and W or 0, height = H }
    ui.reparent(inside(W, H), shutter)
    ui.reparent(shutter, node)
    local tracks
    if open then
      tracks = {
        { node = reveal, property = "width", to = W, duration = hold, easing = M.EASE },
        { node = shutter, property = "x", to = W, delay = hold, duration = 220, easing = M.OUT },
        { node = shutter, property = "width", to = 0, delay = hold, duration = 220, easing = M.OUT },
      }
    else
      tracks = {
        { node = shutter, property = "x", to = 0, duration = 130, easing = "in_quad" },
        { node = shutter, property = "width", to = W, duration = 130, easing = "in_quad" },
        { node = reveal, property = "width", to = 0, delay = 130, duration = 110, easing = "in_quad" },
      }
    end
    running = morf.animation.play { { parallel = tracks }, on_finished = function()
      if mine ~= token then return end
      running = nil
      if open then
        if shutter then ui.destroy(shutter, true) shutter = nil end
        clear_mask(node, mask)
        mask = nil
      end
    end }
  end
  function h.play(open)
    clear()
    local mine = token
    if open then
      mask = ui.Item {}
      set_mask(node, mask)
      defer = morf.time.timer(32, function()
        defer = nil
        require("lib.kit.props").untracked(function() run(open, mine) end)
      end, false)
      return
    end
    run(open, mine)
  end
  h.stop = clear
  return h
end

--- `node` opening from a band across its middle (halo's ts-lock): 6 %, half
--- by 40 % of `o.duration` (280 ms), whole; shutting, the reverse in 120.
function M.lock(node, o)
  o = o or {}
  local h, running, mask, waiting, defer, token = {}, nil, nil, nil, nil, 0
  local function clear()
    token = token + 1
    if defer then defer:cancel() defer = nil end
    if waiting then waiting:dispose() waiting = nil end
    if running then local r = running running = nil r:stop() end
    clear_mask(node, mask)
    mask = nil
  end
  local function size_of()
    local W, H = node.layout_width or 0, node.layout_height or 0
    if W <= 0 then W = tonumber(node.width) or (o and o.width) or 0 end
    if H <= 0 then H = tonumber(node.height) or (o and o.height) or 0 end
    return W, H
  end
  local function run(open, mine)
    if mine ~= token then return end
    local W, H = size_of()
    if W <= 0 or H <= 0 then
      if open then mask = ui.Item {} set_mask(node, mask) end
      local eff
      eff = morf.effect("tsugumori.lock.wait." .. tostring(node) .. "." .. mine, function()
        local w, ht = node.layout_width or 0, node.layout_height or 0
        if w > 0 and ht > 0 and mine == token then
          if waiting == eff then waiting = nil end
          if eff then eff:dispose() eff = nil end
          if open then
            defer = morf.time.timer(32, function()
              defer = nil
              require("lib.kit.props").untracked(function() run(open, mine) end)
            end, false)
          else
            require("lib.kit.props").untracked(function() run(open, mine) end)
          end
        end
      end, { owner = node })
      waiting = eff
      return
    end
    local band = ui.Rect { width = W, color = "#ffffff", y = open and H * 0.47 or 0, height = open and H * 0.06 or H }
    mask = ui.Item { width = W, height = H, band }
    set_mask(node, mask)
    local d = open and (o.duration or 280) or 120
    local function keys(full, mid, low)
      if open then return { { at = 0, value = low }, { at = 0.4, value = mid }, { at = 1, value = full } } end
      return { { at = 0, value = full }, { at = 1, value = low } }
    end
    running = morf.animation.play { { parallel = {
      { node = band, property = "y", duration = d, keyframes = keys(0, H * 0.26, H * 0.47) },
      { node = band, property = "height", duration = d, keyframes = keys(H, H * 0.48, H * 0.06) },
    } }, on_finished = function()
      if mine ~= token then return end
      running = nil
      if open then clear_mask(node, mask) mask = nil end
    end }
  end
  function h.play(open)
    clear()
    local mine = token
    if open then
      mask = ui.Item {}
      set_mask(node, mask)
      defer = morf.time.timer(32, function()
        defer = nil
        require("lib.kit.props").untracked(function() run(open, mine) end)
      end, false)
      return
    end
    run(open, mine)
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

--- Corner ticks of `leg` px on `node`'s box in `ink`, `z` over it, that engage
--- (halo's ts-engage: from 10 px out, unseen, to 2 in, then home) when
--- `play()` is called; returns `{ node, play }`.
function M.ticks(node, ink, leg, z)
  local frame, marks = M.brackets(leg or 9, 1, ink)
  frame.z = z or 41
  ui.reparent(frame, node)
  local running
  local h = { node = frame }
  function h.play()
    if running then running:stop() end
    local tracks = { { node = frame, property = "opacity", duration = 380, keyframes = {
      { at = 0, value = 0 }, { at = 0.65, value = 1 }, { at = 1, value = 1 } } } }
    for i, mark in ipairs(marks) do
      for axis, property in ipairs { "translate_x", "translate_y" } do
        local out = OUTWARD[i][axis]
        tracks[#tracks + 1] = { node = mark, property = property, duration = 380, keyframes = {
          { at = 0, value = out * 10 }, { at = 0.65, value = -out * 2, easing = M.SNAP }, { at = 1, value = 0 } } }
      end
    end
    running = morf.animation.play { { parallel = tracks }, on_finished = function() running = nil end }
  end
  return h
end

return M
