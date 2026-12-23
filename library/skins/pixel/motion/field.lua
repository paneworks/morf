-- The pixel skin's field verbs (lib.kit.motion), each a front of pixels
-- (skins.pixel.fx) held at a gesture's progress: a surface swiped away
-- breaks up the way it goes; a notification comes together from its side;
-- a lock dissolves upward; a workspace's mark comes together where it is;
-- the page behind another sinks under a dither; something held wears a
-- pixel at each corner.
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")
local pose = require("skins.base.motion.pose")

local M = {}

local ms, WAY = fx.ms, fx.WAY
local clamp = pose.clamp
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function settle(name) return { duration = ms(name or "duration_normal"), easing = fx.OUT } end

local fronts = setmetatable({}, { __mode = "k" })
-- The front node wears for the verb that carries it the way turn, in
-- cells of cell px: worn while some of it is hidden.
local function front(node, turn, cell)
  local W, H = node.layout_width or 0, node.layout_height or 0
  if W <= 0 or H <= 0 then return nil end
  local f = fronts[node]
  if not f or f.turn ~= turn or f.w ~= W or f.h ~= H then
    cell = cell or fx.cell(W, H)
    local shape = fx.wipe { cell = cell, turn = turn, width = W, height = H, at = 0 }
    f = { turn = turn, w = W, h = H, shape = shape, far = fx.across(turn, W, H, cell * fx.DEPTH),
      mask = fx.field { width = W, height = H, fill_color = "#ffffff", shape } }
    fronts[node] = f
  end
  return f
end

-- node shown a share p of the way behind its front, with parts
-- carried beside it; the front comes off once all of it is shown.
local function shown(node, turn, p, parts, release, invert, name)
  local f = front(node, turn)
  if not f then return pose.all(parts, release, settle(name)) end
  local function off() fx.clear(node, f.mask) fronts[node] = nil end
  local at = f.far * (invert and 1 - p or p)
  if release and node.mask ~= f.mask then f.shape.at = f.far * (invert and p or 1 - p) end
  if p < 1 or release then fx.wear(node, f.mask, invert) end
  parts[#parts + 1] = { f.shape, { at = at } }
  if not release then
    pose.all(parts)
    if p >= 1 then off() end
    return
  end
  return pose.all(parts, pose.after(release, function() if p >= 1 then off() end end), settle(name))
end

--- A surface swiped away: it follows the finger and breaks up from its
--- trailing side as it nears gone; let go, it goes or comes back together.
function M.dismiss(_, node, o)
  local along = o.axis == "y" and "translate_y" or "translate_x"
  local ahead = (o.offset or 0) >= 0
  local turn = o.axis == "y" and (ahead and WAY.down or WAY.up) or (ahead and WAY.right or WAY.left)
  local gone = clamp(o.progress)
  if ms("duration_normal") <= 0 then
    return pose.all({ { node, { [along] = o.offset, opacity = 1 - gone } } }, o.release, settle())
  end
  return shown(node, turn, 1 - gone, { { node, { [along] = o.offset } } }, o.release, true)
end

local worn = setmetatable({}, { __mode = "k" })
-- A pixel of the accent at each corner of node, made once.
local function corners(node)
  local made = worn[node]
  if made then return made end
  made = { pixels = {} }
  local field = { z = 60, visible = false, anchors = { fill = true, margins = -8 }, fill_color = role("accent_fill") }
  for i, at in ipairs { { "left", "top" }, { "right", "top" }, { "right", "bottom" }, { "left", "bottom" } } do
    made.pixels[i] = ui.SdfShape { shape = "box", width = 4, height = 4,
      anchors = { [at[1]] = true, [at[2]] = true, [at[1] .. "_margin"] = 4, [at[2] .. "_margin"] = 4 } }
    field[i] = made.pixels[i]
  end
  made.node = fx.field(field)
  ui.reparent(made.node, node)
  worn[node] = made
  return made
end

local OUT = { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }

--- Something held, o.progress lifted (0 at rest, 1 held): it follows
--- o.x, o.y, and a pixel comes out to each of its corners.
function M.drag(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local made = corners(node)
  made.node.visible = true
  local function off() if p == 0 then made.node.visible = false end end
  local parts = { { node, { translate_x = o.x, translate_y = o.y } } }
  for i, pixel in ipairs(made.pixels) do
    parts[#parts + 1] = { pixel, { translate_x = OUT[i][1] * 8 * (1 - p), translate_y = OUT[i][2] * 8 * (1 - p) } }
  end
  if not o.release then pose.all(parts) off() return end
  return pose.all(parts, pose.after(o.release, off), settle())
end

local veils = setmetatable({}, { __mode = "k" })
-- A dither of the scrim over a page, made once.
local function veil(page)
  local made = veils[page]
  if made then return made end
  local shape = fx.wipe { cell = 4, turn = 0, anchors = { fill = true }, fuzz = 4096, at = 0 }
  made = { shape = shape, node = fx.field { z = 989, anchors = { fill = true }, visible = false, fill_color = role("scrim"), shape } }
  ui.reparent(made.node, page)
  veils[page] = made
  return made
end

--- A paged view between pages.from and pages.to, o.progress 0 to
--- 1, o.direction 1 bringing to in front and -1 taking from away in
--- front: the page behind sinks under a dither as it is covered.
function M.page(_, pages, o)
  local p = clamp(o.progress)
  local back, lift = pages.from, 1 - p
  if (o.direction or 1) < 0 then back, lift = pages.to, p end
  if not back or back == pages.front then
    if o.release and o.release.on_done then o.release.on_done() end
    return
  end
  local v = veil(back)
  v.node.visible = true
  local function off() if p == 0 or p == 1 then v.node.visible = false end end
  local parts = { { v.shape, { at = 2600 * (1 - lift) } } }
  if not o.release then pose.all(parts) off() return end
  return pose.all(parts, pose.after(o.release, off), settle("duration_page"))
end

-- The way each side brings a notification in, and from how far.
local FROM = { right = { WAY.left, 16, 0 }, left = { WAY.right, -16, 0 }, top = { WAY.down, 0, -12 }, bottom = { WAY.up, 0, 12 } }

--- A notification arriving from o.from ("right", "left", "top",
--- "bottom"), o.progress 0 to 1: it comes together from that side.
function M.notify(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local from = FROM[o.from or "right"] or FROM.right
  local parts = { { node, { translate_x = from[2] * (1 - p), translate_y = from[3] * (1 - p), opacity = p > 0 and 1 or 0 } } }
  if ms("duration_normal") <= 0 then return pose.all(parts, o.release, settle()) end
  if o.release and p > 0 then node.opacity = 1 end
  return shown(node, from[1], p, parts, o.release, false, "duration_long")
end

--- A lock giving way, o.progress 0 to 1 (gone): it breaks up from its
--- foot, in large cells.
function M.unlock(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  if ms("duration_normal") <= 0 then return pose.all({ { node, { opacity = 1 - p } } }, o.release, settle()) end
  return shown(node, WAY.up, 1 - p, {}, o.release, true, "duration_page")
end

--- A workspace indicator's mark arriving at o.to, o.progress 0 to 1:
--- it comes together where it is.
function M.workspace(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  if ms("duration_normal") <= 0 then return pose.all({ { node, { opacity = 1 } } }, o.release, settle()) end
  return shown(node, WAY.down, 0.25 + 0.75 * p, {}, o.release)
end

return M
