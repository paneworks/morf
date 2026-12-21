-- The tsugumori skin's own ranges, halo's Tsugumori on fields: a range
-- slider a chamfered trough recessed in the panel, the primary hatched
-- between two chamfered blocks grooved twice that hop to their value in
-- held steps and are the hand's at once while held, never squashed; a
-- rating a row of chamfered pips, lit in the primary up to the one under
-- the pointer or the value. Scales are the base skin's on the skin's
-- scale tokens.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local SC = (theme.extra or {}).scale or {}
  local BW, BH = 10, 20
  local function clamp01(v) v = tonumber(v) or 0 return v < 0 and 0 or (v > 1 and 1 or v) end
  local function num(v, d) v = get(v) return type(v) == "number" and v or d end
  local function eased(steps)
    if theme.reduced then return { duration = 0 } end
    return { duration = theme.duration.small, easing = fx.stepped(steps or 2) }
  end

  --- A chamfered block in the primary, grooved twice, glowing while
  --- `lit()`.
  local function block(id, lit)
    return ui.Item { id = id, width = BW, height = BH,
      ui.Sdf(draw.edged { anchors = { fill = true }, fill_color = function() return P().accent_fill end,
        glow_color = function() return fade(P().accent_fill, lit() and 0.6 or 0) end, glow_radius = 6,
        draw.box({ anchors = { fill = true } }, "small"),
        ui.SdfShape { shape = "box", operation = "subtract", x = 3, y = 6, width = 1, height = BH - 12 },
        ui.SdfShape { shape = "box", operation = "subtract", x = BW - 4, y = 6, width = 1, height = BH - 12 } }) }
  end

  --- A range slider: the trough `SC.track` deep (8), the level hatched
  --- between the blocks; the block last held glows while it is dragged or
  --- the keyboard is on it. Ids `<id>-low`, `<id>-high`; the keyboard's
  --- ring in `ticks`.
  function S.range_slider(t, spec)
    local TR = SC.track or 8
    local function W() return num(spec.width, 240) end
    local function Hh() return num(spec.height, 36) end
    local function travel() return math.max(1, W() - BW) end
    local function at(v) return BW / 2 + travel() * clamp01(v) end
    local function low() return at(t.first_visual_position) end
    local function high() return at(t.second_visual_position) end
    local function across() return math.floor(Hh() / 2) end
    local function top() return across() - TR / 2 end
    local function span() return math.max(0, high() - low()) end
    local function bar(i, place)
      local node = block(spec.id and spec.id .. (i == 1 and "-low" or "-high"),
        function() return t.active_handle == i and (t.dragging == true or t.visual_focus == true) end)
      node.y = function() return across() - BH / 2 end
      local function x() return math.floor(place() - BW / 2 + 0.5) end
      ui.claims(node, { motion = eased(3),
        hand = { when = function() return t.dragging == true and t.active_handle == i end, motion = { duration = 0 },
          set = { x = x } },
        free = { set = { x = x } } })
      return node
    end
    -- The travel a pointer maps onto, less the archetype's own handle size.
    local handle = num(spec.handle_size, 0)
    return {
      track = ui.Item { x = (BW - handle) / 2, width = function() return travel() + handle end, height = Hh },
      background = draw.surface { y = top, width = W, height = TR, size = "small",
        fill = function() return P().surface_side end,
        border = { width = 1, color = function() return P().line_strong end },
        depth = { "inner", color = function()
          local p = P()
          return morf.color("#000000"):alpha(p.strong and 0 or (p.dark and 0.36 or 0.14))
        end } },
      fill = ui.Item { clip = true, x = low, y = function() return top() + 1 end, width = span, height = TR - 2,
        draw.surface { anchors = { fill = true }, size = "none", fill = function() return fade(P().accent_fill, 0.25) end },
        ui.Path { width = span, height = TR - 2, fill_color = "transparent", stroke_width = 2, stroke_cap = "butt",
          view_box = function() return { 0, 0, math.max(1, span()), TR - 2 } end,
          stroke_color = function() return P().accent_fill end,
          d = function() return morf.geometry.hatch(math.max(1, span()), TR - 2, SC.hatch or 5) end } },
      handle = bar(1, low),
      second_handle = bar(2, high),
      ticks = draw.ring(t, 0, "small"),
    }
  end

  --- A rating: `spec.max` pips (else its `to`, else 5), each a chamfered
  --- plate holding a star, the primary up to the one under the pointer
  --- (`spec.preview()`) or the value, snapping on; the keyboard's ring
  --- round them. A press maps onto the pip under it.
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
      ui.reparent(draw.surface { width = size + 4, height = size + 4, size = "small", fill_motion = eased(1),
        fill = function()
          local p = P()
          if lit() then return spec.tone and p[spec.tone] or p.accent_fill end
          return p.surface_side
        end,
        border = { width = 1, color = function() local p = P() return lit() and p.accent_fill or p.line_strong end },
        draw.icon(spec.filled_icon or "star", math.floor(size * 0.7),
          function() local p = P() return lit() and p.accent_ink or p.ink_dim end, { anchors = { center_in = true } }) },
        row)
    end
    return {
      track = ui.Item { x = -pitch / 2, width = n * pitch, height = size + 4 },
      background = draw.ring(t, 0, "small"),
      content = row,
    }
  end
end
