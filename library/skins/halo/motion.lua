-- halo's motion verbs (lib.kit.motion), one set per skin: `pixel`'s
-- change_skin wipes the old look away downwards in steps, its edge a dither
-- of blocks; `material`'s appear opens a menu or a popover from three
-- quarters of its height, squashed, on Material's out curve.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

local BAYER = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }
local STEPS, WIPE, WAVE, CELL = 15, 480, 96, 12

-- The dither over `w` x `WAVE`: blocks that grow denser downwards.
local function dither(w)
  local parts, rows = {}, WAVE // CELL
  for r = 0, rows - 1 do
    local keep = (r + 0.5) / rows
    for c = 0, math.ceil(w / CELL) - 1 do
      if BAYER[(r % 4) * 4 + (c % 4) + 1] / 16 < keep then
        parts[#parts + 1] = ("M%d %dh%dv%dh%dz"):format(c * CELL, r * CELL, CELL, CELL, -CELL)
      end
    end
  end
  return table.concat(parts, " ")
end

M.pixel = {}

--- The old look held over `root` (`o.picture`, a scrim until it shows)
--- and wiped down in `STEPS` steps; `o.held` waits for `go()`.
function M.pixel.change_skin(_, root, o)
  o = o or {}
  local finished = false
  local function finish()
    if finished then return end
    finished = true
    if o.on_done then o.on_done() end
  end
  local W = o.width or root.layout_width or 0
  local H = o.height or root.layout_height or 0
  if W <= 0 or H <= 0 then
    finish()
    return { stop = function() end, go = function() end }
  end
  local mover = ui.Item { y = -WAVE, width = W, height = H + WAVE,
    ui.Path { width = W, height = WAVE, view_box = { 0, 0, W, WAVE }, d = dither(W), fill_color = "#ffffff" },
    ui.Rect { y = WAVE, width = W, height = H, color = "#ffffff" } }
  local tokens = require("lib.kit.tokens")
  local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
  local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000,
    mask = ui.Item { width = W, height = H, mover },
    ui.Rect { anchors = { fill = true }, color = tokens.role("scrim"),
      visible = function() return picture == nil or picture.status ~= "ready" end } }
  if picture then ui.reparent(picture, cover) end
  ui.reparent(cover, root)
  local keys = {}
  for i = 0, STEPS do
    local y = -WAVE + (H + WAVE) * i / STEPS
    keys[#keys + 1] = { at = i / STEPS, value = y }
    if i < STEPS then keys[#keys + 1] = { at = (i + 1) / STEPS - 1e-3, value = y } end
  end
  local running, started
  local function done()
    if cover then ui.destroy(cover, true) cover = nil end
    finish()
  end
  local function go()
    if started or not cover then return end
    started = true
    running = morf.animation.play { { node = mover, property = "y", duration = WIPE, keyframes = keys },
      on_finished = function() running = nil done() end }
  end
  if not o.held then go() end
  return { go = go, stop = function()
    if running then local r = running running = nil r:stop() end
    done()
  end }
end

M.material = {}

local ANCHORED = { popover_menu = true, popover_menu_bar = true, popover = true, dropdown = true }

--- A menu or popover from 0.87 x 0.72 of itself about the side it hangs
--- from, overshooting a little; anything else as the base skin has it.
function M.material.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  if not ANCHORED[widget] or require("lib.kit.appearance").reduced() then return out end
  local spring = ui.spring { stiffness = 420, damping = 34 }
  out.scale = 1
  out.translate_x, out.translate_y = 0, 0
  out.scale_x = function() return state.open() and 1 or 0.87 end
  out.scale_y = function() return state.open() and 1 or 0.72 end
  out.behavior.scale_x, out.behavior.scale_y = spring, spring
  return out
end

return M
