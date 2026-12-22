-- The pixel skin's pieces of motion: each motion's held steps from the
-- tokens; `unfold`, a box opening the way a game's dialogue does, its line
-- riding the edge; and `dissolve`, a node coming in through blocks that grow
-- on a grid until they meet.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

local GRID = require("skins.pixel.tokens").GRID

local function reduced() return require("lib.kit.appearance").reduced() end

--- Motion `name`'s `{ steps, duration, easing }`: the installed kit's
--- tokens, else the skin's own.
function M.held(name)
  local held = require("lib.kit.tokens").motion("held")
  if type(held) ~= "table" or held[name] == nil then
    held = require("skins.pixel.tokens").motion(reduced()).held
  end
  return held[name] or held.tone
end

--- A tween of `node`'s `property` to `to` in motion `name`'s held steps.
function M.track(node, property, to, name, from)
  local h = M.held(name)
  return { node = node, property = property, from = from, to = to, duration = h.duration, easing = h.easing }
end

local owned = setmetatable({}, { __mode = "k" })
local function set_mask(node, mask, invert)
  owned[node] = mask
  node.mask, node.mask_invert = mask, invert == true
end
local function clear_mask(node, mask)
  if mask and owned[node] == mask then
    owned[node] = nil
    pcall(function() node.mask, node.mask_invert = nil, false end)
  end
end

-- `{ play(open, done), stop() }` over `node`, waiting until it is laid out:
-- `begin(W, H, open)` gives the mask it wears, the tracks that move it and
-- anything drawn over it, destroyed at the end.
local function played(node, invert, begin)
  local h, running, over, mask, waiting, token = {}, nil, nil, nil, nil, 0
  local function clear()
    token = token + 1
    if waiting then waiting:dispose() waiting = nil end
    if running then local r = running running = nil r:stop() end
    if over then ui.destroy(over, true) over = nil end
    clear_mask(node, mask)
    mask = nil
  end
  local function run(open, done, mine)
    if mine ~= token then return end
    local W, H = node.layout_width or 0, node.layout_height or 0
    if W <= 0 or H <= 0 then
      if open then mask = ui.Item {} set_mask(node, mask, invert) end
      waiting = morf.effect("pixel.fx.wait." .. tostring(node) .. "." .. mine, function()
        if (node.layout_width or 0) > 0 and (node.layout_height or 0) > 0 and mine == token then
          if waiting then waiting:dispose() waiting = nil end
          require("lib.kit.props").untracked(function() run(open, done, mine) end)
        end
      end, { owner = node })
      return
    end
    local tracks
    mask, tracks, over = begin(W, H, open)
    set_mask(node, mask, invert)
    if over then ui.reparent(over, node) end
    running = morf.animation.play { { parallel = tracks }, on_finished = function(reason)
      if mine ~= token then return end
      running = nil
      if over then ui.destroy(over, true) over = nil end
      if open then clear_mask(node, mask) mask = nil end
      if done then done(reason) end
    end }
  end
  function h.play(open, done)
    clear()
    run(open, done, token)
  end
  h.stop = clear
  return h
end

-- How far past a node its shadow may reach.
local ROOM = 4 * GRID

--- `node` unfolding: from its middle line up and down at once, or with
--- `o.from` "top" or "bottom" from that side, in the form motion's held
--- steps (the leave motion's back). `o.line` (a colour) is drawn along each
--- edge that travels. `play(open, done)`, `stop()`.
function M.unfold(node, o)
  o = o or {}
  return played(node, false, function(W, H, open)
    local at = o.from == "top" and 0 or (o.from == "bottom" and H or math.floor(H / 4) * GRID)
    local shut, whole = { at, 0 }, { 0, H }
    local a, b = open and shut or whole, open and whole or shut
    local name = open and "form" or "leave"
    -- The mask's own box runs past the node where the edge is at rest.
    local function room(v) return { v[1] - (v[1] <= 0 and ROOM or 0),
      v[2] + (v[1] <= 0 and ROOM or 0) + (v[1] + v[2] >= H and ROOM or 0) } end
    local ra, rb = room(a), room(b)
    local hole = ui.SdfShape { shape = "box", x = 0, y = ra[1] + ROOM, width = W + 2 * ROOM, height = ra[2] }
    local mask = ui.Sdf { x = -ROOM, y = -ROOM, width = W + 2 * ROOM, height = H + 2 * ROOM, fill_color = "#ffffff",
      edge = "pixel", edge_grid = GRID, hole }
    local tracks = { M.track(hole, "y", rb[1] + ROOM, name), M.track(hole, "height", rb[2], name) }
    if not o.line then return mask, tracks end
    local lead = { z = 1000, anchors = { fill = true }, fill_color = o.line, edge = "pixel", edge_grid = GRID }
    for _, edge in ipairs { "top", "bottom" } do
      if o.from ~= edge then
        local function place(v) return edge == "top" and v[1] or math.max(0, v[1] + v[2] - GRID) end
        local strip = ui.SdfShape { shape = "box", x = 0, y = place(a), width = W, height = GRID }
        lead[#lead + 1] = strip
        tracks[#tracks + 1] = M.track(strip, "y", place(b), name)
      end
    end
    return mask, tracks, ui.Sdf(lead)
  end)
end

--- `node` dissolving in: squares on a grid of `o.pitch` px (16) grow until
--- they meet, in the dissolve motion's held steps, and shrink on the way
--- out. `o.invert` shows it only where the squares are not.
function M.dissolve(node, o)
  o = o or {}
  local pitch = o.pitch or 8 * GRID
  return played(node, o.invert, function(W, H, open)
    local from, to = open and 0 or pitch, open and pitch or 0
    local blocks = ui.SdfShape { shape = "box", x = 0, y = 0, width = W + pitch, height = H + pitch,
      repeat_cell = math.max(from, 0.01), repeat_gap = pitch - from }
    local mask = ui.Sdf { width = W, height = H, fill_color = "#ffffff", edge = "hard", blocks }
    return mask, { M.track(blocks, "repeat_cell", to, "dissolve"), M.track(blocks, "repeat_gap", pitch - to, "dissolve") }
  end)
end

return M
