-- Integer pixel-art geometry primitives: full-square surfaces with crisp 1px
-- pixel outlines, accent-filled stepped corner blocks (the exact pixels cut
-- from a stepped corner, filled solid in the accent), hard pixel shadows,
-- inner top/bottom bevel spans, and 2px Bayer checkerboard dither bands.
local ui = require("morf.ui")

local M = {}

-- Row-inset profiles (pixels per row from top/bottom at each corner):
--   1 (notch):  one 2x2 pixel block per corner (switches, knobs, tabs, fader)
--   2 (medium): three 2x2 pixel blocks per corner (buttons, tiles, cards)
--   3 (large):  six 2x2 pixel blocks per corner (hero panels)
local PROFILES = {
  [1] = { 2, 2 },
  [2] = { 4, 4, 2, 2 },
  [3] = { 6, 6, 4, 4, 2, 2 },
  notch1 = { 1 },
}

local function resolve_cuts(tier, w, h)
  local raw = type(tier) == "table" and tier or (PROFILES[tier] or PROFILES[1])
  local max_rows = math.floor(math.max(0, h - 2) / 2)
  local max_inset = math.floor(math.max(0, w - 2) / 2)
  local cuts = {}
  local n = math.min(#raw, max_rows)
  for i = 1, n do
    local c = math.min(raw[i], max_inset)
    if c > 0 then cuts[#cuts + 1] = c end
  end
  return cuts
end

--- Full sharp integer rectangle path for `w` x `h`.
function M.square_d(w, h)
  w, h = math.floor(w or 0), math.floor(h or 0)
  if w < 1 or h < 1 then return "M0 0" end
  return ("M0 0H%dV%dH0Z"):format(w, h)
end

--- Exact 1px integer square border path for `w` x `h`.
function M.square_border_d(w, h)
  w, h = math.floor(w or 0), math.floor(h or 0)
  if w < 2 or h < 2 then return "M0 0" end
  return ("M0 0H%dV1H0ZM0 %dH%dV%dH0ZM0 1H1V%dH0ZM%d 1H%dV%dH%dZ"):format(
    w, h - 1, w, h, h - 1, w - 1, w, h - 1, w - 1)
end

--- Accent-filled corner pixel blocks: the exact stepped pixel blocks that
--- occupy the four corners of a `w` x `h` square for `tier`.
function M.corner_d(w, h, tier)
  w, h = math.floor(w or 0), math.floor(h or 0)
  if w < 4 or h < 4 then return "M0 0" end
  local cuts = resolve_cuts(tier, w, h)
  local n = #cuts
  if n == 0 then return "M0 0" end
  local p = {}
  local function rect(x, y, rw, rh)
    if rw > 0 and rh > 0 then p[#p + 1] = ("M%d %dh%dv%dh%dZ"):format(x, y, rw, rh, -rw) end
  end
  for i = 1, n do
    local c = cuts[i]
    rect(0, i - 1, c, 1)
    rect(w - c, i - 1, c, 1)
    rect(0, h - i, c, 1)
    rect(w - c, h - i, c, 1)
  end
  return table.concat(p)
end

--- Inner 1px top catch-light and bottom shade spans seated between the corners.
function M.bevel_top_d(w, h, tier)
  w, h = math.floor(w or 0), math.floor(h or 0)
  if w < 6 or h < 4 then return "M0 0" end
  local cuts = resolve_cuts(tier, w, h)
  local inset = cuts[1] and (cuts[1] + 1) or 1
  if 2 * inset >= w then return "M0 0" end
  return ("M%d 1h%dv1h%dZ"):format(inset, w - 2 * inset, -(w - 2 * inset))
end

function M.bevel_bottom_d(w, h, tier)
  w, h = math.floor(w or 0), math.floor(h or 0)
  if w < 6 or h < 4 then return "M0 0" end
  local cuts = resolve_cuts(tier, w, h)
  local inset = cuts[1] and (cuts[1] + 1) or 1
  if 2 * inset >= w then return "M0 0" end
  return ("M%d %dh%dv1h%dZ"):format(inset, h - 2, w - 2 * inset, -(w - 2 * inset))
end

--- Crisp 2px Bayer checkerboard dither band along the right edge of a box.
function M.dither_right_d(w, h, band, cell)
  w, h = math.floor(w or 0), math.floor(h or 0)
  cell = cell or 2
  band = math.min(band or 16, math.floor(w / 2))
  if w < 8 or h < 8 or band < cell then return "M0 0" end
  local p = {}
  local x0 = w - band
  for y = 14, h - 8 - cell, cell do
    local row = math.floor(y / cell)
    for x = x0, w - 4 - cell, cell do
      local col = math.floor((x - x0) / cell)
      local frac = (x - x0) / band
      local show = false
      if frac >= 0.5 then
        show = (row + col) % 2 == 0
      elseif frac >= 0.15 then
        show = (row % 2 == 0) and (col % 2 == 0)
      end
      if show then
        p[#p + 1] = ("M%d %dh%dv%dh%dZ"):format(x, y, cell, cell, -cell)
      end
    end
  end
  return #p > 0 and table.concat(p) or "M0 0"
end

--- Reactive `ui.Path` following its own `layout_width` x `layout_height`
--- with an exact 1:1 integer `view_box`.
function M.sized_path(props, build)
  props = props or {}
  props.anchors = props.anchors or { fill = true }
  local node = ui.Path(props)
  local function dims()
    local w = math.floor(node.layout_width or 0)
    local h = math.floor(node.layout_height or 0)
    if w < 1 and type(props.width) == "number" then w = math.floor(props.width) end
    if h < 1 and type(props.height) == "number" then h = math.floor(props.height) end
    return w, h
  end
  node.view_box = function()
    local w, h = dims()
    return { 0, 0, math.max(1, w), math.max(1, h) }
  end
  node.d = function()
    local w, h = dims()
    if w < 2 or h < 2 then return "M0 0" end
    return build(w, h)
  end
  return node
end

--- Builds a full-square pixelated surface (`ui.Item`) with optional hard
--- pixel shadow, square fill, 1px square border, inner top/bottom pixel
--- bevels, optional Bayer dither band, and accent-filled stepped corner blocks.
function M.surface(o)
  local tier = o.tier or 1
  local children = {}
  if o.shadow then
    local dx, dy = o.shadow_x or 2, o.shadow_y or 2
    children[#children + 1] = ui.Rect {
      z = 0,
      anchors = { fill = true },
      radius = 0,
      translate_x = dx,
      translate_y = dy,
      color = o.shadow,
      opacity = o.shadow_opacity,
      behavior = o.shadow_behavior,
    }
  end
  children[#children + 1] = ui.Rect {
    z = 1,
    anchors = { fill = true },
    radius = 0,
    color = o.fill,
    border_width = o.border and 1 or 0,
    border_color = o.border or "transparent",
    behavior = o.fill_behavior,
  }
  if o.dither then
    children[#children + 1] = M.sized_path({
      z = 2,
      fill_color = o.dither,
      opacity = o.dither_opacity,
      behavior = o.dither_behavior,
    }, function(w, h) return M.dither_right_d(w, h, o.dither_band or 18, 2) end)
  end
  if o.top_bevel then
    children[#children + 1] = M.sized_path({
      z = 3,
      fill_color = o.top_bevel,
      behavior = o.bevel_behavior,
    }, function(w, h) return M.bevel_top_d(w, h, tier) end)
  end
  if o.bottom_bevel then
    children[#children + 1] = M.sized_path({
      z = 3,
      fill_color = o.bottom_bevel,
      behavior = o.bevel_behavior,
    }, function(w, h) return M.bevel_bottom_d(w, h, tier) end)
  end
  if o.corners then
    children[#children + 1] = M.sized_path({
      z = 5,
      fill_color = o.corners,
      opacity = o.corners_opacity,
      behavior = o.corners_behavior,
    }, function(w, h) return M.corner_d(w, h, tier) end)
  end
  local item = {
    id = o.id,
    x = o.x,
    y = o.y,
    width = o.width,
    height = o.height,
    anchors = o.anchors or (o.width == nil and { fill = true } or nil),
    z = o.z,
    translate_x = o.translate_x,
    translate_y = o.translate_y,
    behavior = o.behavior,
  }
  for i, c in ipairs(children) do item[i] = c end
  return ui.Item(item)
end

return M
