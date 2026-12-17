-- halo's buttons (crates/halo-protocol/styles), shared by the pixel,
-- tsugumori and material skins: GtkButton and GtkToggleButton redrawn by
-- `tokens.extra.halo` -- `lines` (1 px edges, pixel and tsugumori),
-- `round` (pills, material), `bar` (a 3 px accent bar on what is on,
-- tsugumori), `weight` (the label's). Every other press is the parent's.
local ui = require("morf.ui")

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get, quick, ring = theme.P, draw.fade, draw.get, draw.quick, draw.ring
  local R = theme.radius
  local H = (theme.extra or {}).halo or {}
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption

  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end

  -- What a button wears in each state: its ground, its edge and its ink.
  local function look(t, spec)
    local p = P()
    local hot, down = t.hovered or t.visual_focus, t.down
    local on = t.checked == true
    local edge_hot = H.lines and p.accent_fill or nil
    if has(spec, "opaque") then
      return get(spec.color) or p.accent_fill, on and p.ink or fade(p.ink, 0), p.accent_ink
    end
    if has(spec, "suggested") or (on and H.round and not has(spec, "flat")) then
      local g = p.accent_fill
      if down then g = g:mix(p.ink, 0.2) elseif hot then g = g:mix(p.ink, 0.1) end
      return g, g, p.accent_ink
    end
    if has(spec, "destructive") then
      local g = fade(p.bad, down and 0.24 or (hot and 0.16 or (H.round and 0.12 or 0.08)))
      return g, H.lines and p.line:mix(p.bad, 0.55) or fade(p.bad, 0), p.bad_text
    end
    if on then
      return down and p.accent_soft:mix(p.accent_fill, 0.15) or p.accent_soft,
        H.bar and p.accent_fill or p.line_strong, p.accent_soft_ink
    end
    if has(spec, "flat") then
      local g = H.round and (p.field or p.surface_side) or fade(p.ink, 0)
      if down then g = H.round and g:mix(p.accent_fill, 0.16) or p.hover:alpha(0.16)
      elseif hot then g = H.round and g:mix(p.accent_fill, 0.08) or p.hover end
      return g, H.lines and (hot and edge_hot or p.line_strong) or fade(p.ink, 0), p.accent_text
    end
    if has(spec, "raised") then
      local g = H.round and (p.field or p.surface_side) or p.surface_raised
      if hot then g = g:mix(p.accent_fill, H.round and 0.08 or 0.05) end
      return g, H.lines and (hot and p.line_strong or p.line) or fade(p.ink, 0), p.ink
    end
    if H.round then
      local g = p.accent_soft
      if down then g = g:mix(p.accent_fill, 0.16) elseif hot then g = g:mix(p.accent_fill, 0.08) end
      return g, fade(p.ink, 0), p.accent_soft_ink
    end
    if hot or down then
      return down and p.accent_soft:mix(p.accent_fill, 0.12) or p.accent_soft, edge_hot or p.line_strong, p.accent_text
    end
    return p.surface_side, p.line_strong, p.ink
  end

  local function button(t, spec)
    local round = H.round or has(spec, "pill")
    local function radius()
      if has(spec, "circular") then return H.square and R.small or height(t) / 2 end
      return round and math.min(height(t) / 2, R.large) or R.small
    end
    local function ground() local g = look(t, spec) return g end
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
    if H.bar then
      background = ui.Item { anchors = { fill = true }, plate,
        ui.Rect { width = 3, anchors = { top = true, bottom = true, left = true }, color = function() return P().accent_fill end,
          visible = function() return t.checked == true and not has(spec, "suggested") end } }
    end
    return { background = background, content = content, indicator = ring(t, radius) }
  end

  function S.Press(t, spec)
    if spec.widget == nil or spec.widget == "button" or spec.widget == "toggle_button" then
      if not has(spec, "osd") and not has(spec, "titlebutton") and not has(spec, "toast") then return button(t, spec) end
    end
    return parent(t, spec)
  end
end
