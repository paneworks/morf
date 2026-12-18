-- The default kit's Press skin, in the Adwaita manner: grey buttons that
-- darken under the pointer, the accent for a suggested action, red ink on
-- a red tint for a destructive one, flat buttons that show only a wash,
-- raised ones on their shade, pills and circles, osd buttons dark and
-- translucent; switches with a white knob, accent-filled checks and
-- radios, menu rows with their marks. The behaviour is the archetype's.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local R = theme.radius
  local X = theme.extra or {}
  local get, quick, ring = draw.get, draw.quick, draw.ring
  local has = require("lib.kit.archetypes.press").has
  local caption = require("lib.kit.archetypes.press").caption

  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end

  --- GtkButton, by its classes; a toggle button is one that stays checked.
  --- `use_underline` underlines the letter after an underscore; `child` (a
  --- node, button_content's) is drawn in place of the icon and label.
  local function button(t, spec)
    local suggested, destructive, opaque = has(spec, "suggested"), has(spec, "destructive"), has(spec, "opaque")
    local flat, raised, osd = has(spec, "flat"), has(spec, "raised"), has(spec, "osd")
    local round = has(spec, "pill") or has(spec, "circular")
    local titlebutton = has(spec, "titlebutton")
    local on_toast = has(spec, "toast")
    local tinted = has(spec, "tinted") or (destructive and not opaque and X.destructive_tint ~= false)
    local filled = (suggested or destructive or opaque) and not tinted
    local icon_only = spec.icon and not spec.label
    local function radius()
      if R.small == 0 then return 0 end
      return round and height(t) / 2 or (has(spec, "response") and R.large or R.small)
    end
    local corners = spec.corners
    local function corner(i)
      return function()
        local c = get(corners)
        if type(c) == "table" then return c[i] or 0 end
        return radius()
      end
    end
    local function fill()
      local p = P()
      if destructive then return p.destructive_bg end
      if opaque then return get(spec.color) or p.accent_bg end
      return p.accent_bg
    end
    local function ink()
      local p = P()
      if filled then return get(spec.ink) or (destructive and p.destructive_fg or p.accent_fg) end
      if tinted then return destructive and p.destructive or p.accent end
      if osd then return morf.color("#ffffff") end
      if on_toast then return p.toast_fg or p.ink_inverse or morf.color("#ffffff") end
      return get(spec.ink) or p.window_fg
    end
    -- A press pours out from where it went down (draw.motion.press) in place
    -- of the ground's own pressed tone; a title button only changes tone.
    local pouring = not theme.reduced and not titlebutton
    local function ground_of(down)
      local p = P()
      local w = p.wash
      if filled then
        local c = fill()
        if down then return c:mix(p.shade, 0.3) end
        if t.hovered then return c:mix(p.accent_fg, 0.1) end
        return c
      end
      if tinted then
        return fade(destructive and p.destructive or p.accent, down and 0.3 or (t.hovered and 0.2 or 0.15))
      end
      if titlebutton then return fade(p.window_fg, down and 0.3 or (t.hovered and 0.15 or 0.1)) end
      if on_toast then
        local ti = p.toast_fg or p.ink_inverse or morf.color("#ffffff")
        if flat then return fade(ti, down and 0.30 or (t.hovered and 0.18 or 0)) end
        return fade(ti, down and 0.32 or (t.hovered and 0.22 or 0.15))
      end
      if osd then
        if flat then return morf.color("#ffffff"):alpha(down and 0.25 or (t.hovered and 0.15 or 0)) end
        local a = down and 0.9 or (t.hovered and 0.78 or 0.65)
        return morf.color("#000000"):alpha(a)
      end
      if flat then
        if down then return fade(p.window_fg, w.active) end
        if t.checked then return fade(p.window_fg, w.checked) end
        if t.hovered then return fade(p.window_fg, w.hover) end
        return fade(p.window_fg, 0)
      end
      if down then return fade(p.window_fg, w.checked + 0.06) end
      if t.checked then return fade(p.window_fg, w.checked) end
      if t.hovered then return fade(p.window_fg, w.raised_hover) end
      return fade(p.window_fg, w.button)
    end
    local function ground() return ground_of(t.down and not pouring) end
    local function edge()
      local p = P()
      if raised then return 1 end
      if p.strong and (not flat or titlebutton) then return 1 end
      if p.strong and flat and (t.hovered or t.checked) then return 1 end
      return 0
    end
    local weight = 700
    local content
    local press_arch = require("lib.kit.archetypes.press")
    local function plain_of(list)
      local out = {}
      for _, run in ipairs(list) do out[#out + 1] = type(run) == "table" and run.text or run end
      return table.concat(out)
    end
    local shown = spec.label
    if spec.use_underline and spec.label ~= nil then
      if type(spec.label) == "function" or type(spec.use_underline) == "function" then
        shown = function()
          local s = get(spec.label)
          if type(s) ~= "string" then return tostring(s or "") end
          return get(spec.use_underline) and plain_of(press_arch.mnemonic(s)) or s
        end
      elseif type(spec.label) == "string" then
        shown = plain_of(press_arch.mnemonic(spec.label))
      end
    end
    local ins = type(spec.insets) == "table" and spec.insets or {}
    local ins_l, ins_r = ins.left or ins[1] or 0, ins.right or ins[3] or 0
    if spec.child then
      local child = spec.child
      if draw.set_content_ink and spec.child then draw.set_content_ink(spec.child, ink) end
      local inner = (ins_l > 0 or ins_r > 0)
        and ui.Item { anchors = { fill = true, left_margin = ins_l, right_margin = ins_r }, child } or child
      content = ui.Item { width = spec.width or function() return (child.layout_width or 0) + 20 + ins_l + ins_r end,
        height = function() return height(t) end, inner }
    elseif icon_only then
      local glyph = titlebutton and 16 or math.max(16, math.min(24, math.floor(height(t) * 0.5)))
      local icon = draw.icon(spec.icon, glyph, ink, { anchors = { center_in = true } })
      content = titlebutton and icon or ui.Item { width = spec.width or function() return height(t) end,
        height = function() return height(t) end, icon }
    else
      local side = has(spec, "pill") and 32 or (on_toast and 17 or 14)
      content = caption { width = spec.width, height = function() return height(t) end, gap = 6, left = side + ins_l,
        right = side + ins_r,
        before = spec.icon and { draw.icon(spec.icon, 16, ink) } or {},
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
        draw.motion.busy(16, ink, { anchors = { center_in = true },
          active = function() return get(spec.loading) == true end,
          visible = function() return get(spec.loading) == true end }) }
    end
    if titlebutton then
      local tr = R.small == 0 and 0 or (X.halo and X.halo.lines and R.small or 12)
      return {
        background = ui.Rect { anchors = { center_in = true }, width = 24, height = 24, radius = tr, color = ground,
          border_width = edge, border_color = function() return P().border end,
          behavior = { color = quick() } },
        content = content,
        indicator = ring(t, tr),
      }
    end
    local plate_props = { anchors = { fill = true }, color = ground,
      border_width = edge,
      border_color = function()
        local p = P()
        if raised and not p.strong then return fade(p.shade, p.dark and 0.9 or 0.7) end
        return p.border
      end,
      shadow_color = raised and function() return fade(P().shade, 0.45) end or nil,
      shadow_blur = raised and 2 or nil, shadow_offset_y = raised and function() return t.down and 0 or 1 end or nil,
      behavior = { color = quick() } }
    if corners ~= nil then
      plate_props.top_left_radius, plate_props.top_right_radius = corner(1), corner(2)
      plate_props.bottom_right_radius, plate_props.bottom_left_radius = corner(3), corner(4)
    else
      plate_props.radius = radius
    end
    local plate = ui.Rect(plate_props)
    local press_layer
    if pouring then
      if corners ~= nil then
        press_layer = ui.Rect { anchors = { fill = true }, clip = true, color = "transparent",
          top_left_radius = corner(1), top_right_radius = corner(2),
          bottom_right_radius = corner(3), bottom_left_radius = corner(4),
          draw.motion.press(t, function() return 0 end, function() return ground_of(true) end, function() return ground_of(false) end) }
      else
        press_layer = draw.motion.press(t, radius, function() return ground_of(true) end, function() return ground_of(false) end)
      end
    end
    local ring_r = corners ~= nil and { corner(1), corner(2), corner(3), corner(4) } or radius
    return {
      background = pouring and ui.Item { anchors = { fill = true }, plate, press_layer } or plate,
      content = content,
      indicator = ring(t, ring_r),
    }
  end

  --- A switch's white knob as a liquid body (draw.motion.body): flipped, it
  --- pulls out of its end of the trough, thins across it and pools into
  --- the other; moved by the layout alone, it is put there.
  local function knob(t, TW, TH, K, ox, oy)
    local body = draw.motion.body { radius = K / 2, depth = 1,
      color = function() local p = P() return (t.checked and not p.strong) and morf.color("#ffffff") or p.knob end,
      stroke = function() local p = P() return p.strong and p.window_fg or (p.dark and fade(p.shade, 0.5) or p.shade:alpha(0.35)) end }
    local was
    morf.effect("kit.default.switch." .. tostring(body.track), function()
      local on = t.checked ~= (t.mirrored == true)
      local box = { ox() + (on and (TW - K - 2) or 2), oy() + (TH - K) / 2, K, K }
      if was == nil or was == on then body.place(box) else body.go(box, 300) end
      was = on
    end, { owner = body.track })
    return body.node
  end

  --- GtkSwitch: a pill trough, grey off and the accent on, and a white
  --- knob that pours across.
  local function switch(t)
    local TW, TH, K = 46, 26, 22
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    return {
      background = ui.Rect { x = ox, y = oy, width = TW, height = TH, radius = TH / 2,
        color = function()
          local p = P()
          if t.checked then return t.hovered and p.accent_bg:mix(p.accent_fg, 0.1) or p.accent_bg end
          local off = (p.dark and not p.strong) and math.min(p.wash.raised_hover, 0.12) or p.wash.raised_hover
          return fade(p.window_fg, t.hovered and off + (p.dark and 0.03 or 0.05) or off)
        end,
        border_width = function() return P().strong and 1 or 0 end,
        border_color = function() return P().border end,
        behavior = { color = quick() } },
      indicator = knob(t, TW, TH, K, ox, oy),
      badge = ring(t, TH / 2),
    }
  end

  --- GtkCheckButton: a rounded square outlined while off, the accent with a
  --- white tick when checked, a dash when partial; in a `group`, a radio's
  --- ring and dot. Its label after it. The accent is one distance field,
  --- the box cut by a disc: checked, the disc swells from the middle and
  --- the box's edge clips it, so the colour floods in and fills the
  --- corners; unchecked, it drains back to the middle.
  local function check_button(t, spec)
    local radio = spec.group ~= nil
    local S0 = 20
    local sq = R.small == 0
    local R0 = sq and 0 or (radio and S0 / 2 or math.min(6, R.small))
    local function on() return t.checked or (not radio and t.partial) end
    local flood = theme.reduced and { duration = 0 } or { duration = 260, easing = "out_cubic" }
    local box = ui.Item { x = 3, width = S0, height = S0,
      y = function() return math.floor((((t.height and t.height > 0) and t.height or 26) - S0) / 2) end,
      ui.Rect { anchors = { fill = true }, radius = R0,
        color = function()
          local p = P()
          return (t.down and not on()) and fade(p.window_fg, 0.25) or fade(p.window_fg, 0)
        end,
        border_width = 2,
        border_color = function()
          local p = P()
          if p.strong then return fade(p.window_fg, on() and 0 or 1) end
          return fade(p.window_fg, (on() or t.down) and 0 or (t.hovered and 0.2 or 0.15))
        end,
        behavior = { color = quick(), border_color = flood } },
      ui.Sdf { anchors = { fill = true }, blend = 2,
        opacity = function() return on() and 1 or 0 end,
        behavior = { opacity = theme.reduced and { duration = 0 } or { duration = 260, easing = "in_quad" } },
        fill_color = function()
          local p = P()
          return t.hovered and p.accent_bg:mix(p.accent_fg, 0.1) or p.accent_bg
        end,
        ui.SdfShape { shape = "box", anchors = { fill = true }, radius = R0 },
        ui.SdfShape { shape = "circle", operation = "smooth_intersect", anchors = { center_in = true },
          width = function() return on() and S0 * 1.5 or 0 end,
          height = function() return on() and S0 * 1.5 or 0 end,
          behavior = { width = flood, height = flood } } } }
    local mark
    local pop = theme.reduced and { duration = 0 } or draw.spring(520, 26)
    if radio then
      mark = ui.Rect { anchors = { center_in = true }, width = 8, height = 8, radius = sq and 0 or 4,
        color = function() return P().accent_fg end,
        scale = function() return t.checked and 1 or 0 end, behavior = { scale = pop } }
    else
      mark = draw.icon(function() return t.partial and "remove" or "check" end, 14, function() return P().accent_fg end,
        { anchors = { center_in = true }, font_weight = 700,
          opacity = function() return on() and 1 or 0 end,
          scale = function() return on() and 1 or 0.4 end,
          behavior = { opacity = quick(), scale = pop } })
    end
    ui.reparent(mark, box)
    local slots = { background = box, badge = ring(t, sq and 0 or (radio and 12 or math.min(6, R.small))) }
    if spec.label then
      slots.content = ui.Row { gap = 4, align = "center",
        ui.Item { width = 26, height = 26 },
        draw.text { text = spec.label, elide = "right" } }
    end
    return slots
  end

  --- GtkLinkButton: the accent's words, underlined under the pointer.
  local function link_button(t, spec)
    return {
      content = draw.text { anchors = { center_in = true }, text = spec.label or spec.uri or "",
        color = function() return P().accent end,
        decoration = function() return t.hovered and { line = "under" } or {} end },
      indicator = ring(t, R.small),
    }
  end

  --- A GtkPopoverMenu row: its icon and label on a hover wash; `kind`
  --- "check" a tick at the right while on, "radio" a radio mark.
  local function menu_item(t, spec)
    local left = spec.icon and 38 or 12
    local marked = spec.kind == "check" or spec.kind == "radio"
    local right = marked and 36 or 12
    -- In a menu that draws one hover for all its rows, a row says when it
    -- is under the pointer and washes only while pressed.
    local liquid = spec.liquid
    local slots = {
      background = ui.Rect { anchors = { fill = true }, radius = R.small,
        color = function()
          local p = P()
          if t.down then return fade(p.window_fg, p.wash.active) end
          if liquid then return fade(p.window_fg, 0) end
          return (t.hovered or t.visual_focus) and fade(p.window_fg, p.wash.hover) or fade(p.window_fg, 0)
        end, behavior = { color = quick() } },
      icon = spec.icon and draw.icon(spec.icon, 16, function() return P().popover_fg end,
        { x = 12, anchors = { vertical_center = true } }) or nil,
      label = draw.text { x = left, anchors = { vertical_center = true }, text = spec.label,
        width = function() return math.max(1e-3, t.width - left - right) end, elide = "right",
        color = function() return P().popover_fg end },
    }
    if liquid then
      morf.effect("kit.default.menu_item.hover." .. tostring(slots.background), function()
        liquid.hover((t.hovered or t.visual_focus) == true)
      end, { owner = slots.background })
    end
    if marked then
      if spec.kind == "radio" and (R.small == 0 or (X.halo and X.halo.lines)) then
        slots.indicator = ui.Rect { anchors = { right = true, right_margin = 13, vertical_center = true },
          width = 14, height = 14, radius = 0, color = "transparent", border_width = 2,
          border_color = function() return P().popover_fg end,
          ui.Rect { anchors = { center_in = true }, width = 6, height = 6, radius = 0,
            color = function() return P().popover_fg end,
            visible = function() return t.checked end } }
      else
        slots.indicator = draw.icon(function()
          if spec.kind == "radio" then return t.checked and "radio_button_checked" or "radio_button_unchecked" end
          return "check"
        end, 16, function() return P().popover_fg end, { anchors = { right = true, right_margin = 12, vertical_center = true },
          visible = function() return spec.kind == "radio" or t.checked end })
      end
    end
    return slots
  end

  --- AdwTabButton: the count of open tabs in a rounded square.
  local function tab_button(t, spec)
    local slots = button(t, { widget = "button", variant = "flat", width = spec.width })
    local br = math.min(4, R.small)
    slots.content = ui.Item { anchors = { center_in = true }, width = 18, height = 18,
      ui.Rect { anchors = { fill = true }, radius = br, color = "transparent", border_width = 2,
        border_color = function() return P().window_fg end },
      draw.text { anchors = { center_in = true }, font_size = 10, font_weight = 800,
        text = function() local n = tonumber(get(spec.count)) or 0 return n > 99 and ":)" or tostring(n) end },
      ui.Rect { x = 14, y = -4, width = 8, height = 8, radius = br, color = function() return P().accent_bg end,
        visible = function() return get(spec.needs_attention) == true end } }
    return slots
  end

  local DRAW = { switch = switch, check_button = check_button, link_button = link_button, menu_item = menu_item,
    tab_button = tab_button }

  function S.Press(t, spec)
    local look = DRAW[spec.widget]
    if look then return look(t, spec) end
    return button(t, spec)
  end
end
