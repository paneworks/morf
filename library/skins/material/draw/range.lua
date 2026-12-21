-- The material skin's scale, Material 3 Expressive's slider: a thick track
-- split by a gap either side of an upright bar for a handle -- the primary
-- up to it, the primary container past it with a dot at its end -- that
-- narrows while held and follows the hand at once; marks are dots on the
-- track. A range slider two such bars on one track, the primary between
-- them; a rating stars in the rounded symbols, filled in the primary.
-- Spin buttons and scroll bars are the base skin's.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local X = theme.extra or {}
  local SC = X.scale or {}
  local has = require("lib.kit.archetypes.press").has
  local parent = S.Range
  local spatial, effects = theme.motion.spring, theme.motion.effects or theme.motion.spring
  local TR, GAP = SC.track or 16, 6
  local function clamp01(v) v = tonumber(v) or 0 return v < 0 and 0 or (v > 1 and 1 or v) end
  local function num(v, d) v = get(v) return type(v) == "number" and v or d end

  -- The colours: the primary and its container, white on an osd scale.
  local function active(osd) return function() return osd and morf.color("#ffffff") or P().accent_fill end end
  local function rest(osd)
    return function() local p = P() return osd and morf.color("#ffffff"):alpha(0.3) or p.accent_soft end
  end

  --- A part of the track from `a()` to `b()` along it (`along` "x" or
  --- "y"), `TR` thick across at `across()`, its ends at `ends` (the
  --- radius at `a` and at `b`).
  local function part(along, a, b, across, ends, fill, visible)
    local horizontal = along == "x"
    local function length() return math.max(0, b() - a()) end
    local r1, r2 = ends[1], ends[2]
    return draw.surface { size = "full", visible = visible,
      x = horizontal and a or function() return across() - TR / 2 end,
      y = horizontal and function() return across() - TR / 2 end or a,
      width = horizontal and length or TR, height = horizontal and TR or length,
      radius = horizontal and { r1, r2, r2, r1 } or { r1, r1, r2, r2 }, fill = fill, fill_motion = effects }
  end

  --- GtkScale: `orientation`, `digits` (the reading after it), `marks`,
  --- `has_origin` (false: no primary part), `icon` before it; `osd` white.
  local function scale(t, spec)
    local osd = has(spec, "osd")
    local vertical = spec.orientation == "vertical"
    local thumb = SC.thumb or { 4, 44 }
    local K = thumb[1] + 2 * GAP
    local origin = spec.has_origin ~= false
    local function hw() return t.down and math.max(2, thumb[1] / 2) or thumb[1] end
    local left = vertical and 0 or ((spec.icon and 28 or 0) + (osd and 14 or 0))
    local right = vertical and 0 or ((spec.digits and 44 or 0) + (osd and 14 or 0))
    local function W() return num(spec.width, vertical and 44 or 200) end
    local function Hh() return num(spec.height, vertical and 160 or 44) end
    local span = vertical and Hh or W
    local function travel() return math.max(1, span() - left - right - K) end
    local x0 = left + K / 2
    local function at() return x0 + travel() * clamp01(t.visual_position) end
    local function across() return math.floor((vertical and W() or Hh()) / 2) end
    local function first() return left end
    local function last() return x0 + travel() + K / 2 end
    local function near() return at() - hw() / 2 - GAP end
    local function far() return at() + hw() / 2 + GAP end
    local inner = 2
    local along = vertical and "y" or "x"
    -- Upright, the primary runs up from the foot.
    local before = part(along, first, near, across, { TR / 2, inner },
      (origin and not vertical) and active(osd) or rest(osd), function() return near() - first() > 1 end)
    local after = part(along, far, last, across, { inner, TR / 2 },
      (origin and vertical) and active(osd) or rest(osd), function() return last() - far() > 1 end)
    local lead, tail = before, after
    if vertical then lead, tail = after, before end
    local stop = draw.surface { width = 4, height = 4, size = "full", z = 1, fill = active(osd),
      x = vertical and function() return across() - 2 end or function() return last() - TR / 2 - 2 end,
      y = vertical and function() return first() + TR / 2 - 2 end or function() return across() - 2 end,
      visible = function() if vertical then return near() - first() > TR end return last() - far() > TR end }
    local tall = math.min(thumb[2], vertical and W() or Hh())
    -- The handle: the grip centred on a line at the value, which a hand
    -- holds directly and the spatial spring carries otherwise.
    local grip = draw.surface { id = spec.id and spec.id .. "-handle", size = "full", t = t,
      anchors = vertical and { vertical_center = true } or { horizontal_center = true },
      width = vertical and tall or hw, height = vertical and hw or tall,
      behavior = vertical and { height = spatial } or { width = spatial },
      fill = active(osd), states = { hover = function() return fade(P().accent_ink, 0.12) end }, motion = effects }
    local handle = ui.Item { id = spec.id and spec.id .. "-grip", z = 2, grip,
      width = vertical and tall or thumb[1], height = vertical and thumb[1] or tall,
      [vertical and "x" or "y"] = function() return across() - tall / 2 end }
    local function line() return at() - thumb[1] / 2 end
    ui.claims(handle, { motion = spatial,
      hand = { when = function() return t.dragging == true end, motion = { duration = 0 }, set = { [along] = line } },
      free = { set = { [along] = line } } })
    local slots = {
      track = vertical and ui.Item { x = 0, y = x0, width = W, height = travel }
        or ui.Item { x = x0, y = 0, width = travel, height = Hh },
      background = ui.Item { width = W, height = Hh,
        osd and draw.surface { anchors = { fill = true }, size = "full",
          fill = function() return morf.color("#000000"):alpha(0.65) end } or nil,
        tail, stop },
      fill = ui.Item { id = spec.id and spec.id .. "-level", width = W, height = Hh, lead },
      handle = handle,
      second_handle = draw.ring(t, 2, "small"),
    }
    if spec.marks and not vertical then
      local from, to = num(spec.from, 0), num(spec.to, 1)
      local dots = ui.Item { z = 1 }
      for _, m in ipairs(get(spec.marks) or {}) do
        local value = type(m) == "table" and m.value or m
        local where = clamp01((value - from) / math.max(1e-9, to - from))
        local function x() return x0 + travel() * (t.mirrored and 1 - where or where) end
        ui.reparent(draw.surface { width = 4, height = 4, size = "full",
          x = function() return x() - 2 end, y = function() return across() - 2 end,
          visible = function() return math.abs(x() - at()) > hw() / 2 + GAP end,
          fill = function()
            local p = P()
            return clamp01(t.position) >= where and fade(p.accent_ink, 0.7) or fade(p.accent_soft_ink, 0.6)
          end }, dots)
        if type(m) == "table" and m.label then
          ui.reparent(draw.text { width = 60, horizontal_alignment = "center", text = m.label,
            x = function() return x() - 30 end, y = function() return across() + TR / 2 + 6 end,
            font_size = theme.size.small, color = function() return P().ink_dim end }, dots)
        end
      end
      slots.ticks = dots
    end
    if spec.icon then
      slots.content = draw.icon(spec.icon, 20, function() return osd and morf.color("#ffffff") or P().ink_dim end,
        { x = osd and 14 or 2, anchors = { vertical_center = true } })
    end
    if spec.digits and not vertical then
      local digits = spec.digits
      slots.value_label = draw.text { id = spec.id and spec.id .. "-value", x = function() return W() - right + 4 end,
        width = 40, horizontal_alignment = "right", vertical_alignment = "center",
        y = function() return across() - 10 end, height = 20, font_weight = 500,
        text = function()
          if type(spec.format) == "function" then return spec.format(t.value or 0) end
          return ("%." .. digits .. "f"):format(t.value or 0)
        end,
        font_size = theme.size.small, color = function() return osd and morf.color("#ffffff") or P().ink_dim end }
    end
    return slots
  end

  --- A range slider: two upright bars on one thick track, the primary
  --- between them and its container either side, a gap round each bar; a
  --- held bar narrows to half and is the hand's at once, the other staying
  --- put. Ids `<id>-low`, `<id>-high`; the keyboard's ring in `ticks`.
  function S.range_slider(t, spec)
    local thumb = SC.thumb or { 4, 44 }
    local HW, inner = thumb[1], 2
    local function W() return num(spec.width, 240) end
    local function Hh() return num(spec.height, 44) end
    local function span() return math.max(1, W() - HW) end
    local function across() return math.floor(Hh() / 2) end
    local function tall() return math.min(thumb[2], Hh()) end
    local function at(v) return HW / 2 + span() * clamp01(v) end
    local function low() return at(t.first_visual_position) end
    local function high() return at(t.second_visual_position) end
    local function held(i) return t.dragging == true and t.active_handle == i end
    local function half(i) return held(i) and HW / 4 or HW / 2 end
    local function near() return low() - half(1) - GAP end
    local function far() return high() + half(2) + GAP end
    local function from() return low() + half(1) + GAP end
    local function to() return high() - half(2) - GAP end
    local function bar(i, place)
      local grip = draw.surface { id = spec.id and spec.id .. (i == 1 and "-low" or "-high"), size = "full",
        y = function() return across() - tall() / 2 end, width = HW, height = tall, fill = active(false),
        scale_x = function() return held(i) and 0.5 or 1 end, behavior = { scale_x = effects } }
      local function line() return place() - HW / 2 end
      ui.claims(grip, { motion = spatial,
        hand = { when = function() return held(i) end, motion = { duration = 0 }, set = { x = line } },
        free = { set = { x = line } } })
      return grip
    end
    -- The travel a pointer maps onto, less the archetype's own handle size.
    local handle = num(spec.handle_size, 0)
    return {
      track = ui.Item { x = (HW - handle) / 2, width = function() return span() + handle end, height = Hh },
      background = ui.Item { width = W, height = Hh,
        part("x", function() return 0 end, near, across, { TR / 2, inner }, rest(false),
          function() return near() > 1 end),
        part("x", far, W, across, { inner, TR / 2 }, rest(false), function() return W() - far() > 1 end) },
      fill = part("x", from, to, across, { inner, inner }, active(false), function() return to() - from() > 1 end),
      handle = bar(1, low),
      second_handle = bar(2, high),
      ticks = draw.ring(t, 2, "small"),
    }
  end

  --- A rating: its stars (`spec.max`, else its `to`, else 5) in the
  --- rounded symbols, filled in the primary (or the colour `spec.tone`
  --- names) up to the one under the pointer (`spec.preview()`) or the
  --- value, outlined in the dim ink past it, a lit star a touch larger on
  --- the spatial spring; the keyboard's ring round them. A press maps onto
  --- the star under it.
  function S.rating(t, spec)
    local n = math.max(1, math.floor(num(spec.max, num(spec.to, 5))))
    local size, gap = num(spec.size, math.max(12, num(spec.height, 28) - 4)), num(spec.gap, 4)
    local pitch = size + 4 + gap
    local function shown()
      local over = spec.preview and spec.preview() or 0
      if over > 0 then return over end
      return math.floor((tonumber(t.value) or 0) + 0.5)
    end
    local row = ui.Row { gap = gap, align = "center", anchors = { fill = true } }
    for i = 1, n do
      local function lit() return i <= shown() end
      ui.reparent(ui.Item { width = size + 4, height = size + 4,
        draw.icon(function() return lit() and (spec.filled_icon or "star") or (spec.empty_icon or "star") end, size,
          function()
            local p = P()
            if lit() then return spec.tone and p[spec.tone] or p.accent_fill end
            return p.ink_dim
          end, { anchors = { center_in = true }, fill = lit,
            scale = function() return lit() and 1 or 0.9 end, behavior = { scale = spatial } }) }, row)
    end
    return {
      track = ui.Item { x = -pitch / 2, width = n * pitch, height = size + 4 },
      background = draw.ring(t, spec.ring_radius or 6),
      content = row,
    }
  end

  function S.Range(t, spec, node, send)
    if spec.widget == "spin_button" or spec.widget == "scrollbar" then return parent(t, spec, node, send) end
    return scale(t, spec)
  end
end
