-- The material skin's Press drawings, Material 3 Expressive: buttons are
-- pills -- filled in the primary for a suggested action, tonal in the
-- primary container otherwise, ink alone when flat, lifted on a shade
-- when raised, outlined, an error container for a destructive one -- that
-- give as they are pressed (their corners squared toward a squircle on
-- the snappy spring) and take the press as a blob (draw.motion.press); a
-- toggle button, or a checkable button, turns from a pill to a rounded
-- square when it is checked. One around content with inks of its own is a
-- card: it keeps a card's corners and is checked on the soft container.
-- The switch's handle grows from a dot to a disc as it is switched on and
-- to its widest while held; a check blooms as it is checked; a radio's
-- dot springs in; menu rows take the press as a blob too.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local R = theme.radius
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption
  local motion = theme.motion
  local morph = require("skins.material.draw.parts")(theme, draw).morph
  local snappy, spatial = motion.spring_snappy, motion.spring
  local effects = motion.effects or motion.spring

  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end
  local function white(a) return morf.color("#ffffff"):alpha(a or 1) end

  -- A button's colours by its classes: its plate, its ink, and the plate
  -- it wears checked.
  local function tones(spec)
    local suggested, destructive, opaque = has(spec, "suggested"), has(spec, "destructive"), has(spec, "opaque")
    local flat, raised, osd, outlined = has(spec, "flat"), has(spec, "raised"), has(spec, "osd"), has(spec, "outlined")
    local on_toast = has(spec, "toast")
    local tone = { flat = flat or on_toast, raised = raised, outlined = outlined, osd = osd }
    function tone.plate()
      local p = P()
      if osd then return morf.color("#000000"):alpha(flat and 0 or 0.65) end
      if destructive then return (suggested or opaque) and p.bad or fade(p.bad, 0.16) end
      if opaque then return get(spec.color) or p.accent_fill end
      if suggested then return p.accent_fill end
      if flat or on_toast or outlined then return fade(p.ink, 0) end
      if raised then return p.surface_raised end
      return p.secondary_soft
    end
    function tone.ink()
      local p = P()
      if osd then return white() end
      if destructive then return (suggested or opaque) and (p.bad_ink or white()) or (p.bad_text or p.bad) end
      if opaque then return get(spec.ink) or p.accent_ink end
      if suggested then return p.accent_ink end
      if on_toast then return p.inverse_primary or p.accent_soft end
      if flat or raised or outlined then return get(spec.ink) or p.accent_text end
      return get(spec.ink) or p.secondary_soft_ink
    end
    return tone
  end

  --- GtkButton and GtkToggleButton by their classes; `child` (a node,
  --- button_content's) is drawn in place of the icon and label.
  local function button(t, spec, node)
    local tone = tones(spec)
    local toggle = spec.widget == "toggle_button" or get(spec.checkable) == true
    local titlebutton = has(spec, "titlebutton")
    local icon_only = spec.icon and not spec.label
    local card = false
    local function ink()
      if toggle and t.checked then return card and P().accent_soft_ink or P().accent_ink end
      return tone.ink()
    end
    local corners = spec.corners
    local function shape()
      local h = height(t)
      if card then return math.min(h / 2, t.down and R.medium or R.large), 0, t.down and "down" or "rest" end
      if t.down then return math.min(h / 2, R.small), 0.35, "down" end
      if toggle and t.checked then return math.min(h / 2, h * 0.3), 0, "checked" end
      return h / 2, 0, "rest"
    end
    local weight = 500
    local content
    local shown = spec.label
    local function plain(text)
      local out = {}
      for _, run in ipairs(press.mnemonic(text)) do out[#out + 1] = type(run) == "table" and run.text or run end
      return table.concat(out)
    end
    if spec.use_underline and spec.label ~= nil then
      shown = function()
        local text = tostring(get(spec.label) or "")
        return get(spec.use_underline) and plain(text) or text
      end
    end
    local ins = type(spec.insets) == "table" and spec.insets or {}
    local ins_l, ins_r = ins.left or ins[1] or 0, ins.right or ins[3] or 0
    if spec.child then
      local child = spec.child
      card = not draw.set_content_ink(child, ink)
      content = ui.Item { width = spec.width or function() return (child.layout_width or 0) + 24 + ins_l + ins_r end,
        height = function() return height(t) end,
        ui.Item { anchors = { fill = true, left_margin = ins_l, right_margin = ins_r }, child } }
    elseif icon_only then
      local glyph = titlebutton and 16 or math.max(18, math.min(24, math.floor(height(t) * 0.55)))
      content = ui.Item { width = spec.width or function() return titlebutton and 24 or height(t) end,
        height = function() return titlebutton and 24 or height(t) end,
        draw.icon(spec.icon, glyph, ink, { anchors = { center_in = true },
          fill = toggle and function() return t.checked == true end or nil }) }
    else
      local side = has(spec, "pill") and 32 or 18
      content = caption { width = spec.width, height = function() return height(t) end, gap = 8, left = side + ins_l,
        right = side + ins_r,
        before = spec.icon and { draw.icon(spec.icon, 18, ink) } or {},
        measure = draw.text { text = shown or "", font_weight = weight, opacity = 0 },
        label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
        label = function(w)
          return draw.text { text = shown or "", width = w, font_weight = weight, color = ink, elide = "right" }
        end }
    end
    if spec.loading then
      local inner = content
      inner.opacity = function() return get(spec.loading) and 0 or 1 end
      if inner.anchors == nil then inner.anchors = { center_in = true } end
      content = ui.Item { width = spec.width or function() return inner.layout_width or 0 end,
        height = function() return height(t) end, inner,
        draw.motion.busy(18, ink, { anchors = { center_in = true },
          active = function() return get(spec.loading) == true end,
          visible = function() return get(spec.loading) == true end }) }
    end
    local function layer(a) return function() return fade(ink(), a) end end
    local plate = draw.surface { anchors = titlebutton and { center_in = true } or { fill = true },
      width = titlebutton and 24 or nil, height = titlebutton and 24 or nil, t = t, control = node, size = "full",
      radius = corners == nil and height(t) / 2 or nil,
      fill = tone.plate, fill_motion = effects, focus = true, motion = effects,
      states = { hover = layer(0.08), checked = toggle and function()
        local p = P()
        return card and p.accent_soft or p.accent_fill
      end or nil },
      border = { width = function() return (tone.outlined or tone.raised or P().strong) and 1 or 0 end,
        color = function() local p = P() return p.strong and p.ink or p.line_strong end },
      }
    if corners ~= nil then
      for _, l in pairs(draw.surface_of(plate).layers) do
        for i, key in ipairs { "top_left_radius", "top_right_radius", "bottom_right_radius", "bottom_left_radius" } do
          l[key] = function() local c = get(corners) return type(c) == "table" and (c[i] or 0) or height(t) / 2 end
        end
      end
    else
      morph(plate, shape)
    end
    local blob = draw.motion.press(t, function() return (shape()) end, layer(0.12), function() return fade(ink(), 0) end)
    return {
      background = ui.Item { anchors = { fill = true }, plate, not titlebutton and blob or nil },
      content = content,
    }
  end

  --- GtkSwitch, M3's: a pill track, outlined in the surface's top tone off
  --- and the primary on, and a handle that rides it on the spatial spring,
  --- a 16 px dot off, 24 px on and 28 px while held, squashing as it goes.
  local function switch(t)
    local TW, TH = 52, 32
    local function oy() return math.floor((height(t) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local function on() return t.checked ~= (t.mirrored == true) end
    local function K() if t.down then return 28 end return t.checked and 24 or 16 end
    local track = draw.surface { x = ox, y = oy, width = TW, height = TH, size = "full", t = t,
      fill = function() local p = P() return t.checked and p.accent_fill or p.highest end, fill_motion = effects,
      states = { hover = function() local p = P() return fade(t.checked and p.accent_ink or p.ink, 0.08) end },
      motion = effects,
      border = { width = function() return t.checked and 0 or 2 end, color = function() return P().ink_dim end } }
    local handle = draw.surface { size = "full", z = 1,
      x = function() local k = K() return ox() + (on() and TW - TH / 2 or TH / 2) - k / 2 end,
      y = function() return oy() + (TH - K()) / 2 end, width = K, height = K,
      behavior = { x = spatial, y = spatial, width = spatial, height = spatial },
      stretch = draw.motion.stretch("knob"),
      fill = function()
        local p = P()
        if t.checked then return p.accent_ink end
        return t.hovered and p.ink or p.ink_dim
      end, fill_motion = effects }
    return { background = track, indicator = handle, badge = draw.ring(t, TH / 2, "full") }
  end

  --- GtkCheckButton, M3's: an 18 px box with a 2 px edge off, the primary
  --- with a tick (a dash when partial) on, that blooms from two thirds past
  --- its size as it is checked and shrinks a little while held, over a
  --- 40 px disc of the state layer; in a `group`, a radio's ring and dot.
  local function check_button(t, spec)
    local radio = spec.group ~= nil
    local B = radio and 20 or 18
    local function on() return t.checked or (not radio and t.partial) end
    local function top() return math.floor((height(t) - 40) / 2) end
    local function tint() local p = P() return on() and p.accent_fill or p.ink end
    local halo = draw.surface { width = 40, height = 40, size = "full", t = t,
      states = { hover = function() return fade(tint(), 0.08) end, press = function() return fade(tint(), 0.12) end },
      motion = effects }
    local box = draw.surface { anchors = { center_in = true }, width = B, height = B, size = radio and "full" or "small",
      radius = radio and B / 2 or 3,
      fill = function() local p = P() return (on() and not radio) and p.accent_fill or fade(p.ink, 0) end,
      fill_motion = effects,
      border = { width = function() return (on() and not radio) and 0 or 2 end,
        color = function() local p = P() return on() and p.accent_fill or p.ink_dim end },
      scale = function() return t.down and 0.85 or 1 end, behavior = { scale = snappy } }
    local mark
    if radio then
      mark = draw.surface { anchors = { center_in = true }, width = 10, height = 10, size = "full",
        fill = function() return P().accent_fill end,
        scale = function() return t.checked and 1 or 0 end, behavior = { scale = spatial } }
    else
      mark = draw.icon(function() return t.partial and "remove" or "check" end, 16, function() return P().accent_ink end,
        { anchors = { center_in = true }, font_weight = 700,
          opacity = function() return on() and 1 or 0 end, behavior = { opacity = effects } })
    end
    local holder = ui.Item { x = -8, y = top, width = 40, height = 40, halo,
      ui.Item { anchors = { fill = true }, box, mark } }
    local was = on() == true
    morf.effect("material.check.bloom." .. tostring(holder), function()
      local now = on() == true
      if now and not was and not theme.reduced then
        local d = theme.duration.normal + theme.duration.small
        morf.animation.play { { node = box, property = "scale", duration = d, keyframes = {
          { at = 0, value = 0.65 }, { at = 0.55, value = 1.16, easing = theme.ease.decelerate },
          { at = 1, value = 1, easing = theme.ease.spatial } } } }
      end
      was = now
    end, { owner = holder })
    local slots = { background = holder, badge = draw.ring(t, radio and 12 or 6, radio and "full" or "small") }
    if spec.label then
      slots.content = ui.Row { gap = 6, align = "center", y = function() return math.floor((height(t) - 26) / 2) end,
        ui.Item { width = 26, height = 26 },
        draw.text { text = spec.label, elide = "right" } }
    end
    return slots
  end

  --- GtkLinkButton: the primary's words, underlined under the pointer.
  local function link_button(t, spec)
    return {
      content = draw.text { anchors = { center_in = true }, text = spec.label or spec.uri or "", font_weight = 500,
        color = function() return P().accent_text end,
        decoration = function() return t.hovered and { line = "under" } or {} end },
      indicator = draw.ring(t, R.small, "small"),
    }
  end

  --- A menu row, M3's: its icon and label over the state layer, the press
  --- a blob; `kind` "check" a tick at the end while on, "radio" a radio; a
  --- `submenu`'s row a chevron at the end.
  local function menu_item(t, spec)
    local left = spec.icon and 44 or 16
    local marked = spec.kind == "check" or spec.kind == "radio"
    local right = (marked or spec.submenu) and 40 or 16
    local liquid = spec.liquid
    local function ink() return P().ink end
    local slots = {
      background = ui.Item { anchors = { fill = true },
        draw.surface { anchors = { fill = true }, size = "small", t = t, motion = effects,
          states = { hover = function() return fade(ink(), 0.08) end },
          on = { hover = function() return not liquid and (t.hovered or t.visual_focus) == true end } },
        draw.motion.press(t, function() return R.small end, function() return fade(ink(), 0.12) end,
          function() return fade(ink(), 0) end) },
      icon = spec.icon and draw.icon(spec.icon, 20, function() return P().ink_dim end,
        { x = 14, anchors = { vertical_center = true } }) or nil,
      label = draw.text { x = left, anchors = { vertical_center = true }, text = spec.label,
        width = function() return math.max(1e-3, t.width - left - right) end, elide = "right", color = ink },
    }
    if liquid then
      morf.effect("material.menu_item.hover." .. tostring(slots.background), function()
        liquid.hover((t.hovered or t.visual_focus) == true)
      end, { owner = slots.background })
    end
    if marked then
      slots.indicator = draw.icon(function()
        if spec.kind == "radio" then return t.checked and "radio_button_checked" or "radio_button_unchecked" end
        return "check"
      end, 20, function() return P().accent_text end,
        { anchors = { right = true, right_margin = 14, vertical_center = true },
          fill = function() return t.checked == true end,
          visible = function() return spec.kind == "radio" or t.checked end })
    elseif spec.submenu then
      slots.indicator = draw.icon("chevron_right", 20, function() return P().ink_dim end,
        { anchors = { right = true, right_margin = 14, vertical_center = true } })
    end
    return slots
  end

  --- AdwTabButton: the count of open tabs in a rounded square.
  local function tab_button(t, spec)
    local slots = button(t, { widget = "button", variant = "flat", width = spec.width })
    slots.content = ui.Item { anchors = { center_in = true }, width = 18, height = 18,
      draw.surface { anchors = { fill = true }, size = "small", radius = 5,
        border = { width = 2, color = function() return P().accent_text end } },
      draw.text { anchors = { center_in = true }, font_size = 10, font_weight = 700,
        color = function() return P().accent_text end,
        text = function() local n = tonumber(get(spec.count)) or 0 return n > 99 and ":)" or tostring(n) end },
      draw.surface { x = 13, y = -3, width = 8, height = 8, size = "full",
        fill = function() return P().bad or P().accent_fill end,
        visible = function() return get(spec.needs_attention) == true end } }
    return slots
  end

  local DRAW = { switch = switch, check_button = check_button, link_button = link_button, menu_item = menu_item,
    tab_button = tab_button }

  function S.Press(t, spec, node)
    return (DRAW[spec.widget] or button)(t, spec, node)
  end

  -- A boxed list's row takes the press as a blob, as a button does.
  local row = S.action_row
  function S.action_row(t, spec, ...)
    return require("lib.kit.feedback").badge(t, row(t, spec, ...), draw.motion)
  end
end
