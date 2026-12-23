-- Grounds, inks, rules and stepped tweens the tsugumori shell drawings share.
local morf = require("morf")
local fx = require("skins.tsugumori.fx")

return function(theme, draw)
  if draw.tsugumori_parts then return draw.tsugumori_parts end
  local P, fade = theme.P, draw.fade
  local H = { get = draw.get }

  function H.ink() return P().ink end
  function H.dim() return P().ink_dim end
  function H.accent() return P().accent_fill end
  function H.line() local p = P() return p.strong and p.border or p.line_strong end
  function H.wash(share) return function() return fade(P().ink, share) end end
  function H.tint(share) return function() return fade(P().accent_fill, share) end end

  --- A tween of the motion tokens' `name` (`duration_short`) in `steps`
  --- held steps (3); at once with motion reduced.
  function H.hop(steps, name)
    local d = (theme.motion or {})[name or "duration_short"] or 0
    if theme.reduced or d <= 0 then return { duration = 0 } end
    return { duration = d, easing = fx.stepped(steps or 3) }
  end

  --- A ground filling what it is in: `kind` `"bar"`, `"card"`, `"float"`
  --- or `"osd"`; `props` over it, a surface's.
  function H.ground(kind, props)
    props = props or {}
    props.anchors = props.anchors or { fill = true }
    props.size = props.size or (kind == "bar" and "none" or "large")
    props.fill = props.fill or function()
      local p = P()
      if kind == "bar" then return p.surface_side end
      if kind == "card" then return p.card_bg end
      if kind == "osd" then return morf.color("#000000"):alpha(p.strong and 0.92 or 0.82) end
      return p.popover_bg
    end
    if kind ~= "bar" and props.border == nil then
      props.border = { width = function() return P().strong and 2 or 1 end,
        color = kind == "osd" and H.tint(0.55) or H.line }
    end
    if kind == "float" and props.depth == nil then props.depth = "shadow" end
    return draw.surface(props)
  end

  --- A rule `o.thick` (1) px along side `at` of what it is in, in
  --- `color`; `o.inset` px short of both ends, `o.glow` lit.
  function H.rule(at, color, o)
    o = o or {}
    local across = at == "top" or at == "bottom"
    local inset = o.inset or 0
    local anchors = across and { left = true, right = true, left_margin = inset, right_margin = inset }
      or { top = true, bottom = true, top_margin = inset, bottom_margin = inset }
    anchors[at] = true
    local thick = o.thick or 1
    return draw.surface { anchors = anchors, z = o.z or 1, size = "none", fill = color, visible = o.visible,
      width = not across and thick or nil, height = across and thick or nil,
      depth = o.glow and { "glow", color = color } or nil }
  end

  --- Anchors along the side of a bar at `edge` that faces the screen
  --- (`inner`) or the screen's edge.
  function H.side(edge, inner)
    local opposite = { top = "bottom", bottom = "top", left = "right", right = "left" }
    local at = inner and (opposite[edge] or "bottom") or (edge or "bottom")
    local across = (at == "top" or at == "bottom") and { left = true, right = true } or { top = true, bottom = true }
    across[at] = true
    return across, at
  end

  --- A node that jolts sideways in held steps each time `count()` goes up.
  function H.shake(node, count)
    local last = count()
    morf.effect("tsugumori.shake." .. tostring(node), function()
      local now = count()
      if now == last then return end
      last = now
      local d = (theme.motion or {}).duration_normal or 0
      if theme.reduced or now == 0 or d <= 0 then return end
      morf.animation.play { { node = node, property = "translate_x", duration = d, keyframes = {
        { at = 0, value = 0 }, { at = 0.2, value = -6, easing = fx.stepped(1) }, { at = 0.45, value = 6, easing = fx.stepped(1) },
        { at = 0.7, value = -3, easing = fx.stepped(1) }, { at = 1, value = 0, easing = fx.stepped(1) } } } }
    end, { owner = node })
    return node
  end

  draw.tsugumori_parts = H
  return H
end
