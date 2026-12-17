-- The pixel skin's presses, halo's Pixel: square-cornered buttons on the
-- panel ground edged in the strong line, the ink's select tone and edge
-- under the pointer, the ink itself for a suggested action, all changing
-- tone in three steps; a press sinks the whole button 2 px in two, and
-- its icon taps as the pointer comes over. Specks of ink light round the
-- pointer and shimmer; a press sweeps a checker scan and drops pixels out
-- of the foot (skins.pixel.fx), built when first reached. A switch is a block that steps across its trough, a check a
-- square that fills with a pixel tick. Every other press is the parent's,
-- under the same specks and scan (feedback).
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local R = theme.radius
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption
  local function stepped(ms, n) return theme.reduced and { duration = 0 } or { duration = ms, easing = fx.steps(n) } end
  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end

  -- A button's ground, edge and ink at rest, under the pointer (`hot`) and
  -- pressed (`down`).
  local function look(t, spec)
    local p = P()
    local hot, down, on = t.hovered or t.visual_focus, t.down, t.checked == true
    if has(spec, "suggested") or has(spec, "opaque") then
      local g = get(spec.color) or p.accent_fill
      if down then g = g:mix(p.ink, 0.22) elseif hot then g = g:mix(p.ink, 0.1) end
      return g, g, p.accent_ink
    end
    if has(spec, "destructive") then
      return fade(p.bad, down and 0.24 or (hot and 0.16 or 0.08)), fade(p.bad, 0.5), p.bad_text
    end
    if on then return down and p.accent_soft:mix(p.accent_fill, 0.15) or p.accent_soft, p.line_strong, p.accent_soft_ink end
    if has(spec, "flat") then
      if down then return p.hover:mix(p.accent_fill, 0.1), p.accent_fill, p.accent_text end
      if hot then return p.hover, p.line_strong, p.accent_text end
      return fade(p.ink, 0), fade(p.ink, 0), p.accent_text
    end
    if down then return p.accent_soft:mix(p.accent_fill, 0.12), p.accent_fill, p.accent_text end
    if hot then return p.accent_soft, p.accent_fill, p.accent_text end
    return p.surface_side, p.line_strong, p.ink
  end
  -- What the pointer and a press raise, in the ink they show on this button.
  local function feedback_ink(spec)
    return function()
      local p = P()
      if has(spec, "suggested") or has(spec, "opaque") then return p.accent_ink end
      if has(spec, "destructive") then return p.bad end
      return p.accent_fill
    end
  end

  local function button(t, spec)
    local function radius() return has(spec, "circular") and math.min(height(t) / 2, R.large) or R.small end
    local function ground() local g = look(t, spec) return g end
    local function edge() local _, e = look(t, spec) return e end
    local function ink() local _, _, i = look(t, spec) return i end
    local icon_only = spec.icon and not spec.label
    local content, glyph
    if spec.child then
      content = ui.Item { width = spec.width, height = function() return height(t) end, spec.child }
    elseif icon_only then
      glyph = draw.icon(spec.icon, 16, ink)
      content = ui.Item { width = 16, height = 16, anchors = { center_in = true }, glyph }
    else
      glyph = spec.icon and draw.icon(spec.icon, 14, ink) or nil
      local shown, runs = spec.label, nil
      if spec.use_underline and type(spec.label) == "string" then
        runs = press.mnemonic(spec.label)
        local plain = {}
        for _, run in ipairs(runs) do plain[#plain + 1] = type(run) == "table" and run.text or run end
        shown = table.concat(plain)
      end
      content = caption { width = spec.width, height = function() return height(t) end, gap = 6, left = 12, right = 12,
        before = glyph and { glyph } or {},
        measure = draw.text { text = shown or "", font_weight = 500, opacity = 0 },
        label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
        label = function(w)
          if runs then return draw.text { spans = runs, width = w, font_weight = 500, color = ink, elide = "right" } end
          return draw.text { text = spec.label or "", width = w, font_weight = 500, color = ink, elide = "right" }
        end }
    end
    local face = content
    local sunk, sinking, tapping, lit = { face }, nil, nil, false
    morf.effect("pixel.button.sink." .. tostring(face), function()
      local down = t.down == true
      if sinking then sinking:stop() sinking = nil end
      if theme.reduced then for _, n in ipairs(sunk) do n.translate_y = down and 2 or 0 end return end
      local tracks = {}
      for _, n in ipairs(sunk) do
        tracks[#tracks + 1] = { node = n, property = "translate_y", to = down and 2 or 0, duration = 100,
          easing = fx.steps(2) }
      end
      sinking = morf.animation.play { { parallel = tracks }, on_finished = function() sinking = nil end }
    end, { owner = face })
    local function sink(node)
      node.translate_y = t.down == true and 2 or 0
      sunk[#sunk + 1] = node
      return node
    end
    if glyph then
      morf.effect("pixel.button.tap." .. tostring(glyph), function()
        local on = (t.hovered == true or t.visual_focus == true) and t.enabled ~= false
        if on == lit then return end
        lit = on
        if not on or theme.reduced then return end
        if tapping then tapping:stop() end
        tapping = morf.animation.play { { node = glyph, property = "translate_y", duration = 280, keyframes = fx.TAP },
          on_finished = function() tapping = nil end }
      end, { owner = glyph })
    end
    if spec.loading then
      content.visible = function() return not get(spec.loading) end
      content = ui.Item { anchors = { fill = true }, content,
        draw.motion.busy(16, ink, { anchors = { center_in = true }, visible = function() return get(spec.loading) == true end }) }
    end
    local plate = ui.Rect { anchors = { fill = true }, radius = radius, color = ground, border_width = 1,
      border_color = edge, behavior = { color = stepped(140, 3), border_color = stepped(140, 3) } }
    local ink_of = feedback_ink(spec)
    return {
      background = sink(plate),
      content = content,
      indicator = ring(t, radius),
      badge = function()
        return sink(draw.motion.feedback(t, { ink = ink_of }))
      end,
    }
  end

  --- GtkSwitch: a square-cornered trough, the panel off and the ink on, and
  --- a block that steps across it in four.
  local function switch(t)
    local TW, TH, K = 44, 24, 16
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local knob = ui.Rect { width = K, height = K, radius = 2,
      color = function() local p = P() return t.checked and p.accent_ink or p.line_strong end,
      behavior = { color = stepped(140, 3) } }
    local was, running
    morf.effect("pixel.switch." .. tostring(knob), function()
      local on = t.checked ~= (t.mirrored == true)
      local x, y = ox() + (on and (TW - K - 4) or 4), oy() + (TH - K) / 2
      knob.y = y
      if running then running:stop() running = nil end
      if was == nil or was == on or theme.reduced then knob.x = x
      else running = morf.animation.play { { node = knob, property = "x", to = x, duration = 160, easing = fx.steps(4) } } end
      was = on
    end, { owner = knob })
    return {
      background = ui.Rect { x = ox, y = oy, width = TW, height = TH, radius = R.toggle or 3, border_width = 1,
        color = function()
          local p = P()
          if t.checked then return t.hovered and p.accent_fill:mix(p.ink, 0.1) or p.accent_fill end
          return t.hovered and p.accent_soft or p.field or p.surface_side
        end,
        border_color = function() local p = P() return t.checked and p.accent_fill or p.line_strong end,
        behavior = { color = stepped(140, 3), border_color = stepped(140, 3) } },
      indicator = ui.Item { anchors = { fill = true }, knob },
      badge = ring(t, 3),
    }
  end

  -- A tick drawn in 2 px blocks on a 12 px cell, and a dash.
  local TICK = "M1 6h2v2H1zM3 8h2v2H3zM5 6h2v2H5zM7 4h2v2H7zM9 2h2v2H9z"
  local DASH = "M2 5h8v2H2z"

  --- GtkCheckButton: a square edged in the strong line that fills with the
  --- ink in three steps and shows a pixel tick; a radio's mark is a block.
  local function check_button(t, spec)
    local radio = spec.group ~= nil
    local S0 = 16
    local function on() return t.checked or (not radio and t.partial) end
    local box = ui.Item { x = 4, width = S0, height = S0,
      y = function() return math.floor((((t.height and t.height > 0) and t.height or 24) - S0) / 2) end,
      ui.Rect { anchors = { fill = true }, radius = radio and 4 or 2, border_width = 2,
        color = function()
          local p = P()
          if on() then return p.accent_fill end
          return t.hovered and p.accent_soft or fade(p.ink, 0)
        end,
        border_color = function() local p = P() return (on() or t.hovered) and p.accent_fill or p.line_strong end,
        behavior = { color = stepped(140, 3), border_color = stepped(140, 3) } } }
    local mark
    if radio then
      mark = ui.Rect { anchors = { center_in = true }, width = 6, height = 6, color = function() return P().accent_ink end,
        opacity = function() return t.checked and 1 or 0 end, behavior = { opacity = stepped(120, 3) } }
    else
      mark = ui.Path { x = 2, y = 2, width = 12, height = 12, view_box = { 0, 0, 12, 12 },
        d = function() return t.partial and DASH or TICK end, fill_color = function() return P().accent_ink end,
        opacity = function() return on() and 1 or 0 end, behavior = { opacity = stepped(120, 3) } }
    end
    ui.reparent(mark, box)
    local slots = { background = box, badge = ring(t, 4) }
    if spec.label then
      slots.content = ui.Row { gap = 6, align = "center", ui.Item { width = 24, height = 24 },
        draw.text { text = spec.label, elide = "right" } }
    end
    return slots
  end

  local DRAW = { switch = switch, check_button = check_button }

  function S.Press(t, spec)
    local look_of = DRAW[spec.widget]
    if look_of then return look_of(t, spec) end
    if spec.widget == nil or spec.widget == "button" or spec.widget == "toggle_button" then
      if not has(spec, "osd") and not has(spec, "titlebutton") and not has(spec, "toast") then return button(t, spec) end
    end
    return require("lib.kit.feedback").badge(t, parent(t, spec), draw.motion)
  end
end
