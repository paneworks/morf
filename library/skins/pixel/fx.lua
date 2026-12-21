-- The pixel skin's pieces of motion, after halo's Pixel: each motion's
-- held steps from the tokens, and the rain a node forms through -- a
-- distance-field mask whose front is torn by noise and snapped to a grid
-- of blocks, an ink band riding it.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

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

--- `node` forming through the rain from its top (halo's pixel-form): a
--- field mask whose front, torn by noise into `o.cell` px blocks (8),
--- falls down it in the held steps of motion `o.motion` ("form"), the
--- rain `o.wave` px deep (96); given `o.ink`, a band of it rides the
--- front. `o.invert` shows `node` only where the mask is not.
--- `play(open, done)` forms it, or takes it back up with `open` false
--- (motion `o.out`, "leave"); formed, it wears no mask. `stop()`.
function M.form(node, o)
  o = o or {}
  local wave, cell = o.wave or 96, o.cell or 8
  local h, running, band, mask, waiting, token = {}, nil, nil, nil, nil, 0
  local function clear()
    token = token + 1
    if waiting then waiting:dispose() waiting = nil end
    if running then local r = running running = nil r:stop() end
    if band then ui.destroy(band, true) band = nil end
    clear_mask(node, mask)
    mask = nil
  end
  local function front(W, H, color, y)
    return ui.SdfShape { shape = "box", x = -wave, y = y, width = W + 2 * wave, height = H + wave,
      noise_amplitude = wave / 2, noise_scale = wave / 3, fill_color = color }
  end
  local function run(open, done, mine)
    if mine ~= token then return end
    local W, H = node.layout_width or 0, node.layout_height or 0
    if W <= 0 or H <= 0 then
      if open then mask = ui.Item {} set_mask(node, mask, o.invert) end
      waiting = morf.effect("pixel.form.wait." .. tostring(node) .. "." .. mine, function()
        if (node.layout_width or 0) > 0 and (node.layout_height or 0) > 0 and mine == token then
          if waiting then waiting:dispose() waiting = nil end
          require("lib.kit.props").untracked(function() run(open, done, mine) end)
        end
      end, { owner = node })
      return
    end
    local top, bottom = -(H + 2 * wave), -wave / 2
    local body = front(W, H, "#ffffff", open and top or bottom)
    mask = ui.Sdf { width = W, height = H, fill_color = "#ffffff", edge = "grid", edge_grid = cell, body }
    set_mask(node, mask, o.invert)
    local motion = open and (o.motion or "form") or (o.out or "leave")
    local tracks = { M.track(body, "y", open and bottom or top, motion) }
    if o.ink then
      local lead = front(W, H, nil, open and top or bottom)
      local trail = front(W, H, nil, (open and top or bottom) - cell)
      trail.operation = "subtract"
      band = ui.Sdf { anchors = { fill = true }, z = 1000, fill_color = o.ink, edge = "grid", edge_grid = cell,
        lead, trail }
      ui.reparent(band, node)
      tracks[2] = M.track(lead, "y", open and bottom or top, motion)
      tracks[3] = M.track(trail, "y", (open and bottom or top) - cell, motion)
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
    run(open, done, token)
  end
  h.stop = clear
  return h
end

return M
