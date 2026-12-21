-- What the adwaita skin's drawings share: libadwaita's shades, hairlines,
-- shadows and grounds, each a surface (draw.surface) over the palette.
--
--     local A = require("skins.adwaita.parts")(theme, draw)
local morf = require("morf")

return function(theme, draw)
  if draw.adwaita_parts then return draw.adwaita_parts end
  local P, fade = theme.P, draw.fade
  local A = { get = draw.get, quick = draw.quick }
  local BLACK, WHITE = morf.color("#000006"), morf.color("#ffffff")
  A.white = WHITE

  --- A shadow's colour as a binding: `alpha` of near-black, three times
  --- as strong on a dark palette, none in high contrast.
  function A.shade(alpha)
    return function()
      local p = P()
      if p.strong then return BLACK:alpha(0) end
      return BLACK:alpha(math.min(0.6, alpha * (p.dark and 3 or 1)))
    end
  end

  --- The ink at `share` of its strength, as a binding (currentColor mixes).
  function A.ink(share) return function() return fade(P().window_fg, share) end end
  function A.dim() local p = P() return p.dim_fg or fade(p.window_fg, 0.55) end

  --- The hairline round a raised ground (its shade colour `key`, the
  --- popover's by default), the border in high contrast.
  function A.hairline(key)
    return function()
      local p = P()
      if p.strong then return p.border end
      return p[key or "popover_shade"] or p.shade
    end
  end
  function A.edge() return P().strong and 2 or 1 end

  -- The grounds: their fill, hairline shade, shadow (offset, blur, spread,
  -- alpha) and size class.
  local GROUNDS = {
    popover = { fill = "popover_bg", line = "popover_shade", shadow = { 1, 5, 1, 0.09 }, size = "large" },
    dialog = { fill = "dialog_bg", line = "popover_shade", shadow = { 2, 14, 5, 0.15 }, size = "large" },
    card = { fill = "card_bg", line = "card_shade", shadow = { 1, 3, 1, 0.07 }, size = "large" },
    toast = { fill = "toast_bg", shadow = { 1, 3, 1, 0.07 }, size = "full" },
    tooltip = { fill = "tooltip_bg", line = "tooltip_border", size = "small" },
    window = { fill = "window_bg", size = "none" },
    headerbar = { fill = "headerbar_bg", size = "none" },
  }

  --- A ground filling what it is in: `kind` one of GROUNDS; `props` over
  --- it, a surface's (`radius`, `fill`, `anchors`, children ...).
  function A.ground(kind, props)
    local g = GROUNDS[kind] or GROUNDS.popover
    props = props or {}
    props.anchors = props.anchors or { fill = true }
    props.size = props.size or g.size
    props.fill = props.fill or function() return P()[g.fill] end
    props.fill_motion = props.fill_motion or A.quick()
    if g.line and props.border == nil then
      props.border = { width = A.edge, color = A.hairline(g.line) }
    end
    if g.shadow and props.shadow == nil then
      local s = g.shadow
      props.shadow = { offset_y = s[1], blur = s[2], spread = s[3], color = A.shade(s[4]) }
    end
    return draw.surface(props)
  end

  draw.adwaita_parts = A
  return A
end
