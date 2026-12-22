-- A Collection's state drawings over its rows, shared by the skins: the
-- busy bar along the top while a lazy tree node's children load; until a
-- paged list's first rows come, placeholder rows; for rows that carry a
-- `section`, a pinned heading naming the current row's; a bar at the foot
-- counting the rows chosen while more than one is; the focus ring round the
-- view while it holds the keyboard with no row current. Surfaces all, cut
-- and edged as the skin's tokens say; `o.mark(h)` adds a skin's mark at
-- the start of a heading or bar `h` tall, `o.upper` sets their words in
-- capitals.
local morf = require("morf")
local ui = require("morf.ui")

return function(theme, draw, o)
  o = o or {}
  local P, SZ, get, fade = theme.P, theme.size, draw.get, draw.fade
  local function dim() local p = P() return p.dim_fg or fade(p.window_fg, 0.55) end
  local function line() return fade(P().window_fg, 0.12) end
  local function words(s) return o.upper and s:upper() or s end
  --- A bar `h` tall along `edge` ("top" or "bottom") reading `text()`
  --- while it gives words.
  local function strip(edge, h, text, z)
    local away = edge == "top" and "bottom" or "top"
    return draw.surface { anchors = { left = true, right = true, [edge] = true }, height = h, z = z, size = "none",
      fill = function() return P().window_bg end, visible = function() return text() ~= nil end,
      draw.flat { anchors = { left = true, right = true, [away] = true }, height = (theme.shape or {}).stroke and theme.shape.stroke.width or 1, color = line },
      draw.text { anchors = { left = true, right = true, vertical_center = true, left_margin = 12, right_margin = 12 },
        text = function() return words(text() or "") end, font_size = SZ.small, font_weight = 700, color = dim,
        elide = "right" },
      o.mark and o.mark(h) or nil }
  end
  local M = {}

  function M.loading(_, spec)
    if not spec.load_children then return nil end
    local function on()
      local rows = type(spec.tree_rows) == "function" and spec.tree_rows() or {}
      for _, row in ipairs(rows) do if tostring(row.key):match("::loading$") then return true end end
      return false
    end
    local lane = ui.Item { anchors = { left = true, right = true, top = true }, height = 3, z = 20, clip = true,
      visible = false }
    local tracks, running
    morf.effect("kit.base.collection.loading." .. tostring(lane), function()
      local shown = on()
      lane.visible = shown
      if shown and not tracks then
        local bar
        bar, tracks = draw.motion.busy_bar(math.max(1, get(spec.width) or 300), 3, function() return P().accent_bg end)
        ui.reparent(bar, lane)
      end
      if shown and not running and not theme.reduced then
        running = morf.animation.play { loops = "forever", { parallel = tracks } }
      elseif not shown and running then
        running:stop()
        running = nil
      end
    end, { owner = lane })
    return lane
  end

  function M.placeholder_row(t, spec)
    if not spec.on_end_reached or spec.delegate then return nil end
    local RH = spec.row_height or 36
    local function bar(x, y, w, h) return draw.surface { x = x, y = y, width = w, height = h, size = "small", fill = line } end
    local node = ui.Item { anchors = { fill = true }, z = 3, visible = function() return (t.count or 0) == 0 end }
    for i = 1, 3 do
      local share = ({ 0.55, 0.4, 0.7 })[i]
      ui.reparent(ui.Item { y = (i - 1) * RH, height = RH, anchors = { left = true, right = true },
        bar(12, RH / 2 - 8, 16, 16),
        bar(40, RH / 2 - 5, function() return math.max(24, ((t.width or 0) - 52) * share) end, 10) }, node)
    end
    return node
  end

  function M.section_header(t, spec)
    local rows = spec.rows
    if rows == nil then return nil end
    return strip("top", o.section_height or 28, function()
      local i = tonumber(t.current) or 0
      local n = type(rows) == "table" and #rows or rows:len()
      if i < 1 or i > n then return nil end
      local row = type(rows) == "table" and rows[i] or rows:get(i)
      return type(row) == "table" and row.section ~= nil and tostring(row.section) or nil
    end, 10)
  end

  function M.footer(t)
    return strip("bottom", o.footer_height or 32, function()
      local n = 0
      for _ in tostring(t.selected or ""):gmatch("[^,]+") do n = n + 1 end
      return n > 1 and ("%d selected"):format(n) or nil
    end, 10)
  end

  function M.content(t)
    return draw.surface { anchors = { fill = true }, z = 50, size = "small",
      border = { width = (theme.shape or {}).focus_ring_width or 2, color = function() return P().focus end },
      visible = function() return t.visual_focus == true and (tonumber(t.current) or 0) < 1 end }
  end

  return M
end
