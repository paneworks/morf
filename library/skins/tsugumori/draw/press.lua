-- The tsugumori skin's presses, halo's Tsugumori: square buttons on the
-- panel ground edged in the primary's tint, the primary itself for a
-- suggested action, a hatched start for a destructive one, a lit bar on
-- what is on. Under the pointer a control wears the reticle -- brackets
-- that close in, a glint, a wash -- and a press flashes and sends a beam
-- across (skins.tsugumori.fx), built when first reached. A switch is a
-- square block that snaps across, a check a square that locks. Every other
-- press is the parent's, under the same reticle (feedback).
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption
  local function eased(ms) return theme.reduced and { duration = 0 } or { duration = ms, easing = fx.EASE } end
  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end

  -- A button's ground, edge and ink.
  local function look(t, spec)
    local p = P()
    local down, on = t.down, t.checked == true
    if has(spec, "suggested") or has(spec, "opaque") then
      local g = get(spec.color) or p.accent_fill
      return down and g:mix(p.ink, 0.15) or g, g, p.accent_ink
    end
    if has(spec, "destructive") then return fade(p.bad, 0.08), fade(p.bad, 0.5), p.bad_text end
    if on then return p.accent_soft, p.accent_fill, p.accent_soft_ink end
    if has(spec, "flat") then
      return t.hovered and p.hover or fade(p.ink, 0), t.hovered and p.line_strong or fade(p.ink, 0), p.accent_text
    end
    return p.surface_side, (t.hovered or t.visual_focus) and p.accent_fill or p.line_strong, p.ink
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

  local function button(t, spec)
    local function ground() local g = look(t, spec) return g end
    local function edge() local _, e = look(t, spec) return e end
    local function ink() local _, _, i = look(t, spec) return i end
    local icon_only = spec.icon and not spec.label
    local content
    if spec.child then
      content = ui.Item { width = spec.width, height = function() return height(t) end, spec.child }
    elseif icon_only then
      content = draw.icon(spec.icon, 16, ink, { anchors = { center_in = true } })
    else
      local shown, runs = spec.label, nil
      if spec.use_underline and type(spec.label) == "string" then
        runs = press.mnemonic(spec.label)
        local plain = {}
        for _, run in ipairs(runs) do plain[#plain + 1] = type(run) == "table" and run.text or run end
        shown = table.concat(plain)
      end
      content = caption { width = spec.width, height = function() return height(t) end, gap = 6, left = 12, right = 12,
        before = spec.icon and { draw.icon(spec.icon, 14, ink) } or {},
        measure = draw.text { text = shown or "", font_weight = 400, opacity = 0 },
        label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
        label = function(w)
          if runs then return draw.text { spans = runs, width = w, font_weight = 400, color = ink, elide = "right" } end
          return draw.text { text = spec.label or "", width = w, font_weight = 400, color = ink, elide = "right" }
        end }
    end
    if spec.loading then
      content.visible = function() return not get(spec.loading) end
      content = ui.Item { anchors = { fill = true }, content,
        draw.motion.busy(16, ink, { anchors = { center_in = true }, visible = function() return get(spec.loading) == true end }) }
    end
    local plate = ui.Rect { anchors = { fill = true }, color = ground, border_width = 1, border_color = edge,
      behavior = { color = eased(140), border_color = eased(140) } }
    local ground_node = ui.Item { anchors = { fill = true }, plate }
    if has(spec, "destructive") then
      ui.reparent(ui.Item { width = 6, anchors = { left = true, top = true, bottom = true }, clip = true,
        ui.Path { width = 6, height = function() return height(t) end,
          view_box = function() return { 0, 0, 6, height(t) } end, d = function() return fx.hatch(6, height(t)) end,
          fill_color = function() return P().bad end } }, ground_node)
    end
    ui.reparent(ui.Rect { width = 3, anchors = { top = true, bottom = true, left = true },
      color = function() return P().accent_fill end,
      shadow_color = function() return P().accent_fill:alpha(0.6) end, shadow_blur = 6,
      visible = function() return t.checked == true and not has(spec, "suggested") end }, ground_node)
    local ink_of, wash_of = reticle_ink(spec), reticle_wash(spec)
    return {
      background = ground_node,
      content = content,
      indicator = ring(t, 0),
      badge = function() return draw.motion.feedback(t, { ink = ink_of, wash = wash_of }) end,
    }
  end

  --- GtkSwitch: a square trough, the panel off and the primary on, and a
  --- square block that snaps across.
  local function switch(t)
    local TW, TH, K = 44, 22, 14
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local knob = ui.Rect { width = K, height = K,
      color = function() local p = P() return t.checked and p.accent_ink or p.accent_fill end,
      behavior = { color = eased(140) } }
    local was, running
    morf.effect("tsugumori.switch." .. tostring(knob), function()
      local on = t.checked ~= (t.mirrored == true)
      local x, y = ox() + (on and (TW - K - 4) or 4), oy() + (TH - K) / 2
      knob.y = y
      if running then running:stop() running = nil end
      if was == nil or was == on or theme.reduced then knob.x = x
      else running = morf.animation.play { { node = knob, property = "x", to = x, duration = 260, easing = fx.SNAP } } end
      was = on
    end, { owner = knob })
    local trough = ui.Rect { x = ox, y = oy, width = TW, height = TH, border_width = 1,
      color = function()
        local p = P()
        if t.checked then return p.accent_fill end
        return t.hovered and p.hover or p.surface_side
      end,
      border_color = function() local p = P() return (t.checked or t.hovered) and p.accent_fill or p.line_strong end,
      behavior = { color = eased(140), border_color = eased(140) } }
    return {
      background = ui.Item { anchors = { fill = true }, trough, knob },
      indicator = ring(t, 0),
      badge = function() return fx.reticle(t, function() return P().accent_fill end) end,
    }
  end

  --- GtkCheckButton: a square edged in the primary's tint that fills with
  --- the primary as it is checked, its tick snapping in; a radio's mark is a
  --- square.
  local function check_button(t, spec)
    local radio = spec.group ~= nil
    local S0 = 16
    local function on() return t.checked or (not radio and t.partial) end
    local box = ui.Item { x = 4, width = S0, height = S0,
      y = function() return math.floor((((t.height and t.height > 0) and t.height or 24) - S0) / 2) end,
      ui.Rect { anchors = { fill = true }, border_width = 1,
        color = function()
          local p = P()
          if on() then return p.accent_fill end
          return t.hovered and p.hover or fade(p.ink, 0)
        end,
        border_color = function() local p = P() return (on() or t.hovered) and p.accent_fill or p.line_strong end,
        behavior = { color = eased(140), border_color = eased(140) } } }
    local pop = theme.reduced and { duration = 0 } or { duration = 260, easing = fx.SNAP }
    local mark
    if radio then
      mark = ui.Rect { anchors = { center_in = true }, width = 6, height = 6, color = function() return P().accent_ink end,
        scale = function() return t.checked and 1 or 0 end, behavior = { scale = pop } }
    else
      mark = draw.icon(function() return t.partial and "remove" or "check" end, 14, function() return P().accent_ink end,
        { anchors = { center_in = true }, opacity = function() return on() and 1 or 0 end,
          scale = function() return on() and 1 or 0.4 end, behavior = { opacity = eased(120), scale = pop } })
    end
    ui.reparent(mark, box)
    local slots = { background = box, badge = ring(t, 0) }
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
