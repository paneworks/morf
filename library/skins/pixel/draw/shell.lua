-- The pixel skin's shell controls: a tile's state ink, the card that holds
-- a group of controls, a quick-settings toggle tile that sinks into its
-- hard shadow and lights a dither band, an LED and a bar when on, a tab
-- tray with a raised plate jumping between its tabs, and a slider of lit
-- blocks under a stepped fader cap. Every piece is a field cut by the
-- skin's shape tokens.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local px = require("skins.pixel.parts")(theme, draw)
  local X = theme.extra or {}
  local MT = X.meter or {}
  local tone, sink, travel, GRID = px.held("tone"), px.held("sink"), px.held("travel"), px.GRID

  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end
  local function accent() return P().accent_fill end
  local function dim() local p = P() return p.ink_dim or fade(p.ink, 0.65) end

  --- A toggle tile's ink as a binding: the ink's text tone while
  --- `spec.on()`, else `spec.idle` or the ink.
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then return p.accent_text end
      return spec.idle or p.ink
    end
  end

  --- A card that holds a group of controls: `color` over the card ground.
  function S.shell_card(spec)
    spec = spec or {}
    if spec.color == "transparent" then return ui.Item { anchors = { fill = true }, z = -1 } end
    return px.ground("card", { z = -1, fill = spec.color and function() return get(spec.color) end or nil })
  end

  --- A quick-settings toggle tile: `on()`, `area` (its MouseArea) or
  --- `pressed()`, `id`, `z`, `anchors`.
  function S.shell_tile(spec)
    local given = spec.on or function() return false end
    local function on() return given() == true end
    local function pressed() return (spec.area and spec.area.pressed) or (spec.pressed and spec.pressed()) or false end
    local function hovered() return (spec.area and spec.area.hovered) or false end
    local function lit() return on() and 1 or 0 end
    local marks = ui.Sdf { anchors = { fill = true }, z = 5, fill_color = accent, edge = "grid", edge_grid = GRID,
      opacity = function() return 0.4 + 0.6 * lit() end, behavior = { opacity = tone },
      ui.SdfShape { shape = "box", anchors = { right = true, top = true, bottom = true, right_margin = 2,
        top_margin = 2, bottom_margin = 2 }, width = 18, repeat_cell = GRID, repeat_gap = GRID, opacity = 0.3,
        visible = on },
      ui.SdfShape { shape = "box", anchors = { left = true, top = true, bottom = true, left_margin = 2, top_margin = 8,
        bottom_margin = 8 }, width = GRID, visible = on },
      ui.SdfShape { shape = "box", anchors = { right = true, top = true, right_margin = 8, top_margin = 8 },
        width = 2 * GRID, height = 2 * GRID } }
    local props = { anchors = { fill = true }, size = "large", fill_motion = tone, fill = function()
        local p = P()
        local base = p.surface_side
        if on() then
          local wash = base:mix(p.accent_fill, 0.15)
          if pressed() then return wash:mix(p.accent_fill, 0.1) end
          return hovered() and wash:mix(p.accent_fill, 0.05) or wash
        end
        if pressed() then return base:mix(p.ink, 0.1) end
        return hovered() and base:mix(p.ink, 0.05) or base
      end,
      border = { color = function()
        local p = P()
        if on() then return fade(p.accent_fill, 0.86) end
        if hovered() or pressed() then return fade(p.accent_fill, 0.55) end
        return p.strong and p.border or p.line
      end },
      depth = { px.shadow(function() return not pressed() end), px.foot() },
      behavior = { shadow_color = sink, stroke_color = tone } }
    return ui.Item { id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true },
      translate_y = function() return pressed() and GRID or 0 end, behavior = { translate_y = sink },
      draw.surface(px.light(props)), marks }
  end

  --- A tab tray: `t.current`, `spec.items` (`{ name, icon, icon_build }`),
  --- `width_of`, `height` (54), `pad` (0), `growing`, `icons_only`,
  --- `item_id(i, entry)`, `tab_id`; a raised plate jumps to the current
  --- tab in held steps. Its slots for a Selection.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local pad, high = spec.pad or 0, spec.height or 54
    local function width() local w = get(spec.width_of) or t.width return w > 0 and w or 360 end
    local function slot() return math.max(1, math.floor((width() - 2 * pad) / math.max(1, #list))) end
    local indicator = draw.surface(px.light { id = spec.tab_id and spec.tab_id .. "-tab-indicator",
      x = function() return math.floor((growing and 0 or pad) + (math.max(1, t.current) - 1) * slot() + 3) end,
      y = 3, width = function() return math.max(8, slot() - 6) end, height = high - 6, size = "small",
      fill = function() return P().accent_soft end, border = { color = function() return fade(accent(), 0.84) end },
      depth = { px.shadow(), px.foot() }, behavior = { x = travel, width = travel } })
    return {
      indicator = indicator,
      background = px.ground("sunk", { size = "small" }),
      container = function()
        if growing then return ui.Flex { anchors = { fill = true }, direction = "row", padding = 0 } end
        return ui.Item { anchors = { fill = true } }
      end,
      place = function(i)
        if growing then return { width = 10, height = high, layout = { grow = 1 } } end
        return { y = 0, height = high, width = slot, x = function() return pad + (i - 1) * slot() end }
      end,
      item = function(i, entry, s)
        local name = spec.item_id and spec.item_id(i, entry) or ("tab-" .. i)
        local function ink() return s.current() and P().accent_text or dim() end
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true, margins = 3 }, size = "small", fill_motion = tone,
            fill = function() return (s.hovered() and not s.current()) and fade(P().ink, 0.06) or fade(P().ink, 0) end },
          i > 1 and ui.Rect { x = 0, y = 10, width = 1, height = high - 20,
            color = function() return fade(P().line, 0.45) end } or ui.Item {},
          ui.Column { anchors = { center_in = true }, gap = 3, align = "center",
            ui.Item { width = 20, height = 20,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 16, ink, { id = name .. "-icon", anchors = { center_in = true } }) },
            not spec.icons_only and draw.text { text = entry.name or "", font_size = theme.size.small,
              font_weight = 500, color = ink } or ui.Item {} } }
      end,
    }
  end

  --- A slider of lit blocks with its icon and reading under a stepped
  --- fader cap: `t` a Range's state, `spec` `width`, `height` (38),
  --- `icon`, `label` (false: no reading), `reading(position)`.
  function S.shell_slider(t, spec)
    local high = get(spec.height) or (spec.bar_height or 38)
    local icon_w = spec.icon and 28 or 0
    local read_w = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy, cap_w, cap_h = math.floor(high / 2), 8, 20
    local block, gap = MT.block or 6, MT.gap or 2
    local pitch = block + gap
    local function rail_x() return icon_w + cap_w / 2 end
    local function rail_w() return math.max(12, math.floor(W() - icon_w - read_w - cap_w - (read_w > 0 and 10 or 0))) end
    local function whole() return math.floor((rail_w() + gap) / pitch) end
    local function span(n) return n > 0 and n * pitch - gap or 0 end
    local function fill_w() return span(math.floor(whole() * clamp01(t.visual_position) + 0.5)) end
    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = high },
      background = px.row { x = rail_x, y = cy - block / 2, width = function() return span(whole()) end, block = block,
        gap = gap, color = function() return fade(P().ink, 0.14) end },
      fill = px.row { id = spec.id and spec.id .. "-level", x = rail_x, y = cy - block / 2, width = fill_w, z = 1,
        block = block, gap = gap, color = accent },
      handle = ui.Item { id = spec.id and spec.id .. "-handle", width = cap_w, height = cap_h, z = 2,
        x = function() return rail_x() + fill_w() - cap_w / 2 end, y = cy - cap_h / 2,
        draw.surface(px.light { anchors = { fill = true }, size = "small",
          fill = function() return P().surface_side end, border = { color = function() return fade(P().ink, 0.78) end },
          depth = { px.shadow(), px.foot() } }),
        draw.surface { anchors = { center_in = true }, width = GRID, height = 10, size = "none",
          fill = function() return P().ink end } },
      second_handle = draw.ring(t, theme.radius.small, "small"),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 16, dim, { id = spec.id and spec.id .. "-icon", x = 0, y = cy - 10,
        width = 20, height = 20 })
    end
    if spec.label ~= false then
      slots.value_label = draw.text { id = spec.id and spec.id .. "-value", x = function() return W() - read_w end,
        y = cy - 9, width = read_w, height = 18, horizontal_alignment = "right", font_size = theme.size.small,
        color = dim, text = function()
          if spec.reading then return spec.reading(clamp01(t.position)) end
          return ("%d%%"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end }
    end
    return slots
  end
end
