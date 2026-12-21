-- What the base skin's shell drawings (skins/base/draw/desktop/) share:
-- their grounds, their inks, and a node's place along a panel's edge.
local morf = require("morf")
local ui = require("morf.ui")

return function(theme, draw)
  if draw.desktop_parts then return draw.desktop_parts end
  local P, fade, R = theme.P, draw.fade, theme.radius
  local H = { get = draw.get, quick = draw.quick }

  function H.ink() return P().window_fg end
  function H.dim() local p = P() return p.dim_fg or fade(p.window_fg, 0.65) end
  function H.wash(share) return function() return fade(P().window_fg, share) end end

  --- A ground filling what it is in: `kind` `"bar"` (a header bar's),
  --- `"card"`, `"float"` (a popover's) or `"osd"` (dark, translucent);
  --- `props` over it.
  function H.ground(kind, props)
    props = props or {}
    props.anchors = props.anchors or { fill = true }
    if props.radius == nil then props.radius = kind == "bar" and 0 or (R.large or 12) end
    props.color = props.color or function()
      local p = P()
      if kind == "bar" then return p.headerbar_bg or p.window_bg end
      if kind == "card" then return p.card_bg end
      if kind == "osd" then return morf.color("#000000"):alpha(p.strong and 0.9 or 0.72) end
      return p.popover_bg or p.card_bg
    end
    if kind == "card" or kind == "float" then
      props.border_width = props.border_width or function() return P().strong and 2 or 1 end
      props.border_color = props.border_color or function()
        local p = P()
        return p.strong and p.border or fade(p.window_fg, p.dark and 0.08 or 0.1)
      end
      props.shadow_color = props.shadow_color or function()
        local p = P()
        return (p.shade or morf.color("#000006")):alpha(p.strong and 0 or (p.dark and 0.3 or 0.12))
      end
      props.shadow_blur, props.shadow_offset_y = props.shadow_blur or 10, props.shadow_offset_y or 2
    end
    return ui.Rect(props)
  end

  --- Anchors along the side of a panel or dock at `edge` that faces the
  --- screen (`inner`) or the screen's edge.
  function H.side(edge, inner)
    local opposite = { top = "bottom", bottom = "top", left = "right", right = "left" }
    local at = inner and (opposite[edge] or "bottom") or (edge or "bottom")
    local across = (at == "top" or at == "bottom") and { left = true, right = true } or { top = true, bottom = true }
    across[at] = true
    return across, at
  end

  --- A node that shakes sideways each time `count()` goes up.
  function H.shake(node, count)
    local last = count()
    morf.effect("kit.base.desktop.shake." .. tostring(node), function()
      local now = count()
      if now == last then return end
      last = now
      if theme.reduced or now == 0 then return end
      morf.animation.play {
        { node = node, property = "translate_x", to = -8, duration = 50 },
        { node = node, property = "translate_x", to = 8, duration = 80 },
        { node = node, property = "translate_x", to = -4, duration = 70 },
        { node = node, property = "translate_x", to = 0, duration = 60 },
      }
    end, { owner = node })
    return node
  end

  draw.desktop_parts = H
  return H
end
