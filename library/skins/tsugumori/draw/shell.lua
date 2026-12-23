-- The tsugumori skin's shell controls, halo's Tsugumori on fields: a card
-- a chamfered plate edged in the line, a toggle tile one lit with a bar
-- of the primary and its brackets while on, tabs numbered under a plate
-- of the primary that hops between them, a slider a recessed gauge over a
-- ruler with a hatched level and a chamfered needle. Buttons and switches
-- are the skin's own presses.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local H = require("skins.tsugumori.draw.parts")(theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get

  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end

  --- An icon by name: the kit's `draw.icon`.
  function S.shell_icon(name, size, color, props) return draw.icon(name, size, color, props) end

  --- A lit tile's ink: the primary as text on the instrument face.
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then return p.accent_text end
      return spec.idle or p.ink
    end
  end

  --- A card that holds a group of controls: `color` over the card's
  --- ground, chamfered and edged in the line.
  function S.shell_card(spec)
    spec = spec or {}
    return draw.surface { anchors = { fill = true }, z = spec.z or -1, size = "large",
      fill = function() return spec.color and get(spec.color) or P().card_bg end,
      border = { width = function() return P().strong and 2 or 1 end, color = H.line } }
  end

  --- A quick-settings toggle tile: `on()`, `area` (its MouseArea) or
  --- `pressed()`, `id`, `z`, `anchors`. Lit while on: the primary's wash,
  --- its edge, a bar down its start and brackets on its corners.
  function S.shell_tile(spec)
    local on = spec.on or function() return false end
    local function pressed() return (spec.area and spec.area.pressed) or (spec.pressed and spec.pressed()) or false end
    local function hovered() return (spec.area and spec.area.hovered) or false end
    local hop = H.hop(2)
    local tile = draw.surface { id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true },
      size = "medium", fill_motion = hop,
      fill = function()
        local p = P()
        local base = p.surface_side
        if on() then
          local wash = base:mix(p.accent_fill, 0.15)
          return pressed() and wash:mix(p.accent_fill, 0.1) or wash
        end
        if pressed() then return base:mix(p.ink, 0.1) end
        return hovered() and base:mix(p.ink, 0.05) or base
      end,
      border = { width = 1, color = function()
        local p = P()
        if p.strong then return p.border end
        if on() then return p.accent_fill:alpha(0.68) end
        return (hovered() or pressed()) and p.accent_fill:alpha(0.45) or p.line_strong
      end },
      ui.Sdf(draw.edged { anchors = { left = true, top = true, bottom = true }, width = 3, z = 3,
        opacity = function() return on() and 1 or 0 end, behavior = { opacity = hop },
        fill_color = H.accent, ui.SdfShape { shape = "box", anchors = { fill = true } } }) }
    local marks = fx.brackets { leg = 8, weight = 1, ink = H.accent, gap = 0 }
    ui.reparent(ui.Item { anchors = { fill = true }, z = 4, opacity = function() return on() and 1 or 0 end,
      behavior = { opacity = hop }, marks.node }, tile)
    return tile
  end

  --- A button as the skin's Press draws one: `tone` `"primary"` is
  --- suggested, `"destructive"` or `"error"` destructive; `flat` too.
  function S.shell_button(t, spec)
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    s.widget = "button"
    if not s.variant then
      local tone = get(s.tone)
      if tone == "primary" or s.suggested == true then s.variant = "suggested"
      elseif tone == "destructive" or tone == "error" then s.variant = "destructive"
      elseif s.flat == true then s.variant = "flat" end
    end
    if s.custom_color ~= true then s.color, s.ink = nil, nil end
    return (draw.skins or S).Press(t, s)
  end

  --- A switch as the skin's Press draws one.
  function S.shell_switch(t, spec)
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    s.widget = "switch"
    return (draw.skins or S).Press(t, s)
  end

  --- A tab bar: `t.current`, `spec.items` (`{ name, icon, icon_build }`),
  --- `width_of`, `height` (54), `pad` (0), `growing`, `icons_only`,
  --- `item_id(i, entry)`, `tab_id`. Its slots for a Selection: each tab
  --- numbered, the current one under a plate of the primary.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local pad, high = spec.pad or 0, spec.height or 54
    local function width() local w = get(spec.width_of) or t.width return w > 0 and w or 360 end
    local function span() return math.max(1, width() - 2 * pad) end
    local function left_of(i) return math.floor((i - 1) * span() / math.max(1, #list) + 0.5) end
    local function width_of(i) return math.max(1, left_of(i + 1) - left_of(i)) end
    local hop = H.hop(3)
    return {
      indicator = draw.surface { id = spec.tab_id and spec.tab_id .. "-tab-indicator", size = "small",
        x = function() return (growing and 0 or pad) + left_of(math.max(1, t.current)) + 2 end, y = 2,
        width = function() return math.max(8, width_of(math.max(1, t.current)) - 4) end, height = high - 4,
        fill = H.accent, behavior = { x = hop, width = hop } },
      background = draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().surface_side end,
        border = { width = 1, color = H.line } },
      container = function()
        if growing then return ui.Flex { anchors = { fill = true }, direction = "row", padding = 0 } end
        return ui.Item { anchors = { fill = true } }
      end,
      place = function(i)
        if growing then return { width = 10, height = high, layout = { grow = 1 } } end
        return { y = 0, height = high, width = function() return width_of(i) end, x = function() return pad + left_of(i) end }
      end,
      item = function(i, entry, s)
        local name = spec.item_id and spec.item_id(i, entry) or ("tab-" .. i)
        local function ink() local p = P() return s.current() and p.accent_ink or p.ink_dim end
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true, margins = 2 }, size = "small", fill_motion = hop,
            fill = function() return (s.hovered() and not s.current()) and fade(P().ink, 0.06) or fade(P().ink, 0) end },
          i > 1 and H.rule("left", function() return fade(P().line_strong, 0.55) end, { inset = 10 }) or nil,
          ui.Column { anchors = { center_in = true }, gap = 3, align = "center",
            ui.Item { width = 20, height = 20,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 18, ink, { id = name .. "-icon", anchors = { center_in = true } }) },
            not spec.icons_only and draw.text { text = ("%02d | %s"):format(i, tostring(entry.name or ""):upper()),
              font_size = theme.size.small, font_weight = 500, color = ink } or ui.Item { width = 0, height = 0 } } }
      end,
    }
  end

  --- A slider with its icon and reading: `t` a Range's state, `spec`
  --- `width`, `height` (38), `icon`, `label` (false: no reading),
  --- `reading(position)` (its text). A recessed gauge over a ruler, its
  --- level hatched, a chamfered needle on it, read in three digits.
  function S.shell_slider(t, spec)
    local high = get(spec.height) or (spec.bar_height or 38)
    local icon_w = spec.icon and 28 or 0
    local read_w = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy, K, bh, nw, nh = math.floor(high / 2), 6, 12, 5, 20
    local function rail_x() return icon_w + math.floor(K / 2) end
    local function rail_w() return math.max(12, math.floor(W() - icon_w - read_w - K - (read_w > 0 and 10 or 0) + 0.5)) end
    local function fill_w() return math.floor(rail_w() * clamp01(t.visual_position) + 0.5) end
    local by = cy - math.floor(bh / 2)
    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = high },
      background = ui.Item { x = rail_x, y = by, width = rail_w, height = bh + 6,
        draw.surface { width = rail_w, height = bh, size = "none", fill = H.tint(0.08),
          border = { width = 1, color = H.line }, depth = { "inner", color = function()
            local p = P()
            return morf.color("#000000"):alpha(p.strong and 0 or (p.dark and 0.36 or 0.14))
          end } },
        ui.Path { y = bh + 2, width = rail_w, height = 4,
          view_box = function() return { 0, 0, math.max(1, rail_w()), 4 } end,
          fill_color = H.tint(0.38), d = function() return fx.ruler(rail_w(), 4) end } },
      fill = ui.Item { id = spec.id and spec.id .. "-level", clip = true, x = rail_x, y = by + 1, width = fill_w,
        height = bh - 2,
        draw.surface { anchors = { fill = true }, size = "none", fill = H.tint(0.18) },
        ui.Path { width = rail_w, height = bh - 2,
          view_box = function() return { 0, 0, math.max(1, rail_w()), bh - 2 } end,
          fill_color = "transparent", stroke_width = 2, stroke_cap = "butt", stroke_color = H.accent,
          d = function() return morf.geometry.hatch(rail_w(), bh - 2, 6) end } },
      handle = draw.surface { id = spec.id and spec.id .. "-handle", size = "small", radius = 1,
        x = function() return rail_x() + fill_w() - math.floor(nw / 2) end, y = cy - math.floor(nh / 2),
        width = nw, height = nh, fill = H.accent, depth = { "glow", color = H.tint(0.5) } },
      second_handle = draw.ring(t, 0, "small"),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 18, H.dim, { id = spec.id and spec.id .. "-icon", x = 0, y = cy - 9,
        width = 20, height = 20 })
    end
    if spec.label ~= false then
      slots.value_label = draw.text { id = spec.id and spec.id .. "-value", x = function() return W() - read_w end,
        y = cy - 9, width = read_w, height = 18, horizontal_alignment = "right", font_size = theme.size.small,
        color = H.dim, text = function()
          if spec.reading then return spec.reading(clamp01(t.position)) end
          return ("%03d"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end }
    end
    return slots
  end
end
