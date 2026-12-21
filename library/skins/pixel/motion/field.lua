-- The pixel skin's field verbs (lib.kit.motion), held on the grid in each
-- motion's steps (skins.pixel.fx): something held casts a hard shadow
-- that steps out and dithers in; the page behind a coming one darkens
-- through a dither of blocks under an ink band at the front's edge; a
-- notification hops in from its side, its grid edge sharpening as it
-- lands; a lock dithers away in blocks; a workspace's mark hops a step and
-- blinks in.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")
local pose = require("skins.base.motion.pose")

local M = {}

local GRID = require("skins.pixel.tokens").GRID
local held, clamp = fx.held, pose.clamp
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function snap(v) return math.floor(v / GRID + 0.5) * GRID end
local function shade() return morf.color("#000000"):alpha(0.25) end
-- `p` held to motion `name`'s steps.
local function stepped(p, name) return pose.steps(p, held(name).steps) end

-- How far round a node its shadow may reach.
local ROOM = 4 * GRID
local lifts = setmetatable({}, { __mode = "k" })
-- A hard shadow the size of `node` under it, seen through a grid of
-- blocks, made once and hidden.
local function lift_of(node)
  local l = lifts[node]
  if l then return l end
  l = { box = ui.SdfShape { shape = "box", x = ROOM, y = ROOM, width = function() return node.layout_width or 0 end,
      height = function() return node.layout_height or 0 end },
    blocks = ui.SdfShape { shape = "box", operation = "intersect", anchors = { fill = true }, repeat_cell = GRID,
      repeat_gap = 3 * GRID } }
  l.node = ui.Sdf { z = -2, visible = false, anchors = { fill = true, margins = -ROOM }, fill_color = shade,
    edge = "grid", edge_grid = GRID, l.box, l.blocks }
  ui.reparent(l.node, node)
  lifts[node] = l
  return l
end

--- Something held, `o.progress` lifted (0 at rest, 1 held) and carried
--- `o.x`, `o.y` on the grid: its hard shadow steps out to two grid steps
--- down and right and dithers from sparse blocks to solid.
function M.drag(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local l, k = lift_of(node), stepped(p, "drag")
  l.node.visible = true
  local release = pose.after(o.release, function() if p == 0 then l.node.visible = false end end)
  if not o.release and p == 0 then l.node.visible = false end
  local out = ROOM + snap(2 * GRID * k)
  return pose.all({ { node, { translate_x = o.x and snap(o.x), translate_y = o.y and snap(o.y) } },
    { l.box, { x = out, y = out } }, { l.blocks, { repeat_gap = snap(3 * GRID * (1 - k)) } } }, release, held("drag"))
end

local dressed = setmetatable({}, { __mode = "k" })
-- A page's dressing, made once and hidden: an ink band a grid step wide
-- down its leading side, and a veil of shade seen through blocks.
local function dressing(page)
  local d = dressed[page]
  if d then return d end
  d = { blocks = ui.SdfShape { shape = "box", anchors = { fill = true }, repeat_cell = GRID, repeat_gap = 4 * GRID } }
  d.band = ui.Sdf { z = 990, width = GRID, visible = false, anchors = { top = true, bottom = true, left = true },
    fill_color = role("accent_fill"), edge = "hard", ui.SdfShape { shape = "box", anchors = { fill = true } } }
  d.veil = ui.Sdf { z = 989, anchors = { fill = true }, visible = false, fill_color = shade, edge = "grid",
    edge_grid = GRID, d.blocks }
  ui.reparent(d.band, page)
  ui.reparent(d.veil, page)
  dressed[page] = d
  return d
end

--- A paged view between `pages.from` and `pages.to`, `o.progress` 0 to
--- 1, `o.direction` 1 bringing `to` in front and -1 taking `from` away in
--- front: the page in front wears an ink band at its leading edge while it
--- travels, and the one behind darkens through blocks that close up as it
--- is covered; both are put away once they settle.
function M.page(_, pages, o)
  local p = clamp(o.progress)
  local front, back, lift = pages.to, pages.from, 1 - p
  if (o.direction or 1) < 0 then front, back, lift = pages.from, pages.to, p end
  local parts, worn = {}, {}
  if front then
    local d = dressing(front)
    parts[#parts + 1] = { d.band, { opacity = math.ceil(lift * 2) / 2 } }
    worn[#worn + 1] = d.band
  end
  if back and back ~= front then
    local d = dressing(back)
    parts[#parts + 1] = { d.blocks, { repeat_gap = snap(4 * GRID * (1 - stepped(1 - lift, "page"))) } }
    worn[#worn + 1] = d.veil
  end
  for _, node in ipairs(worn) do node.visible = true end
  local function put_away() for _, node in ipairs(worn) do node.visible = false end end
  if not o.release then
    pose.all(parts)
    if lift == 0 then put_away() end
    return
  end
  local settled = p == 0 or p == 1
  return pose.all(parts, pose.after(o.release, function() if settled then put_away() end end), held("page"))
end

-- Where each side brings a notification in from, in px.
local FROM = { right = { 32, 0 }, left = { -32, 0 }, top = { 0, -24 }, bottom = { 0, 24 } }

--- A notification arriving from `o.from` (`"right"`, `"left"`, `"top"`,
--- `"bottom"`), `o.progress` 0 to 1: it hops in from its side on the grid
--- and shows in quarters, and its field's edge grid sharpens from four
--- times its own as it lands.
function M.notify(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local from, k = FROM[o.from or "right"] or FROM.right, stepped(p, "notify")
  local parts = { { node, { translate_x = snap(from[1] * (1 - k)), translate_y = snap(from[2] * (1 - k)),
    opacity = pose.steps(k, 4) } } }
  local h = pose.handle(target)
  local field = h and (h.field or (h.region and h.node))
  if field then parts[2] = { field, { edge_grid = pose.rest(field, "edge_grid") * (4 - 3 * k) } } end
  return pose.all(parts, o.release, held("notify"))
end

-- A dither cell's pitch, in px.
local PITCH = 4 * GRID
local masks = setmetatable({}, { __mode = "k" })
local masked = setmetatable({}, { __mode = "k" })

--- A lock giving way, `o.progress` 0 to 1 (gone): it dithers away in
--- blocks -- each cell of a grid shrinking -- as it rises a grid step at a
--- time and its last blocks blink out; put back, it wears no mask.
function M.unlock(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local k, m = stepped(p, "unlock"), masks[node]
  if not m and p > 0 then
    m = { blocks = ui.SdfShape { shape = "box", anchors = { fill = true }, repeat_cell = PITCH, repeat_gap = 0 } }
    m.mask = ui.Sdf { anchors = { fill = true }, fill_color = "#ffffff", edge = "hard", m.blocks }
    masks[node] = m
  end
  local function bare()
    if p == 0 and masked[node] then masked[node] = nil node.mask = nil end
  end
  if m and p > 0 and not masked[node] then masked[node] = true node.mask = m.mask end
  local cell = math.max(1, PITCH * (1 - k))
  local parts = { { node, { translate_y = -snap(4 * GRID * k), opacity = 1 - k } } }
  if m then parts[2] = { m.blocks, { repeat_cell = cell, repeat_gap = PITCH - cell } } end
  if not o.release then
    pose.all(parts)
    return bare()
  end
  return pose.all(parts, pose.after(o.release, bare), held("unlock"))
end

--- A workspace indicator's mark arriving at `o.to`, `o.progress` 0 to 1:
--- it hops in from two grid steps up and blinks in quarters.
function M.workspace(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local k = stepped(p, "workspace")
  return pose.all({ { node, { translate_y = -snap(2 * GRID * (1 - k)), opacity = pose.steps(0.25 + 0.75 * k, 4) } } },
    o.release, held("workspace"))
end

return M
