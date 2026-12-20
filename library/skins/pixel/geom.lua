-- Integer stair-stepped pixel geometry primitives (fill polygons, 1px
-- stepped outlines, inner bevel spans, and 2px checkerboard dither bands)
-- so Pixel controls use authentic stepped pixel corners instead of smooth radii.
local ui = require("morf.ui")

local M = {}

-- Row-inset profiles (pixels trimmed from left/right at each row from the
-- top/bottom edge):
--   1 (notch):   1 chunky 2x2 pixel missing per corner (switches, knobs, fader)
--   2 (medium):  Playdate/System-7 3-step pixel round (buttons, tiles, tabs)
--   3 (large):   6-row stepped pixel round (cards, panels, popups)
local PROFILES = {
  [1] = { 2, 2 },
  [2] = { 4, 4, 2, 2 },
  [3] = { 6, 6, 4, 4, 2, 2 },
  notch1 = { 2, 2 },
}

local function resolve_cuts(tier, w, h)
  local raw = type(tier) == "table" and tier or (PROFILES[tier] or PROFILES[2])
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

--- Filled integer staircase polygon for a `w` x `h` box with stepped corners.
function M.fill_d(w, h, tier)
  w, h = math.floor(w or 0), math.floor(h or 0)
  if w < 2 or h < 2 then return "M0 0" end
  local cuts = resolve_cuts(tier, w, h)
  local n = #cuts
  if n == 0 then return ("M0 0H%dV%dH0Z"):format(w, h) end
  local p = {}
  -- Top edge and top-right staircase.
  p[#p + 1] = ("M%d 0H%d"):format(cuts[1], w - cuts[1])
  for i = 1, n do
    local next_c = i < n and cuts[i + 1] or 0
    p[#p + 1] = ("V%dH%d"):format(i, w - next_c)
  end
  -- Right edge and bottom-right staircase.
  p[#p + 1] = ("V%d"):format(h - n)
  for i = n, 1, -1 do
    p[#p + 1] = ("H%dV%d"):format(w - cuts[i], h - i + 1)
  end
  -- Bottom edge and bottom-left staircase.
  p[#p + 1] = ("H%d"):format(cuts[1])
  for i = 1, n do
    local next_c = i < n and cuts[i + 1] or 0
    p[#p + 1] = ("V%dH%d"):format(h - i, next_c)
  end
  -- Left edge and top-left staircase.
  p[#p + 1] = ("V%d"):format(n)
  for i = n, 1, -1 do
    p[#p + 1] = ("H%dV%d"):format(cuts[i], i - 1)
  end
  p[#p + 1] = "Z"
  return table.concat(p)
end

--- Exact 1px-thick pixel-art staircase outline hugging `M.fill_d(w, h, tier)`.
function M.border_d(w, h, tier)
  w, h = math.floor(w or 0), math.floor(h or 0)
  if w < 3 or h < 3 then return "M0 0" end
  local cuts = resolve_cuts(tier, w, h)
  local n = #cuts
  if n == 0 then
    return ("M0 0H%dV1H0ZM0 %dH%dV%dH0ZM0 1H1V%dH0ZM%d 1H%dV%dH%dZ"):format(
      w, h - 1, w, h, h - 1, w - 1, w, h - 1, w - 1)
  end
  local p = {}
  local function rect(x, y, rw, rh)
    if rw > 0 and rh > 0 then p[#p + 1] = ("M%d %dh%dv%dh%dZ"):format(x, y, rw, rh, -rw) end
  end
  -- Top and bottom horizontal straight bars.
  rect(cuts[1], 0, w - 2 * cuts[1], 1)
  rect(cuts[1], h - 1, w - 2 * cuts[1], 1)
  -- Left and right vertical straight bars.
  rect(0, n, 1, h - 2 * n)
  rect(w - 1, n, 1, h - 2 * n)
  -- Four 4-connected staircase corners hugging `fill_d` cleanly at every 2px step.
  for i = 1, n do
    local cur = cuts[i]
    local next_c = i < n and cuts[i + 1] or 0
    if i > 1 then
      rect(cur, i - 1, 1, 1)
      rect(w - cur - 1, i - 1, 1, 1)
      rect(cur, h - i, 1, 1)
      rect(w - cur - 1, h - i, 1, 1)
    end
    if next_c < cur then
      local span = cur - next_c + 1
      rect(next_c, i, span, 1)
      rect(w - cur - 1, i, span, 1)
      rect(next_c, h - i - 1, span, 1)
      rect(w - cur - 1, h - i - 1, span, 1)
    end
  end
  return table.concat(p)
end

--- Inner 1px top catch-light and 1px bottom shade paths inset inside the
--- stepped pixel border.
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

--- Crisp 2px Bayer checkerboard dither band along the right edge of a box
--- (e.g. subtle retro texture on active tiles or cards).
function M.dither_right_d(w, h, band, cell)
  w, h = math.floor(w or 0), math.floor(h or 0)
  cell = cell or 2
  band = math.min(band or 16, math.floor(w / 2))
  if w < 8 or h < 8 or band < cell then return "M0 0" end
  local p = {}
  local x0 = w - band
  for y = 14, h - 6 - cell, cell do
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

--- Builds a reactive `ui.Path` following its own `layout_width` x `layout_height`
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

--- Builds a complete pixelated surface (`ui.Item`) with optional hard offset
--- pixel shadow, stepped pixel fill, crisp 1px stepped outline, and subtle
--- 1px inner top/bottom pixel bevels.
function M.surface(o)
  local tier = o.tier or 2
  local children = {}
  if o.shadow then
    local dx, dy = o.shadow_x or 2, o.shadow_y or 2
    children[#children + 1] = M.sized_path({
      z = 0,
      anchors = { fill = true },
      translate_x = dx,
      translate_y = dy,
      fill_color = o.shadow,
      opacity = o.shadow_opacity,
      behavior = o.shadow_behavior,
    }, function(w, h) return M.fill_d(w, h, tier) end)
  end
  children[#children + 1] = M.sized_path({
    z = 1,
    fill_color = o.fill,
    behavior = o.fill_behavior,
  }, function(w, h) return M.fill_d(w, h, tier) end)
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
  if o.border then
    children[#children + 1] = M.sized_path({
      z = 4,
      fill_color = o.border,
      behavior = o.border_behavior,
    }, function(w, h) return M.border_d(w, h, tier) end)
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
