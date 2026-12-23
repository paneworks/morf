-- The default kit's Range skin, in the libadwaita manner: a scale's thin
-- pill trough with the accent up to a white round knob, marks under it, an
-- osd scale on its dark pill; a spin button's value in an entry's well
-- with minus and plus at its end; an overlay scroll bar's slim pill.
-- The behaviour -- drags, snapping, keys -- is the archetype's.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local X = theme.extra or {}
  -- A skin's own scale (`tokens.extra.scale`): `track` thickness, `radius`,
  -- `thumb` { width, height } for a bar in place of the knob, `hatch` stripes
  -- for the filled part, `key` the trough and thumb lined in the strong line,
  -- the thumb a key in the knob's tone.
  local SC = X.scale
  local SH = theme.shape or {}
  local square = SH.pill == "square"
  local get, quick, ring = draw.get, draw.quick, draw.ring
  local has = require("lib.kit.archetypes.press").has
  local function clamp01(v) v = tonumber(v) or 0 return v < 0 and 0 or (v > 1 and 1 or v) end
  local function num(v, d) v = get(v) return type(v) == "number" and v or d end
  local function trim(v) local s = ("%.2f"):format(v) s = s:gsub("0+$", ""):gsub("%.$", "") return s end
  --- The soft shade a raised knob casts.
  local function shadow() local p = P() return morf.color("#000000"):alpha(p.dark and 0.5 or 0.22) end
  local function knob_edge() local p = P() return p.strong and p.window_fg or fade(p.window_fg, p.dark and 0.3 or 0.2) end
  --- Where a position is drawn: right to left flips it.
  local function vis(t, at) return t.mirrored and 1 - at or at end

  --- The round white knob, `K` across, centred on (`x`, `y`) (bindings):
  --- a drop that squashes and stretches with its own speed and swells a
  --- little while it is held.
  local function knob(t, K, x, y, id)
    return draw.surface { id = id, width = K, height = K, size = "full", t = t,
      x = function() return x() - K / 2 end, y = function() return y() - K / 2 end,
      scale = function() return t.down and 1.15 or 1 end,
      behavior = { scale = draw.timing("knob") },
      stretch = draw.motion.stretch("knob"),
      fill = function() return P().knob end, motion = { duration = 0 },
      states = { press = function() local p = P() return p.knob:mix(p.window_fg, 0.03) end },
      border = { width = 1, color = knob_edge }, shadow = { color = shadow, blur = 4, offset_y = 1 } }
  end

  -- A scale's `marks`: { value = v, label = s } or plain values, a short
  -- line under the trough for each, the ones the accent passed in its ink.
  local function marks_of(t, spec, x0, travel, y)
    local from, to = num(spec.from, 0), num(spec.to, 1)
    local node = ui.Item {}
    for _, m in ipairs(get(spec.marks) or {}) do
      local value = type(m) == "table" and m.value or m
      local at = clamp01((value - from) / math.max(1e-9, to - from))
      ui.reparent(draw.surface { width = 2, height = 6, size = "full", radius = square and 0 or 1,
        y = function() return get(y) end, x = function() return x0 + travel() * vis(t, at) - 1 end,
        fill = function()
          local p = P()
          if clamp01(t.position) >= at - 1e-6 then return p.accent_bg end
          return p.strong and p.window_fg or fade(p.window_fg, 0.3)
        end }, node)
      if type(m) == "table" and m.label then
        ui.reparent(draw.text { y = function() return get(y) + 8 end, width = 60, horizontal_alignment = "center", text = m.label,
          x = function() return x0 + travel() * vis(t, at) - 30 end,
          font_size = theme.size.small, color = function() return P().dim_fg end }, node)
      end
    end
    return node
  end

  --- GtkScale: `orientation`, `digits` (the reading after it; left out,
  --- none), `marks`, `has_origin` (the accent from the start; false, none),
  --- `icon` before it; `osd` on its dark pill.
  local function keyed() local p = P() return p.strong and p.border or (p.line_strong or p.border) end
  local key_line = SC and SC.key and { color = keyed } or nil
  --- A thin upright bar for a thumb, `size` { width, height }, centred on (`x`, `y`).
  local function bar(t, size, x, y, id)
    if key_line then
      return draw.surface { id = id, width = size[1], height = size[2], size = "small", t = t, depth = "inner",
        x = function() return x() - size[1] / 2 end, y = function() return y() - size[2] / 2 end,
        fill = function() return P().knob end, border = { color = keyed }, motion = { duration = 0 },
        states = { hover = function() local p = P() return p.knob:mix(p.accent_fill, 0.2) end } }
    end
    local br = SC.thumb_radius ~= nil and SC.thumb_radius or (square and 0 or 1)
    return draw.surface { id = id, width = size[1], height = size[2], size = "small", radius = br, t = t,
      x = function() return x() - size[1] / 2 end, y = function() return y() - size[2] / 2 end,
      scale = function() return t.down and 1.1 or 1 end, behavior = { scale = quick() },
      fill = function() return P().accent_fill end, motion = { duration = 0 },
      states = { hover = function() local p = P() return p.accent_fill:mix(p.ink, 0.15) end } }
  end

  local function scale(t, spec)
    local TR, K = SC and SC.track or 4, 20
    local TRR = SC and SC.radius or nil
    local osd = has(spec, "osd")
    if spec.orientation == "vertical" then
      local function VW() return get(spec.width) or 30 end
      local function VH() return get(spec.height) or 160 end
      local function travel() return math.max(0, VH() - K) end
      local function hy() return K / 2 + travel() * clamp01(t.visual_position) end
      local function cx() return VW() / 2 end
      local bars = SC and SC.thumb and not osd
      local vthumb = bars and { SC.thumb[2], SC.thumb[1] } or nil
      local fill = draw.surface { x = function() return cx() - TR / 2 end, width = TR, size = "full", radius = TRR,
        visible = spec.has_origin ~= false, border = key_line and { color = keyed } or nil,
        fill = function()
          if SC and SC.hatch and not osd then return fade(P().accent_fill, 0.12) end
          return P().accent_bg
        end,
        y = hy, height = function() return math.max(0, VH() - K / 2 - hy()) end,
        SC and SC.hatch and not osd and ui.Item { clip = true, width = TR,
          height = function() return math.max(0, VH() - K / 2 - hy()) end,
          ui.Path { width = TR, height = travel, fill_color = "transparent", stroke_width = 1.5,
            stroke_color = function() return P().accent_fill end,
            d = function() return morf.geometry.hatch(TR, travel(), SC.hatch) end } } or nil }
      return {
        track = ui.Item { x = 0, y = K / 2, width = VW, height = travel },
        background = draw.surface { x = function() return cx() - TR / 2 end, y = K / 2, width = TR, height = travel,
          size = "full", radius = TRR, border = key_line, fill = function() return P().track end },
        fill = fill,
        handle = vthumb and bar(t, vthumb, cx, hy) or knob(t, K, cx, hy),
        second_handle = ring(t),
      }
    end
    local function W() return get(spec.width) or 200 end
    local function Hh() return get(spec.height) or (osd and 44 or 32) end
    local left = (spec.icon and 28 or 0) + (osd and 14 or 0)
    local right = (spec.digits and 44 or 0) + (osd and 14 or 0)
    local x0 = left + K / 2
    local function travel() return math.max(1, W() - left - right - K) end
    local function cy() return math.floor(Hh() / 2) end
    local function hx() return x0 + travel() * clamp01(t.visual_position) end
    -- A bar thumb is thinner than the trough: the fill ends at its middle.
    local bars = SC and SC.thumb and not osd
    local slots = {
      track = ui.Item { x = x0, y = 0, width = travel, height = Hh },
      background = ui.Item { width = W, height = Hh,
        osd and draw.surface { anchors = { fill = true }, size = "full",
          fill = function() local p = P() return p.strong and p.window_fg or morf.color("#000000"):alpha(0.65) end } or nil,
        SC and SC.dots and not osd and draw.dots({ x = x0, y = function() return cy() - 1 end,
          width = function() return travel() + TR end }, function() return P().line_strong or P().track end)
        or draw.surface { x = x0 - TR / 2, y = function() return cy() - TR / 2 end,
          width = function() return travel() + TR end, height = TR, size = "full", radius = TRR,
          border = not osd and key_line and { color = keyed } or nil, fill = function() return osd and morf.color("#ffffff"):alpha(0.25) or P().track end } },
      fill = draw.surface { id = spec.id and spec.id .. "-level", x = x0 - TR / 2, y = function() return cy() - TR / 2 end,
        height = TR, size = "full", radius = TRR,
        visible = function() return spec.has_origin ~= false and clamp01(t.position) > 0 end,
        width = function() return math.max(0, hx() - x0 + (bars and TR / 2 or TR)) end,
        border = not osd and key_line and { color = keyed } or nil, fill = function()
          if SC and SC.hatch and not osd then return fade(P().accent_fill, 0.12) end
          return osd and morf.color("#ffffff") or P().accent_bg
        end },
      handle = bars and bar(t, SC.thumb, hx, cy, spec.id and spec.id .. "-handle")
        or knob(t, K, hx, cy, spec.id and spec.id .. "-handle"),
      second_handle = ring(t),
    }
    if SC and SC.hatch and not osd then
      ui.reparent(ui.Item { clip = true, width = function() return math.max(0, hx() - x0 + TR / 2) end, height = TR,
        ui.Path { width = function() return travel() + TR end, height = TR, fill_color = "transparent", stroke_width = 1.5,
          stroke_color = function() return P().accent_fill end,
          d = function() return morf.geometry.hatch(travel() + TR, TR, SC.hatch) end } }, slots.fill)
    end
    if spec.marks then slots.ticks = marks_of(t, spec, x0, travel, function() return cy() + 10 end) end
    if spec.icon then
      slots.content = draw.icon(spec.icon, 18, function() return osd and morf.color("#ffffff") or P().window_fg end,
        { x = osd and 14 or 2, anchors = { vertical_center = true } })
    end
    if spec.digits then
      local digits = spec.digits
      slots.value_label = draw.text { id = spec.id and spec.id .. "-value", x = function() return W() - right + 4 end,
        width = 40, horizontal_alignment = "right", vertical_alignment = "center",
        y = function() return cy() - 10 end, height = 20,
        text = function()
          if type(spec.format) == "function" then return spec.format(t.value or 0) end
          return ("%." .. digits .. "f"):format(t.value or 0)
        end,
        font_size = theme.size.small, color = function() return P().dim_fg end }
    end
    return slots
  end

  -- A step press; held, it repeats (as GtkSpinButton: after 500 ms, every
  -- 50), each repeat counted so the range can climb.
  local function stepper(send, icon, event, x, y, size, variant)
    local held = 0
    return require("lib.kit.archetypes.press").make("button", { x = x, y = y, width = size, height = size,
      icon = icon, variant = variant or "flat", accessible_name = event, auto_repeat = true, repeat_delay = 500,
      repeat_interval = 50, on_pressed = function() held = 0 end,
      on_clicked = function() send(event, held) held = held + 1 end })
  end

  --- The value as text that can be typed over: Return or leaving it gives
  --- the range the text, which shows the value again.
  local spins = 0
  local function typed_value(t, send, format, w, h, align, parse)
    local input
    local function shown() return format(t.value or 0) end
    -- Shown, the value's digits are one field that morphs as it steps;
    -- typed into, it is the input's own text.
    spins = spins + 1
    local editing = morf.signal("kit.default.spin.editing." .. spins, false)
    local digits, drawn = draw.motion.morph { text = shown, width = w, height = h, align = align or "left" }
    digits.x, digits.visible = 10, function() return not editing:get() end
    local function give()
      if input.text ~= shown() then
        local v = input.text
        if parse then v = parse(v) v = v ~= nil and tostring(v) or nil end
        if v then send("typed", v) end
      end
      input.text = shown()
    end
    input = ui.TextInput(require("lib.kit.tokens").fit_text({ x = 10, y = 0, width = w, height = h,
      vertical_alignment = "center",
      horizontal_alignment = align,
      font_family = theme.font, font_size = theme.size.normal, font_weight = 400, text = shown(),
      color = function()
        local p = P()
        if drawn() and not editing:get() then return fade(p.window_fg, 0) end
        return p.window_fg
      end,
      selection_color = function() return fade(P().accent_bg, 0.3) end,
      on_accepted = give, on_escape = function() input.text = shown() end,
      on_focus_changed = function(on) local was = editing:get() editing:set(on) if was and not on then give() end end }))
    morf.effect("kit.default.spin." .. tostring(input), function()
      local text = shown()
      if not input.focused then input.text = text end
    end, { owner = input })
    return ui.Item { width = w + 10, height = h, input, digits }
  end

  --- GtkSpinButton: the value in an entry's well, minus and plus at its
  --- end; `format(v)` (or `output`) writes the value (`digits` decimals
  --- otherwise) and `input(text)` reads typed text back (nil refuses it). The
  --- `row` variant (an AdwSpinRow's) has no well: the value against two
  --- round buttons.
  local function spin_button(t, spec, send)
    local W, Hh = num(spec.width, 150), num(spec.height, 34)
    local B = Hh - 4
    -- GtkSpinButton's digits: exactly that many decimals when given (a
    -- value or a binding), else none for whole steps and up to two.
    local format = spec.format or spec.output or function(v)
      local given = get(spec.digits)
      local digits = given or (num(spec.step, 1) >= 1 and 0 or 2)
      if digits == 0 then return ("%d"):format(math.floor(v + 0.5)) end
      if given then return ("%." .. math.floor(digits) .. "f"):format(v) end
      return trim(v)
    end
    if require("lib.kit.archetypes.press").has(spec, "row") then
      local C, gap = 30, 6
      local top = (Hh - C) / 2
      return {
        track = ui.Item { width = W - 2 * C - gap, height = Hh },
        background = ui.Item { width = W, height = Hh },
        value_label = typed_value(t, send, format, W - 2 * C - gap - 22, Hh, "right", spec.input),
        decrease = stepper(send, "remove", "decrease", W - 2 * C - gap, top, C, "circular"),
        increase = stepper(send, "add", "increase", W - C, top, C, "circular"),
        second_handle = ring(t),
      }
    end
    local sr = SH.field == "pill" and "full" or "small"
    return {
      track = ui.Item { width = W - 2 * B, height = Hh },
      background = draw.surface { width = W, height = Hh, size = sr,
        fill = function()
          local p = P()
          return p.field or p.surface_side or fade(p.window_fg, p.dark and 0.08 or 0.07)
        end,
        border = { width = function() local p = P() return (p.strong or p.line_strong) and 1 or 0 end,
          color = function() local p = P() return p.strong and p.border or (p.line_strong or p.border) end } },
      value_label = typed_value(t, send, format, W - 2 * B - 14, Hh, nil, spec.input),
      decrease = stepper(send, "remove", "decrease", W - 2 * B - 2, 2, B),
      increase = stepper(send, "add", "increase", W - B - 2, 2, B),
      ticks = ui.Rect { x = W - B - 2, y = 8, width = (SH.stroke or {}).width or 1, height = Hh - 16,
        color = function() local p = P() return p.line_strong or p.border end },
      second_handle = ring(t, nil, sr),
    }
  end

  --- GtkScrollbar, overlaid: a slim pill the length of the view's share,
  --- wider under the pointer.
  local function scrollbar(t, spec)
    local vertical = spec.orientation == "vertical"
    local function extent() return math.max(0, vertical and t.height or t.width) end
    local function length() return math.min(extent(), math.max(24, clamp01(get(spec.size) or 1) * extent())) end
    local function thickness() return math.min(vertical and t.width or t.height, (t.hovered or t.down) and 8 or 4) end
    local function offset() return t.visual_position * (extent() - length()) end
    return {
      track = ui.Item { anchors = { fill = true } },
      handle = draw.surface { anchors = vertical and { right = true } or { bottom = true },
        size = "small", radius = square and 0 or 4,
        width = vertical and thickness or length, height = vertical and length or thickness,
        x = not vertical and offset or nil, y = vertical and offset or nil,
        border = { width = 1, color = function() return fade(P().scrollbar_outline, 0.4) end },
        fill = function() local p = P() return fade(p.window_fg, (t.hovered or t.down) and 0.5 or (p.strong and 0.7 or 0.3)) end,
        behavior = { [vertical and "width" or "height"] = quick() } },
    }
  end

  function S.Range(t, spec, _, send)
    if spec.widget == "spin_button" then return spin_button(t, spec, send) end
    if spec.widget == "scrollbar" then return scrollbar(t, spec) end
    return scale(t, spec)
  end
end
