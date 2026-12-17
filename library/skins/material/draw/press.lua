-- The material skin's buttons, halo's Material You: pills with a tonal
-- ground the ink is laid over under the pointer (the state layer), the
-- pressed tone rippling out from the press, and the shape giving as it is
-- pressed: its corners closing to 6 px and the whole scaling to .97 on the
-- spatial spring. Every other press is the parent's, rippling (feedback).
local ui = require("morf.ui")

local SPATIAL = { 0.38, 1.21, 0.22, 1 }
local STANDARD = { 0.2, 0, 0, 1 }

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local R = theme.radius
  local H = (theme.extra or {}).halo or {}
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption

  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end
  local function spring(ms) return { duration = ms, easing = SPATIAL } end
  local function standard(ms) return { duration = ms, easing = STANDARD } end

  -- What a button wears at rest: its ground, its edge and its ink.
  local function rest(p, spec, on)
    if has(spec, "opaque") then return get(spec.color) or p.accent_fill, on and p.ink or fade(p.ink, 0), p.accent_ink end
    if has(spec, "suggested") or (on and not has(spec, "flat")) then return p.accent_fill, p.accent_fill, p.accent_ink end
    if has(spec, "destructive") then return fade(p.bad, 0.12), fade(p.bad, 0), p.bad_text end
    if on then return p.accent_soft, p.line_strong, p.accent_soft_ink end
    if has(spec, "flat") then return p.field or p.surface_side, fade(p.ink, 0), p.accent_text end
    if has(spec, "raised") then return p.field or p.surface_side, fade(p.ink, 0), p.ink end
    return p.accent_soft, fade(p.ink, 0), p.accent_soft_ink
  end

  -- The same with the state layer: the ink over the ground, 8 % under the
  -- pointer and 18 % pressed.
  local function look(t, spec, pressed)
    local p = P()
    local hot, down = t.hovered or t.visual_focus, t.down
    if pressed ~= nil then down = pressed end
    local g, e, i = rest(p, spec, t.checked == true)
    if not (hot or down) then return g, e, i end
    return g:mix(i, down and 0.18 or 0.08), e, i
  end

  local function button(t, spec)
    local function full()
      if has(spec, "circular") then return height(t) / 2 end
      return math.min(height(t) / 2, R.large)
    end
    local function radius() return (t.down and t.enabled ~= false and not theme.reduced) and 6 or full() end
    local function ground() local g = look(t, spec, false) return g end
    local function edge() local _, e = look(t, spec) return e end
    local function ink() local _, _, i = look(t, spec) return i end
    local function give() return (t.down and t.enabled ~= false and not theme.reduced) and 0.97 or 1 end
    local weight = H.weight or 600
    local content
    if spec.child then
      content = ui.Item { width = spec.width, height = function() return height(t) end, spec.child }
    elseif spec.icon and not spec.label then
      content = draw.icon(spec.icon, 16, ink, { anchors = { center_in = true } })
    else
      content = caption { width = spec.width, height = function() return height(t) end, gap = 6, left = 16, right = 16,
        before = spec.icon and { draw.icon(spec.icon, 14, ink) } or {},
        measure = draw.text { text = spec.label or "", font_weight = weight, opacity = 0 },
        label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
        label = function(w)
          return draw.text { text = spec.label or "", width = w, font_weight = weight, color = ink, elide = "right" }
        end }
    end
    content = ui.Item { anchors = { fill = true }, transform_origin_x = 0.5, transform_origin_y = 0.5, scale = give,
      behavior = { scale = spring(240) }, content }
    local plate = ui.Rect { anchors = { fill = true }, radius = radius, color = ground,
      border_width = has(spec, "opaque") and 1 or 0, border_color = edge,
      behavior = { radius = spring(320), color = standard(200), border_color = standard(200) } }
    local background = ui.Item { anchors = { fill = true }, transform_origin_x = 0.5, transform_origin_y = 0.5,
      scale = give, behavior = { scale = spring(240) }, plate,
      draw.motion.press(t, radius, function() local g = look(t, spec, true) return g end, ground) }
    return { background = background, content = content, indicator = ring(t, full) }
  end

  function S.Press(t, spec)
    if spec.widget == nil or spec.widget == "button" or spec.widget == "toggle_button" then
      if not has(spec, "osd") and not has(spec, "titlebutton") and not has(spec, "toast") then return button(t, spec) end
    end
    return require("lib.kit.feedback").badge(t, parent(t, spec), draw.motion)
  end
end
