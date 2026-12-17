-- halo's buttons (crates/halo-protocol/styles), shared by the pixel,
-- tsugumori and material skins: GtkButton and GtkToggleButton redrawn by
-- `tokens.extra.halo` -- `lines` (1 px edges, pixel and tsugumori),
-- `round` (pills, material), `bar` (a 3 px accent bar on what is on,
-- tsugumori), `weight` (the label's), `motion` "tap" (the label sinks a pixel)
-- or "ripple" (the pressed tone pours from the press). Every other press is
-- the parent's.
local ui = require("morf.ui")

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get, quick, ring = theme.P, draw.fade, draw.get, draw.quick, draw.ring
  local R = theme.radius
  local H = (theme.extra or {}).halo or {}
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption

  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end

  -- What a button wears at rest: its ground, its edge and its ink.
  local function rest(p, spec, on)
    if has(spec, "opaque") then return get(spec.color) or p.accent_fill, on and p.ink or fade(p.ink, 0), p.accent_ink end
    if has(spec, "suggested") or (on and H.round and not has(spec, "flat")) then
      return p.accent_fill, p.accent_fill, p.accent_ink
    end
    if has(spec, "destructive") then
      return fade(p.bad, H.round and 0.12 or 0.08), H.lines and p.line:mix(p.bad, 0.55) or fade(p.bad, 0), p.bad_text
    end
    if on then return p.accent_soft, H.bar and p.accent_fill or p.line_strong, p.accent_soft_ink end
    if has(spec, "flat") then
      return H.round and (p.field or p.surface_side) or fade(p.ink, 0), H.lines and p.line_strong or fade(p.ink, 0),
        p.accent_text
    end
    if has(spec, "raised") then
      return H.round and (p.field or p.surface_side) or p.surface_raised, H.lines and p.line or fade(p.ink, 0), p.ink
    end
    if H.round then return p.accent_soft, fade(p.ink, 0), p.accent_soft_ink end
    return p.surface_side, p.line_strong, p.ink
  end

  -- The same under the pointer and pressed: round skins lay the ink over the
  -- ground (Material's state layer); lined ones wash it and light the edge.
  local function look(t, spec, pressed)
    local p = P()
    local hot, down = t.hovered or t.visual_focus, t.down
    if pressed ~= nil then down = pressed end
    local on = t.checked == true
    local g, e, i = rest(p, spec, on)
    if not (hot or down) then return g, e, i end
    if H.round then return g:mix(i, down and 0.18 or 0.08), e, i end
    local lit, wash = H.lines and p.accent_fill or p.line_strong, p.hover or p.accent_soft
    if has(spec, "opaque") then return g, e, i end
    if has(spec, "suggested") then local s = g:mix(p.ink, down and 0.2 or 0.1) return s, s, i end
    if has(spec, "destructive") then return fade(p.bad, down and 0.24 or 0.16), e, i end
    if on then return down and g:mix(p.accent_fill, 0.15) or g, e, i end
    if has(spec, "flat") then return down and wash:mix(p.accent_fill, 0.1) or wash, lit, i end
    if has(spec, "raised") then return g:mix(p.accent_fill, down and 0.1 or 0.05), p.line_strong, i end
    return down and p.accent_soft:mix(p.accent_fill, 0.12) or p.accent_soft, lit, p.accent_text
  end

  local function button(t, spec)
    local round = H.round or has(spec, "pill")
    local function radius()
      if has(spec, "circular") then return H.square and R.small or height(t) / 2 end
      return round and math.min(height(t) / 2, R.large) or R.small
    end
    local ripple = H.motion == "ripple"
    local function ground() local g = look(t, spec, ripple and false or nil) return g end
    local function edge() local _, e = look(t, spec) return e end
    local function ink() local _, _, i = look(t, spec) return i end
    local weight = H.weight or 500
    local icon_only = spec.icon and not spec.label
    local content
    if spec.child then
      content = ui.Item { width = spec.width, height = function() return height(t) end, spec.child }
    elseif icon_only then
      content = draw.icon(spec.icon, 16, ink, { anchors = { center_in = true } })
    else
      local side = round and 16 or 12
      content = caption { width = spec.width, height = function() return height(t) end, gap = 6, left = side,
        right = side, before = spec.icon and { draw.icon(spec.icon, 14, ink) } or {},
        measure = draw.text { text = spec.label or "", font_weight = weight, opacity = 0 },
        label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
        label = function(w)
          return draw.text { text = spec.label or "", width = w, font_weight = weight, color = ink, elide = "right" }
        end }
    end
    local plate = ui.Rect { anchors = { fill = true }, radius = radius, color = ground,
      border_width = (H.lines or has(spec, "opaque")) and 1 or 0, border_color = edge,
      behavior = { color = quick(), border_color = quick() } }
    local background = plate
    if ripple then
      background = ui.Item { anchors = { fill = true }, plate,
        draw.motion.press(t, radius, function() local g = look(t, spec, true) return g end, ground) }
    elseif H.bar then
      background = ui.Item { anchors = { fill = true }, plate,
        ui.Rect { width = 3, anchors = { top = true, bottom = true, left = true }, color = function() return P().accent_fill end,
          visible = function() return (t.checked == true or t.down == true) and not has(spec, "suggested") end } }
    end
    if H.motion == "tap" then content = ui.Item { y = function() return t.down and 1 or 0 end, content } end
    return { background = background, content = content, indicator = ring(t, radius) }
  end

  function S.Press(t, spec)
    if spec.widget == nil or spec.widget == "button" or spec.widget == "toggle_button" then
      if not has(spec, "osd") and not has(spec, "titlebutton") and not has(spec, "toast") then return button(t, spec) end
    end
    return parent(t, spec)
  end
end
