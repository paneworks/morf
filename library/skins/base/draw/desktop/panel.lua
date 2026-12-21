-- The base skin's panel (the Panel archetype): the header bar's ground, a
-- hairline on the side facing the screen, a grip while it hides, and the
-- ground as a frame round an opening cut at the large corner when asked;
-- and the shell's icon, button and switch, the kit's own.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P = theme.P

  S.Panel = {
    frame = function(_, spec, node)
      return draw.frame(spec, { fill = function() local p = P() return p.headerbar_bg or p.window_bg end }, node)
    end,
    background = function() return H.ground("bar") end,
    separator = function(t, spec)
      local anchors = H.side(H.get(spec.edge) or "top", true)
      local across = anchors.left and anchors.right
      return ui.Rect { anchors = anchors, width = across and 0 or 1, height = across and 1 or 0, z = 1,
        color = function() return P().headerbar_shade or P().border end }
    end,
    handle = function(t, spec)
      local anchors, at = H.side(H.get(spec.edge) or "top", true)
      local across = anchors.left and anchors.right
      local props = { width = across and 32 or 4, height = across and 4 or 32, size = "full", radius = 2, z = 2,
        fill = H.wash(0.35), visible = function() return not t.revealed end }
      props.anchors = { [at] = true, [across and "horizontal_center" or "vertical_center"] = true }
      return draw.surface(props)
    end,
    content = function(t, spec)
      local edge = H.get(spec.edge) or "top"
      local across = edge == "top" or edge == "bottom"
      return ui.Item { anchors = across and { fill = true, left_margin = 8, right_margin = 8 }
        or { fill = true, top_margin = 8, bottom_margin = 8 } }
    end,
  }

  --- An icon by name: the kit's `draw.icon`.
  function S.shell_icon(name, size, color, props) return draw.icon(name, size, color, props) end

  --- A button as the skin's Press draws one: `tone` `"primary"` is
  --- suggested, `"destructive"` or `"error"` destructive; `flat` too.
  function S.shell_button(t, spec)
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    s.widget = "button"
    if not s.variant then
      local tone = H.get(s.tone)
      if tone == "primary" or s.suggested == true then s.variant = "suggested"
      elseif tone == "destructive" or tone == "error" then s.variant = "destructive"
      elseif s.flat == true then s.variant = "flat" end
    end
    if s.custom_color ~= true then s.color, s.ink = nil, nil end
    return (draw.skins or S).Press(t, s)
  end

  --- A switch as the skin's Press draws one.
  function S.shell_switch(t, spec)
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    s.widget = "switch"
    return (draw.skins or S).Press(t, s)
  end
end
