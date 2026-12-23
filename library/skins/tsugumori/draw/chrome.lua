-- The tsugumori skin's window chrome (the Shell archetype) on fields: the
-- window's ground, bars in the side tone with a rule toward the page and,
-- along the header, a lit rule of the primary at its start; a sidebar and
-- an inspector in their tones with a rule at their inner edge (a drawer's
-- lifted under a deep shade); a banner in the primary's tint over a rule
-- with a lit band at its start; the window's edge a line round it all.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.tsugumori.draw.parts")(theme, draw)
  local P = theme.P

  local function ground(color, o)
    o = o or {}
    return draw.surface { anchors = { fill = true }, size = "none", fill = color, depth = o.depth }
  end
  -- A rule on side `side` ("start"/"end", mirrored right to left).
  local function inner(t, side, color)
    return ui.Item { anchors = { fill = true }, z = 5,
      H.rule("right", color, { visible = function() return (side == "end") ~= (t.mirrored == true) end }),
      H.rule("left", color, { visible = function() return (side == "end") == (t.mirrored == true) end }) }
  end
  -- A bar's ground by its edge's style: none when flat, the side tone over
  -- a rule when raised, a stronger rule with raised_border.
  local function bar(edge, side, lit)
    return function(t)
      local function style() return t[side .. "_bar_style"] or "raised" end
      local function flat() return style() == "flat" end
      return ui.Item { anchors = { fill = true },
        ground(function() return flat() and draw.fade(P().ink, 0) or P().surface_side end),
        H.rule(edge, function()
          local p = P()
          if flat() then return draw.fade(p.ink, 0) end
          return style() == "raised_border" and p.line_strong or p.line
        end),
        lit and draw.surface { anchors = { left = true, [edge] = true }, width = 48, height = 2, size = "none", z = 2,
          fill = H.accent, visible = function() return not flat() end, depth = { "glow", color = H.tint(0.6) } } or nil }
    end
  end

  --- The window's grounds, slot by slot; `o.window` its edge, `o.content`
  --- a page ground of its own.
  local function frame(o)
    o = o or {}
    return {
      background = function() return ground(function() return P().window_bg end) end,
      toasts = o.window and function()
        return draw.surface { anchors = { fill = true }, z = 60, size = "none",
          border = { width = 1, color = function() local p = P() return p.strong and p.border or p.line_strong end } }
      end or nil,
      content = o.content and function() return ground(function() return P().window_bg end) end or nil,
      header_bar = bar("bottom", "top", true),
      toolbar_top = bar("bottom", "top"),
      toolbar_bottom = bar("top", "bottom"),
      bottom_bar = bar("top", "bottom"),
      banner = function()
        return ui.Item { anchors = { fill = true },
          ground(H.tint(0.18)),
          H.rule("bottom", function() return P().line end),
          draw.surface { anchors = { left = true, top = true, bottom = true }, width = 2, size = "none", z = 2,
            fill = H.accent, depth = { "glow", color = H.tint(0.6) } } }
      end,
      sidebar = function(t)
        return ui.Item { anchors = { fill = true },
          ground(function() return P().sidebar_bg end, { depth = { "shadow", offset_y = 0, color = function()
            local p = P()
            return p.shade:alpha((t.collapsed and not p.strong) and (p.dark and 0.5 or 0.22) or 0)
          end } }),
          inner(t, "end", function() local p = P() return t.collapsed and p.sidebar_shade or p.sidebar_border end) }
      end,
      inspector = function(t)
        return ui.Item { anchors = { fill = true },
          ground(function() return P().secondary_sidebar_bg end),
          inner(t, "start", function() return P().secondary_sidebar_border end) }
      end,
    }
  end

  S.Shell = frame { window = true }
  S.application_window = frame { window = true }
  S.toolbar_view = frame()
  S.breakpoint_bin = frame()
  S.clamp = frame()
  S.navigation_split_view = frame { content = true }
  S.overlay_split_view = frame { content = true }
  S.multi_layout_view = frame { content = true }
end
