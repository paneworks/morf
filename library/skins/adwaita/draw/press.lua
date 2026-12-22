-- The adwaita skin's Press drawings, libadwaita's: GtkButton by its style
-- classes on one surface whose tone fades as the stylesheet transitions
-- it, its press the press verb's; GtkSwitch, a 46 by 26 trough and a
-- 20 px slider sliding over 100 ms; GtkCheckButton's 20 px check and
-- radio. Link buttons, menu items and tab buttons are base's (aliases).
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local A = require("skins.adwaita.parts")(theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption
  local base = S.Press
  local BLACK = morf.color("#000006")

  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end
  local function eased() return theme.motion.transition or A.quick() end
  local function focus_ring(t, size, margins, radius)
    return draw.surface { anchors = { fill = true, margins = margins }, z = 50, size = size, radius = radius,
      border = { width = function() return t.visual_focus and 2 or 0 end, color = function() return P().focus end },
      behavior = { stroke_width = eased() } }
  end

  -- currentColor's share in a button's ground: rest, hover, checked,
  -- checked under the pointer, pressed.
  local MIX = {
    normal = { 0.10, 0.15, 0.30, 0.35, 0.30 }, flat = { 0, 0.07, 0.10, 0.13, 0.16 },
    tinted = { 0.15, 0.20, 0.30, 0.35, 0.30 }, title = { 0.10, 0.15, 0.30, 0.35, 0.30 },
  }

  --- GtkButton: `spec.variant` its classes -- suggested, destructive (red
  --- ink on its tint), opaque, flat, pill, circular, osd, toast,
  --- titlebutton -- with `corners` for a linked one, `child` drawn in place of
  --- its icon and label, `loading` a spinner over it.
  local function button(t, spec, node)
    local suggested, destructive, opaque = has(spec, "suggested"), has(spec, "destructive"), has(spec, "opaque")
    local flat, osd, toast, titlebutton = has(spec, "flat"), has(spec, "osd"), has(spec, "toast"), has(spec, "titlebutton")
    local round = has(spec, "pill") or has(spec, "circular")
    local filled = suggested or opaque
    local mix = MIX[(destructive and not opaque) and "tinted" or (titlebutton and "title" or (flat and "flat" or "normal"))]
    local function radius()
      if round then return height(t) / 2 end
      return has(spec, "response") and theme.shape.corner.large.radius or theme.shape.corner.small.radius
    end
    local function ink()
      local p = P()
      if filled then return get(spec.ink) or p.accent_fg end
      if destructive then return p.destructive end
      if osd then return A.white:alpha(0.9) end
      if toast then return A.white end
      return get(spec.ink) or p.window_fg
    end
    -- The ground for a state: `i` an index of MIX's.
    local function tone(i)
      local p = P()
      if filled then
        local c = (opaque and spec.color and morf.color(get(spec.color))) or p.accent_bg
        if i == 5 then return c:mix(BLACK, 0.2) end
        if i == 3 or i == 4 then return c:mix(BLACK, 0.15) end
        return i == 2 and c:mix(p.accent_fg, 0.1) or c
      end
      if osd and not flat then return morf.color("#000000"):alpha(({ 0.65, 0.75, 0.85, 0.85, 0.85 })[i]) end
      local on = (osd or toast) and A.white or (destructive and p.destructive or p.window_fg)
      return fade(on, mix[i] + ((p.strong and i > 1) and 0.05 or 0))
    end
    local function now()
      if t.checked then return tone(t.hovered and 4 or 3) end
      return tone(t.hovered and 2 or 1)
    end
    local content
    local function plain(s)
      local runs = {}
      for _, run in ipairs(press.mnemonic(s)) do runs[#runs + 1] = type(run) == "table" and run.text or run end
      return table.concat(runs)
    end
    local shown = spec.label
    if spec.use_underline and spec.label ~= nil then
      shown = function()
        local s = get(spec.label)
        if type(s) ~= "string" then return tostring(s or "") end
        return get(spec.use_underline) and plain(s) or s
      end
    end
    if spec.child then
      if draw.set_content_ink then draw.set_content_ink(spec.child, ink) end
      content = ui.Item { width = spec.width or function() return (spec.child.layout_width or 0) + 20 end,
        height = function() return height(t) end, spec.child }
    elseif spec.icon and not spec.label then
      local glyph = titlebutton and 16 or math.max(16, math.min(24, math.floor(height(t) * 0.5)))
      local icon = draw.icon(spec.icon, glyph, ink, { anchors = { center_in = true } })
      content = titlebutton and icon or ui.Item { width = spec.width or function() return height(t) end,
        height = function() return height(t) end, icon }
    else
      local pill = has(spec, "pill")
      local side = pill and 32 or (spec.icon and 9 or 17)
      content = caption { width = spec.width, height = function() return height(t) end, gap = 6, left = side,
        right = pill and 32 or 17,
        before = spec.icon and { draw.icon(spec.icon, 16, ink) } or {},
        measure = draw.text { text = shown or "", font_weight = 700, opacity = 0 },
        label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
        label = function(w) return draw.text { text = shown or "", width = w, font_weight = 700, color = ink, elide = "right" } end }
    end
    if spec.loading then
      local inner = content
      inner.opacity = function() return get(spec.loading) and 0 or 1 end
      if inner.anchors == nil then inner.anchors = { center_in = true } end
      content = ui.Item { width = spec.width or function() return inner.layout_width or 0 end,
        height = function() return height(t) end, inner,
        draw.motion.busy(16, ink, { anchors = { center_in = true }, active = function() return get(spec.loading) == true end,
          visible = function() return get(spec.loading) == true end }) }
    end
    local corners = spec.corners
    local function corner(i)
      return function()
        local c = get(corners)
        if type(c) == "table" then return c[i] or 0 end
        return radius()
      end
    end
    local shape = corners ~= nil and { corner(1), corner(2), corner(3), corner(4) } or radius
    local function edge() return (P().strong and (titlebutton or not flat)) and 1 or 0 end
    if titlebutton then
      return { background = draw.surface { anchors = { center_in = true }, width = 24, height = 24, size = "full",
        control = node, fill = now, fill_motion = eased(), border = { width = edge }, focus = function() return t.visual_focus end,
        draw.motion.press(t, function() return 12 end, function() return tone(5) end, now) }, content = content }
    end
    return {
      background = draw.surface { anchors = { fill = true }, control = node, size = round and "full" or "small",
        radius = corners ~= nil and shape or radius, fill = now, fill_motion = eased(),
        border = { width = edge }, focus = function() return t.visual_focus end, behavior = { stroke_color = eased() },
        draw.motion.press(t, corners ~= nil and function() return get(corner(1)) end or radius,
          function() return tone(5) end, now) },
      content = content,
    }
  end

  --- GtkSwitch: the trough currentColor at 15 % (the accent once on), the
  --- slider white over the view, sliding to its end on the switch's curve.
  local function switch(t)
    local W, H, K, PAD = 46, 26, 20, 3
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - W) / 2) end
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - H) / 2) end
    local function right() return (t.checked == true) ~= (t.mirrored == true) end
    local trough = draw.surface { x = ox, y = oy, width = W, height = H, size = "full", fill_motion = eased(),
      fill = function()
        local p = P()
        if t.checked then
          if t.down then return p.accent_bg:mix(BLACK, 0.2) end
          return t.hovered and p.accent_bg:mix(p.accent_fg, 0.1) or p.accent_bg
        end
        local strong = p.strong and 2 or 1
        return fade(p.window_fg, (t.down and 0.25 or (t.hovered and 0.20 or 0.15)) * strong)
      end }
    local slider = draw.surface { width = K, height = K, size = "full",
      x = function() return ox() + (right() and (W - K - PAD) or PAD) end, y = function() return oy() + PAD end,
      fill_motion = eased(), behavior = { x = theme.motion.switch or eased() },
      fill = function()
        local p = P()
        if t.hovered or t.down or p.strong then return A.white end
        return A.white:mix(p.view_bg, 0.2)
      end,
      shadow = { offset_y = 2, blur = 4, color = A.shade(0.2) } }
    return { background = trough, indicator = ui.Item { anchors = { fill = true }, slider },
      badge = ui.Item { x = function() return ox() - 1 end, y = function() return oy() - 1 end, width = W + 2, height = H + 2,
        focus_ring(t, "full", -2) } }
  end

  --- GtkCheckButton's check (or a radio, in a group): 20 px, a 2 px
  --- currentColor 15 % edge unchecked, the accent with its mark once on.
  local function check(t, spec)
    local radio = spec.group ~= nil
    local SIZE = 20
    local function on() return t.checked or (not radio and t.partial) end
    local function y() return math.floor((((t.height and t.height > 0) and t.height or 26) - SIZE) / 2) end
    local mark = radio and draw.surface { anchors = { center_in = true }, width = 6, height = 6, size = "full",
        fill = function() return P().accent_fg end, opacity = function() return t.checked and 1 or 0 end,
        behavior = { opacity = eased() } }
      or draw.icon(function() return t.partial and "remove" or "check" end, 14, function() return P().accent_fg end,
        { anchors = { center_in = true }, opacity = function() return on() and 1 or 0 end, behavior = { opacity = eased() } })
    local box = draw.surface { x = 3, y = y, width = SIZE, height = SIZE, size = radio and "full" or "small",
      radius = not radio and 6 or nil, fill_motion = eased(), behavior = { stroke_color = eased() },
      fill = function()
        local p = P()
        if on() then
          if t.down then return p.accent_bg:mix(BLACK, 0.2) end
          return t.hovered and p.accent_bg:mix(p.accent_fg, 0.1) or p.accent_bg
        end
        return fade(p.window_fg, t.down and 0.15 or (t.hovered and 0.05 or 0))
      end,
      border = { width = 2, color = function()
        local p = P()
        if on() then return fade(p.accent_bg, 0) end
        return fade(p.window_fg, p.strong and 0.5 or 0.15)
      end },
      mark }
    local slots = { background = box, badge = ui.Item { x = 1, y = function() return y() - 2 end, width = SIZE + 4,
      height = SIZE + 4, focus_ring(t, radio and "full" or "small", 0, not radio and 8 or nil) } }
    if spec.label then
      slots.content = ui.Row { gap = 4, align = "center", ui.Item { width = 26, height = 26 },
        draw.text { text = spec.label, elide = "right" } }
    end
    return slots
  end

  --- Every Press: routed by its widget; a link button, a menu item and a
  --- tab button are base's.
  function S.Press(t, spec, node, send)
    local w = spec.widget
    if w == "switch" then return switch(t) end
    if w == "check_button" then return check(t, spec) end
    if w == "link_button" or w == "menu_item" or w == "tab_button" then return base(t, spec, node, send) end
    return button(t, spec, node)
  end
end
