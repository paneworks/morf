-- The tsugumori skin's presses, halo's Tsugumori, each ground a surface
-- (draw.surface) cut by the shape tokens: chamfered buttons on the panel
-- ground edged in the primary's tint, the primary itself for a suggested
-- action, a hatched start for a destructive one, a lit bar on what is on.
-- Under the pointer a control wears the reticle -- brackets that travel out
-- to its corners, a glint, a wash -- and a press covers it from where it
-- went down under a flash (skins.tsugumori.motion), built when first
-- reached. A switch is a chamfered block with two grooves that snaps
-- across a trough with cut status pips; a check a chamfered square that
-- locks. Every other press is the parent's, under the same reticle.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get = theme.P, draw.fade, draw.get
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption
  local function eased(steps)
    if theme.reduced then return { duration = 0 } end
    return { duration = theme.duration.small, easing = fx.stepped(steps or 2) }
  end
  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end

  local KEYS = { "tl", "tr", "br", "bl" }
  local function inset_lr(v)
    if type(v) == "table" then return v.left or v[1] or 0, v.right or v[3] or 0 end
    if type(v) == "number" then return v, v end
    return 0, 0
  end
  local function plain_of(runs)
    local out = {}
    for _, run in ipairs(runs) do out[#out + 1] = type(run) == "table" and run.text or run end
    return table.concat(out)
  end
  local function corner_at(corners, idx)
    return function()
      local c = get(corners)
      if type(c) ~= "table" then return 0 end
      local v = c[KEYS[idx]]
      if v == nil then v = c[idx] end
      return v == nil and 0 or get(v)
    end
  end

  -- A button's ground, edge and ink, pressed when `down`.
  local function look(t, spec, down)
    local p = P()
    local on = t.checked == true
    if has(spec, "titlebutton") then
      if down then return p.accent_soft, p.accent_fill, p.accent_soft_ink end
      if t.hovered or t.visual_focus then return p.hover, p.accent_fill, p.accent_text end
      return p.surface_side, p.line_strong, p.ink
    end
    if has(spec, "suggested") or has(spec, "opaque") then
      local g = get(spec.color) or p.accent_fill
      if type(g) == "string" then g = morf.color(g) end
      return down and g:mix(p.ink, 0.15) or g, g, p.accent_ink
    end
    if has(spec, "destructive") then return fade(p.bad, down and 0.2 or 0.08), fade(p.bad, 0.5), p.bad_text end
    if down then return p.accent_soft, p.accent_fill, p.accent_soft_ink end
    if on then return p.accent_soft, p.accent_fill, p.accent_soft_ink end
    if has(spec, "flat") then
      return t.hovered and p.hover or fade(p.ink, 0), t.hovered and p.line_strong or fade(p.ink, 0), p.accent_text
    end
    return p.surface_side, (t.hovered or t.visual_focus) and p.accent_fill
      or (p.strong and p.border or p.line_strong), p.ink
  end
  -- The reticle's ink and wash on this button.
  local function reticle_ink(spec)
    return function()
      local p = P()
      if has(spec, "suggested") or has(spec, "opaque") then return p.accent_fill:mix(p.ink, 0.65) end
      if has(spec, "destructive") then return p.bad end
      return p.accent_fill
    end
  end
  local function reticle_wash(spec)
    return function()
      local p = P()
      if has(spec, "suggested") or has(spec, "opaque") then return p.accent_ink end
      if has(spec, "destructive") then return p.bad end
      return p.accent_fill
    end
  end

  --- A lit bar of the primary `width` px wide down the start of a control,
  --- glowing, shown while `on()`.
  local function lit_bar(on, width)
    return ui.Sdf(draw.edged { anchors = { left = true, top = true, bottom = true }, width = 12, visible = on,
      fill_color = function() return P().accent_fill end, glow_color = function() return P().accent_fill:alpha(0.6) end,
      glow_radius = 6, ui.SdfShape { shape = "box", x = 0, width = width, anchors = { top = true, bottom = true } } })
  end

  local function button(t, spec, node)
    local titlebutton = has(spec, "titlebutton")
    local corners
    if not titlebutton and spec.corners ~= nil then
      corners = {}
      for i = 1, 4 do corners[i] = corner_at(spec.corners, i) end
    end
    local function ground() local g = look(t, spec, false) return g end
    local function edge() local _, e = look(t, spec, false) return e end
    local function ink() local _, _, i = look(t, spec, t.down) return i end
    local icon_only = spec.icon and not spec.label
    local il, ir = inset_lr(spec.insets)
    local content
    if spec.child then
      local child = spec.child
      if draw.set_content_ink then draw.set_content_ink(child, ink) end
      content = ui.Item {
        width = spec.width or function() return (child.layout_width or 0) + 20 + il + ir end,
        height = function() return height(t) end,
        (il ~= 0 or ir ~= 0) and ui.Item { anchors = { fill = true, left_margin = il, right_margin = ir }, child } or child,
      }
    elseif icon_only then
      content = ui.Item {
        width = spec.width or function() return math.max(height(t), 34) end,
        height = function() return height(t) end,
        draw.icon(spec.icon, 16, ink, { anchors = { center_in = true } }),
      }
    else
      local shown, runs = spec.label, nil
      if spec.use_underline then
        if type(spec.label) == "function" or type(spec.use_underline) == "function" then
          runs = function()
            local s = tostring(get(spec.label) or "")
            return get(spec.use_underline) and press.mnemonic(s) or { s }
          end
          shown = function()
            local s = tostring(get(spec.label) or "")
            return get(spec.use_underline) and plain_of(press.mnemonic(s)) or s
          end
        elseif type(spec.label) == "string" then
          runs = press.mnemonic(spec.label)
          shown = plain_of(runs)
        end
      end
      local weight = (has(spec, "suggested") or has(spec, "opaque")) and 500 or 400
      content = caption { width = spec.width, height = function() return height(t) end, gap = 6,
        left = 12 + il, right = 12 + ir,
        before = spec.icon and { draw.icon(spec.icon, 14, ink) } or {},
        measure = draw.text { text = shown or "", font_weight = weight, opacity = 0 },
        label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
        label = function(w)
          if runs then return draw.text { spans = runs, width = w, font_weight = weight, color = ink, elide = "right" } end
          return draw.text { text = spec.label or "", width = w, font_weight = weight, color = ink, elide = "right" }
        end }
    end
    if spec.loading then
      local inner = content
      inner.opacity = function() return get(spec.loading) and 0 or 1 end
      content = ui.Item {
        width = spec.width or function() return inner.layout_width or 0 end,
        height = function() return height(t) end,
        inner,
        draw.motion.busy(16, ink, { anchors = { center_in = true },
          active = function() return get(spec.loading) == true end,
          visible = function() return get(spec.loading) == true end }),
      }
    end
    local plate = draw.surface { anchors = titlebutton and { center_in = true } or { fill = true },
      width = titlebutton and 24 or nil, height = titlebutton and 24 or nil, size = "small", t = t, control = node,
      radius = corners, fill = ground, fill_motion = eased(), focus = true,
      border = { width = function() return P().strong and 2 or 1 end, color = edge } }
    if titlebutton then return { background = plate, content = content } end
    local radius = corners and function() return 0 end or function() return draw.corner("small").radius end
    local ground_node = ui.Item { anchors = { fill = true }, plate,
      draw.motion.press(t, radius, function() local g = look(t, spec, true) return g end, ground) }
    if has(spec, "destructive") then
      ui.reparent(ui.Item { width = 6, anchors = { left = true, top = true, bottom = true }, clip = true,
        ui.Path { width = 6, height = function() return height(t) end,
          view_box = function() return { 0, 0, 6, height(t) } end, d = function() return fx.hatch(6, height(t)) end,
          fill_color = function() return P().bad end } }, ground_node)
    end
    if spec.checkable or spec.widget == "toggle_button" then
      ui.reparent(lit_bar(function() return t.checked == true and not has(spec, "suggested") end, 3), ground_node)
    end
    local ink_of, wash_of = reticle_ink(spec), reticle_wash(spec)
    return {
      background = ground_node,
      content = content,
      badge = function() return draw.motion.feedback(t, { ink = ink_of, wash = wash_of }) end,
    }
  end

  --- GtkSwitch: a chamfered trough, the primary while on, with its status
  --- pips cut through it, and a chamfered block grooved twice that snaps
  --- across.
  local function switch(t, _, node)
    local TW, TH, K = 44, 22, 14
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local function on() return t.checked ~= (t.mirrored == true) end
    local trough = draw.surface { x = ox, y = oy, width = TW, height = TH, size = "small", t = t, control = node,
      focus = true, fill_motion = eased(),
      fill = function()
        local p = P()
        if t.checked then return p.accent_fill end
        return t.hovered and p.hover or p.surface_side
      end,
      border = { width = 1, color = function()
        local p = P()
        return (t.checked or t.hovered) and p.accent_fill or p.line_strong
      end } }
    local field = draw.surface_of(trough).field
    local pip = { opacity = function() return on() and 1 or 0 end, behavior = { opacity = eased() } }
    ui.reparent(ui.SdfShape { shape = "box", operation = "subtract", x = 10, y = math.floor(TH / 2) - 3, width = 2,
      height = 6, opacity = pip.opacity, behavior = pip.behavior }, field)
    ui.reparent(ui.SdfShape { shape = "box", operation = "subtract", x = TW - 13, y = math.floor(TH / 2) - 2, width = 4,
      height = 4, opacity = function() return on() and 0 or 1 end, behavior = pip.behavior }, field)
    local knob = ui.Item { width = K, height = K,
      ui.Sdf(draw.edged { anchors = { fill = true },
        fill_color = function() local p = P() return t.checked and p.accent_ink or p.ink_dim end,
        behavior = { fill_color = eased() },
        draw.box({ anchors = { fill = true } }, "small"),
        ui.SdfShape { shape = "box", operation = "subtract", x = 5, y = 4, width = 1, height = 6 },
        ui.SdfShape { shape = "box", operation = "subtract", x = 8, y = 4, width = 1, height = 6 } }) }
    local was, running
    morf.effect("tsugumori.switch." .. tostring(knob), function()
      local x, y = ox() + (on() and (TW - K - 4) or 4), oy() + (TH - K) / 2
      knob.y = y
      if running then running:stop() running = nil end
      local d = theme.motion.duration_normal or 0
      if was == nil or was == on() or d <= 0 then knob.x = x
      else running = morf.animation.play { { node = knob, property = "x", to = x, duration = d, easing = fx.SNAP } } end
      was = on()
    end, { owner = knob })
    return {
      background = ui.Item { anchors = { fill = true }, trough },
      indicator = knob,
      badge = function() return fx.reticle(t, function() return P().accent_fill end) end,
    }
  end

  --- GtkCheckButton: a chamfered square edged in the primary's tint that
  --- fills with the primary as it is checked, its tick snapping in; a
  --- radio's mark is a chamfered block.
  local function check_button(t, spec, node)
    local radio = spec.group ~= nil
    local S0 = 16
    local function on() return t.checked or (not radio and t.partial) end
    local pop = theme.reduced and { duration = 0 } or { duration = theme.duration.normal, easing = fx.SNAP }
    local box = ui.Item { x = 4, width = S0, height = S0,
      y = function() return math.floor((((t.height and t.height > 0) and t.height or 24) - S0) / 2) end,
      draw.surface { anchors = { fill = true }, size = "small", t = t, control = node, focus = true,
        fill_motion = eased(),
        fill = function()
          local p = P()
          if on() then return p.accent_fill end
          return t.hovered and p.hover or fade(p.ink, 0)
        end,
        border = { width = 1, color = function() local p = P() return (on() or t.hovered) and p.accent_fill or p.line_strong end } } }
    local mark
    if radio then
      mark = draw.surface { anchors = { center_in = true }, width = 8, height = 8, size = "small", radius = 2,
        fill = function() return P().accent_ink end,
        scale = function() return t.checked and 1 or 0 end, behavior = { scale = pop } }
    else
      mark = draw.icon(function() return t.partial and "remove" or "check" end, 14, function() return P().accent_ink end,
        { anchors = { center_in = true }, opacity = function() return on() and 1 or 0 end,
          scale = function() return on() and 1 or 0.4 end, behavior = { opacity = eased(), scale = pop } })
    end
    ui.reparent(mark, box)
    local slots = { background = box, badge = function() return fx.reticle(t, function() return P().accent_fill end) end }
    if spec.label then
      slots.content = ui.Row { gap = 6, align = "center", ui.Item { width = 24, height = 24 },
        draw.text { text = spec.label, elide = "right" } }
    end
    return slots
  end

  local DRAW = { switch = switch, check_button = check_button }

  function S.Press(t, spec, node)
    local look_of = DRAW[spec.widget]
    if look_of then return look_of(t, spec, node) end
    if spec.widget == nil or spec.widget == "button" or spec.widget == "toggle_button" then
      if not has(spec, "osd") and not has(spec, "toast") then return button(t, spec, node) end
    end
    return require("lib.kit.feedback").badge(t, parent(t, spec, node), draw.motion)
  end
end
