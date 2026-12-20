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
  local WHITE = morf.color("#ffffff")
  local SHEEN = { angle = 180, stops = { WHITE:alpha(0.025), WHITE:alpha(0) } }
  local function eased(ms) return theme.reduced and { duration = 0 } or { duration = ms, easing = fx.EASE } end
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
  local function focus_ring(t, corners)
    if not corners then return ring(t, 0) end
    return function()
      return ui.Rect { anchors = { fill = true }, z = 50, color = "transparent",
        top_left_radius = corners[1], top_right_radius = corners[2],
        bottom_right_radius = corners[3], bottom_left_radius = corners[4],
        border_width = 2, border_color = function() local p = P() return p.strong and p.focus or fade(p.focus, 0.6) end,
        visible = function() return t.visual_focus end }
    end
  end

  -- A button's ground, edge and ink.
  local function look(t, spec)
    local p = P()
    local down, on = t.down, t.checked == true
    if has(spec, "titlebutton") then
      if down then return p.accent_soft, p.accent_fill, p.accent_soft_ink end
      if t.hovered or t.visual_focus then return p.hover, p.accent_fill, p.accent_text end
      return p.surface_side, p.line_strong, p.ink
    end
    if has(spec, "suggested") or has(spec, "opaque") then
      local g = get(spec.color) or p.accent_fill
      return down and g:mix(p.ink, 0.15) or g, g, p.accent_ink
    end
    if has(spec, "destructive") then return fade(p.bad, 0.08), fade(p.bad, 0.5), p.bad_text end
    if on then return p.accent_soft, p.accent_fill, p.accent_soft_ink end
    if has(spec, "flat") then
      return t.hovered and p.hover or fade(p.ink, 0), t.hovered and p.line_strong or fade(p.ink, 0), p.accent_text
    end
    return p.surface_side, (t.hovered or t.visual_focus) and p.accent_fill
      or (p.strong and p.border or morf.color("#000000"):alpha(p.dark and 0.38 or 0.20)), p.ink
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
    local titlebutton = has(spec, "titlebutton")
    local corners
    if not titlebutton and spec.corners ~= nil then
      corners = {}
      for i = 1, 4 do corners[i] = corner_at(spec.corners, i) end
    end
    local function ground() local g = look(t, spec) return g end
    local function edge() local _, e = look(t, spec) return e end
    local function ink() local _, _, i = look(t, spec) return i end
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
    local plate
    if titlebutton then
      plate = ui.Rect { anchors = { center_in = true }, width = 24, height = 24, radius = 0, color = ground,
        border_width = 1, border_color = edge, behavior = { color = eased(140), border_color = eased(140) } }
    elseif corners then
      plate = ui.Rect { anchors = { fill = true },
        top_left_radius = corners[1], top_right_radius = corners[2],
        bottom_right_radius = corners[3], bottom_left_radius = corners[4],
        color = ground, border_width = 1, border_color = edge,
        behavior = { color = eased(140), border_color = eased(140) } }
    else
      plate = ui.Rect { anchors = { fill = true }, color = ground, border_width = 1, border_color = edge,
        behavior = { color = eased(140), border_color = eased(140) } }
    end
    local primary = has(spec, "suggested") or has(spec, "opaque")
    local flat = has(spec, "flat")
    local destructive = not titlebutton and has(spec, "destructive")
    if not titlebutton and primary then
      ui.reparent(ui.Rect {
        anchors = { fill = true, margins = 1 },
        visible = function() return not P().strong end,
        gradient = SHEEN,
      }, plate)
      ui.reparent(ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = 1, right_margin = 1, top_margin = 0 },
        height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or WHITE:alpha(0.24)
        end,
      }, plate)
      ui.reparent(ui.Rect {
        anchors = { left = true, right = true, bottom = true, left_margin = 1, right_margin = 1, bottom_margin = 0 },
        height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(0.24)
        end,
      }, plate)
    elseif not titlebutton and not flat and not destructive then
      ui.reparent(ui.Rect {
        anchors = { fill = true, margins = 2 },
        visible = function() return not P().strong end,
        gradient = SHEEN,
      }, plate)
      ui.reparent(ui.Rect {
        anchors = { fill = true, margins = 1 }, color = "transparent", border_width = 1,
        border_color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return (t.hovered or t.visual_focus or t.checked == true) and p.accent_fill or p.line_strong
        end,
        behavior = { border_color = eased(140) },
      }, plate)
      ui.reparent(ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = 2, right_margin = 2, top_margin = 1 },
        height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or WHITE:alpha(p.dark and 0.06 or 0.55)
        end,
      }, plate)
    end
    local ground_node = plate
    local checkable = not titlebutton and (spec.checkable or spec.widget == "toggle_button")
    if destructive or checkable then
      ground_node = ui.Item { anchors = { fill = true }, plate }
      if destructive then
        ui.reparent(ui.Item { width = 6, anchors = { left = true, top = true, bottom = true }, clip = true,
          ui.Path { width = 6, height = function() return height(t) end,
            view_box = function() return { 0, 0, 6, height(t) } end, d = function() return fx.hatch(6, height(t)) end,
            fill_color = function() return P().bad end } }, ground_node)
      end
      if checkable then
        local bar = ui.Rect { width = 3, anchors = { top = true, bottom = true, left = true },
          color = function() return P().accent_fill end,
          shadow_color = function() return P().accent_fill:alpha(0.6) end, shadow_blur = 6,
          visible = function() return t.checked == true and not has(spec, "suggested") end }
        ui.reparent(ui.Item { anchors = { fill = true }, clip = true, bar }, ground_node)
      end
    end
    local ink_of, wash_of = reticle_ink(spec), reticle_wash(spec)
    return {
      background = ground_node,
      content = content,
      indicator = focus_ring(t, corners),
      badge = function() return draw.motion.feedback(t, { ink = ink_of, wash = wash_of }) end,
    }
  end

  --- GtkSwitch: a square trough with divider and status pips, and a
  --- beveled sliding block with twin grip lines.
  local function switch(t)
    local TW, TH, K = 44, 22, 14
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local function grip_color()
      local p = P()
      return t.checked and p.accent_fill:alpha(0.55) or morf.color("#000000"):alpha(0.38)
    end
    local knob = ui.Rect { width = K, height = K,
      color = function() local p = P() return t.checked and p.accent_ink or p.ink_dim end,
      behavior = { color = eased(140) },
      ui.Rect {
        anchors = { left = true, right = true, top = true }, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or WHITE:alpha(t.checked and 0.22 or 0.10)
        end,
      },
      ui.Rect {
        anchors = { left = true, right = true, bottom = true }, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(0.28)
        end,
      },
      ui.Rect { x = 5, y = 4, width = 1, height = 6, color = grip_color },
      ui.Rect { x = 8, y = 4, width = 1, height = 6, color = grip_color },
    }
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
      behavior = { color = eased(140), border_color = eased(140) },
      ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = 1, right_margin = 1, top_margin = 1 },
        height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(p.dark and 0.36 or 0.16)
        end,
      },
      ui.Rect {
        anchors = { left = true, right = true, bottom = true, left_margin = 1, right_margin = 1, bottom_margin = 1 },
        height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or WHITE:alpha(p.dark and 0.06 or 0.45)
        end,
      },
      ui.Rect {
        x = math.floor(TW / 2), y = 4, width = 1, height = TH - 8,
        color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return t.checked and fade(p.accent_ink, 0.35) or fade(p.line_strong, 0.35)
        end,
      },
      ui.Rect {
        x = 10, y = math.floor(TH / 2) - 3, width = 2, height = 6,
        color = function() return fade(P().accent_ink, 0.55) end,
        opacity = function() return (t.checked ~= (t.mirrored == true)) and 1 or 0 end,
        behavior = { opacity = eased(120) },
      },
      ui.Rect {
        x = TW - 13, y = math.floor(TH / 2) - 2, width = 4, height = 4,
        color = "transparent", border_width = 1,
        border_color = function() return fade(P().ink_dim, 0.45) end,
        opacity = function() return (t.checked ~= (t.mirrored == true)) and 0 or 1 end,
        behavior = { opacity = eased(120) },
      },
    }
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
      if not has(spec, "osd") and not has(spec, "toast") then return button(t, spec) end
    end
    return require("lib.kit.feedback").badge(t, parent(t, spec), draw.motion)
  end
end
