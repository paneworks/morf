-- The tsugumori skin's field verbs (lib.kit.motion), every pose held in
-- the tokens' steps: something held wears four brackets of the primary
-- that close in on it; the page in front carries a lit edge while the one
-- behind dims under scanlines; a notification steps in from its side as
-- brackets lock onto it; a lock is cut away by three bands of the primary;
-- a workspace's mark reads in as short brackets meet on it.
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")
local pose = require("skins.base.motion.pose")

local M = {}

local ms, stepped, OUTWARD = fx.ms, fx.stepped, fx.OUTWARD
local clamp = pose.clamp
local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function held() return { duration = ms("duration_normal"), easing = stepped() } end
-- `p` held to the tokens' steps.
local function step(p) return pose.steps(p, ms("steps")) end

local marks = setmetatable({}, { __mode = "k" })
-- Four brackets of the primary round `node`, `leg` px a leg (6), made
-- once and hidden.
local function brackets(node, leg)
  local b = marks[node]
  if b then return b end
  b = fx.brackets { leg = leg or 6, weight = 1.5, ink = role("accent_fill"), gap = 2, reach = 12, z = 60, visible = false }
  ui.reparent(b.node, node)
  marks[node] = b
  return b
end

-- `parts` and each corner of brackets `b` posed `by` px out from its rest.
local function spread(parts, b, by)
  for i, corner in ipairs(b.corners) do
    parts[#parts + 1] = { corner, { translate_x = OUTWARD[i][1] * by, translate_y = OUTWARD[i][2] * by } }
  end
  return parts
end

-- Brackets `b` shown now, put away once a pose ending at `p` lands
-- where they go (`gone`): after `release`, or at once without one.
local function shown_until(b, p, gone, release)
  b.node.visible = true
  if not release then
    if p == gone then b.node.visible = false end
    return nil
  end
  return pose.after(release, function() if p == gone then b.node.visible = false end end)
end

--- Something held, `o.progress` lifted (0 at rest, 1 held): it follows
--- `o.x`, `o.y`, and four brackets close in on it from 10 px out as it
--- is lifted and leave as it is set down.
function M.drag(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local b = brackets(node)
  local release = shown_until(b, p, 0, o.release)
  return pose.all(spread({ { node, { translate_x = o.x, translate_y = o.y } } }, b, 10 * (1 - step(p))), release,
    held())
end

local dressed = setmetatable({}, { __mode = "k" })
-- A page's dressing, made once and hidden: a lit edge of the primary down
-- its leading side and a veil of scanlines over it.
local function dressing(page)
  local d = dressed[page]
  if d then return d end
  d = {
    edge = ui.Sdf(fx.edged { z = 990, width = 2, visible = false, opacity = 0,
      anchors = { top = true, bottom = true, left = true }, fill_color = role("accent_fill"),
      glow_color = role("accent_fill", 0.7), glow_radius = 8, ui.SdfShape { shape = "box", anchors = { fill = true } } }),
    veil = ui.Sdf(fx.edged { z = 989, anchors = { fill = true }, visible = false, opacity = 0, fill_color = role("scrim"),
      ui.SdfShape { shape = "box", anchors = { fill = true }, scanline_period = 3, scanline_strength = 0.7 } }),
  }
  ui.reparent(d.edge, page)
  ui.reparent(d.veil, page)
  dressed[page] = d
  return d
end

--- A paged view between `pages.from` and `pages.to`, `o.progress` 0 to
--- 1, `o.direction` 1 bringing `to` in front and -1 taking `from` away in
--- front: the page in front wears a lit edge while it travels and the one
--- behind dims under scanlines as it is covered, both in held steps and
--- put away once they settle.
function M.page(_, pages, o)
  local p = clamp(o.progress)
  local front, back, lift = pages.to, pages.from, 1 - p
  if (o.direction or 1) < 0 then front, back, lift = pages.from, pages.to, p end
  local parts, worn = {}, {}
  if front then
    local d = dressing(front)
    parts[#parts + 1] = { d.edge, { opacity = step(lift) } }
    worn[#worn + 1] = d.edge
  end
  if back and back ~= front then
    local d = dressing(back)
    parts[#parts + 1] = { d.veil, { opacity = 0.6 * step(1 - lift) } }
    worn[#worn + 1] = d.veil
  end
  for _, node in ipairs(worn) do node.visible = true end
  local function put_away() for _, node in ipairs(worn) do node.visible, node.opacity = false, 0 end end
  if not o.release then
    pose.all(parts)
    if lift == 0 then put_away() end
    return
  end
  local settled = p == 0 or p == 1
  return pose.all(parts, pose.after(o.release, function() if settled then put_away() end end), held())
end

-- Where each side brings a notification in from.
local FROM = { right = { 24, 0 }, left = { -24, 0 }, top = { 0, -16 }, bottom = { 0, 16 } }

--- A notification arriving from `o.from` (`"right"`, `"left"`, `"top"`,
--- `"bottom"`), `o.progress` 0 to 1: it steps in from its side and reads
--- in a step at a time while four brackets lock onto it from 12 px out,
--- put away once it rests.
function M.notify(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local from, q = FROM[o.from or "right"] or FROM.right, step(p)
  local b = brackets(node)
  local release = shown_until(b, p, 1, o.release)
  return pose.all(spread({ { node, { translate_x = from[1] * (1 - q), translate_y = from[2] * (1 - q), opacity = q } } },
    b, 12 * (1 - q)), release, held())
end

local cut = setmetatable({}, { __mode = "k" })
-- Three bands of the primary across `node`, one field, none wide yet.
local function bands(node)
  local made = cut[node]
  if made then return made end
  local field = { z = 990, anchors = { fill = true }, fill_color = role("accent_fill") }
  made = {}
  for k = 0, 2 do
    made[k + 1] = ui.SdfShape { shape = "box", x = 0, width = 0,
      y = function() return math.floor((node.layout_height or 0) * k / 3) end,
      height = function() return math.ceil((node.layout_height or 0) / 3) end }
    field[#field + 1] = made[k + 1]
  end
  ui.reparent(ui.Sdf(fx.edged(field)), node)
  cut[node] = made
  return made
end

--- A lock giving way, `o.progress` 0 to 1 (gone): three bands of the
--- primary cut across it a step apart, and it rises and reads out behind
--- them, in held steps; put back, the bands are gone.
function M.unlock(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local q, apart = step(p), math.floor(ms("duration_short") / 4)
  local parts = { { node, { opacity = 1 - q, translate_y = -8 * q }, delay = 2 * apart } }
  for k, band in ipairs(bands(node)) do
    parts[#parts + 1] = { band, { width = (node.layout_width or 0) * q }, delay = (k - 1) * apart }
  end
  return pose.all(parts, o.release, held())
end

--- A workspace indicator's mark arriving at `o.to`, `o.progress` 0 to 1:
--- it reads in a step at a time as four short brackets meet on it from
--- 8 px out, put away once it rests.
function M.workspace(_, target, o)
  local node, p = pose.node(target), clamp(o.progress)
  if not node then return end
  local q, b = step(p), brackets(node, 4)
  local release = shown_until(b, p, 1, o.release)
  return pose.all(spread({ { node, { opacity = 0.4 + 0.6 * q } } }, b, 8 * (1 - q)), release, held())
end

return M
