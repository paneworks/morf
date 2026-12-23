-- The default kit's looks for what a composite adds over its parts: a
-- boxed-list row's press (lib.kit.composites.rows: a wash under the
-- pointer and the keyboard's ring, the row's own content over it); a
-- range slider's two knobs on one track, a rating's stars and an
-- accordion's section headers, which every skin draws by name; and the
-- kit's other composites, which draw themselves over their archetype and
-- take only the keyboard's ring from the skin.
local ui = require("morf.ui")
local native = require("morf.kit.native")

-- Slots that are builders, not nodes.
local BUILDERS = { item = true, place = true, container = true }

return function(S, theme, draw)
  local fade, get = draw.fade, draw.get
  local P = theme.P
  local SH = theme.shape or {}
  local function pill() return ({ cut = "small", square = "none" })[SH.pill] or "full" end
  local function clamp01(v) v = tonumber(v) or 0 return v < 0 and 0 or (v > 1 and 1 or v) end
  local function num(v, d) v = get(v) return type(v) == "number" and v or d end

  --- An activatable row: no ground until the pointer, then the wash; in a
  --- list that draws the hover for all its rows (`spec.listed()`), only
  --- the press's deeper shade over it.
  function S.action_row(t, spec)
    local listed = spec and spec.listed or function() return false end
    return {
      background = draw.surface { anchors = { fill = true }, size = "none", t = t,
        states = { hover = draw.wash("hover"), press = function()
          local p = P()
          return fade(p.window_fg, listed() and math.max(0, p.wash.active - p.wash.hover) or p.wash.active)
        end },
        on = { hover = function() return t.hovered == true and not listed() end } },
      indicator = draw.ring(t, nil, "none"),
    }
  end

  --- A range slider: two round knobs on one pill track, the accent between
  --- them; the knob last held is edged in the accent while dragged and in
  --- the focus tone while the keyboard is on it. Ids `<id>-low`,
  --- `<id>-high`.
  function S.range_slider(t, spec)
    local K, TR = 20, 4
    local function H() return num(spec.height, 36) end
    local function travel() return math.max(1, num(spec.width, 320) - K) end
    local function at(v) return travel() * clamp01(v) end
    local function low() return at(t.first_visual_position) end
    local function high() return at(t.second_visual_position) end
    local function y() return (H() - TR) / 2 end
    local function knob(index, place)
      local function active() return t.active_handle == index end
      return draw.surface { id = spec.id and spec.id .. (index == 1 and "-low" or "-high"),
        x = place, y = function() return (H() - K) / 2 end, width = K, height = K, size = pill(), depth = "shadow",
        fill = function() return P().knob end,
        border = { width = function() return active() and (t.dragging or t.visual_focus) and 2 or 1 end,
          color = function()
            local p = P()
            if active() and t.visual_focus then return p.focus end
            if active() and t.dragging then return p.accent_bg end
            return fade(p.window_fg, p.dark and 0.3 or 0.22)
          end } }
    end
    -- The travel a pointer maps onto, less the archetype's own handle size.
    local handle = num(spec.handle_size, 0)
    return {
      track = ui.Item { x = (K - handle) / 2, width = function() return travel() + handle end, height = H },
      background = draw.surface { x = K / 2, y = y, width = travel, height = TR, size = pill(),
        fill = function() return P().track end },
      fill = draw.surface { x = function() return K / 2 + math.min(low(), high()) end, y = y, height = TR,
        width = function() return math.abs(high() - low()) end, size = pill(),
        fill = function() return P().accent_bg end },
      handle = knob(1, low),
      second_handle = knob(2, high),
    }
  end

  --- A rating: `spec.max` stars (else its `to`, else 5) `spec.size`
  --- across (else its height less 4) and `spec.gap` apart (4), lit up to
  --- the one the pointer is over (`spec.preview()`, 0 for none) or else to
  --- the value, in the colour `spec.tone` names (the warning's); the
  --- keyboard's ring round them. A press maps onto the star under it.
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
        draw.icon(function() return lit() and (spec.filled_icon or "star") or (spec.empty_icon or "star_border") end,
          size, function()
            local p = P()
            if lit() then return p[spec.tone or "warning_bg"] or p.warning_bg end
            return fade(p.window_fg, p.dark and 0.32 or 0.28)
          end, { anchors = { center_in = true }, fill = lit }) }, row)
    end
    return {
      track = ui.Item { x = -pitch / 2, width = n * pitch, height = size + 4 },
      background = draw.ring(t, spec.ring_radius or 6),
      content = row,
    }
  end

  --- An accordion's section header, `spec.header_height` tall (46): a wash
  --- under the pointer (while `spec.over_header()`, else while hovered),
  --- cut at the top for the first section (`spec.first`) and at the bottom
  --- for a closed last one (`spec.last`; both when neither is given),
  --- `spec.icon`, the title and a chevron that turns over; the keyboard's
  --- ring inside it.
  function S.accordion(t, spec)
    local H = num(spec.header_height, 46)
    local R = draw.corner("large").radius
    local top = spec.first ~= false and R or 0
    local function bottom() return spec.last ~= false and not t.expanded and R or 0 end
    local function over() return t.hovered == true and (spec.over_header == nil or spec.over_header()) end
    local function width() return t.width or 0 end
    local heading = (theme.type or {}).heading or {}
    local left = spec.icon and 44 or 16
    local header = { width = width, height = H,
      draw.text { x = left, anchors = { vertical_center = true }, elide = "right", text = spec.title or "",
        width = function() return math.max(60, width() - left - 40) end,
        font_size = heading.size, font_weight = heading.weight or 700 },
      draw.surface { anchors = { fill = true, margins = 2 }, size = "small", z = 5, t = t, focus = true,
        border = { width = 0 } } }
    if spec.icon then
      header[#header + 1] = draw.icon(spec.icon, 18, function() return fade(P().window_fg, 0.78) end,
        { x = 16, y = (H - 18) / 2, width = 18, height = 18 })
    end
    return {
      background = draw.surface { width = width, height = H, size = "large", radius = { top, top, bottom, bottom },
        fill = function() local p = P() return fade(p.window_fg, over() and (p.dark and 0.06 or 0.04) or 0) end },
      header = ui.Item(header),
      indicator = ui.Item { x = function() return width() - 34 end, y = (H - 20) / 2, width = 20, height = 20,
        rotation = function() return t.expanded and 180 or 0 end, behavior = { rotation = draw.timing("disclose") },
        draw.icon("expand_more", 20, function() return fade(P().window_fg, 0.65) end) },
    }
  end

  -- A composite that draws itself: every slot of `archetype` an empty
  -- item over the whole control (`draw.none`), and in `ring` the
  -- keyboard's ring, its corners `spec.ring_radius`.
  local function own(archetype, ring)
    return function(t, spec)
      local slots = {}
      for _, name in ipairs(native.slots(archetype)) do
        if name == ring then slots[name] = draw.ring(t, spec.ring_radius or 0)
        elseif not BUILDERS[name] then slots[name] = draw.none(ui.Item { anchors = { fill = true } }) end
      end
      return slots
    end
  end
  S.chip = own("Press", "indicator")
  S.drop_zone = own("Press", "indicator")
  S.floating_button = own("Press", "indicator")
  S.pin_input = own("TextField")
  S.stepper = own("Selection")
  S.menu_bar = own("Selection")
  S.bar_chart = own("Selection")
end
