-- The default kit's Shell skin, in the libadwaita manner: the window's
-- ground, a header in the header bar's tone over a hairline, a sidebar in
-- the sidebar tone with a hairline at its inner edge (a drawer's edge
-- carries the shade line instead), an inspector in the secondary
-- sidebar's tone, toolbars and a bottom bar in the header tone with their
-- rule toward the page, a banner in the accent's tint over a hairline. Each ground is the skin's slot of that region,
-- laid under the region by lib.kit.archetypes.shell so it moves with it.
-- The behaviour -- breakpoints, the drawer, F9, F6 -- is the archetype's.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  -- A hairline along one edge of the box it fills: `side` "start"/"end"
  -- (mirrored right to left), "top" or "bottom".
  local function rule(t, side, color, z)
    local function at_right() return (side == "end") ~= (t.mirrored == true) end
    if side == "top" or side == "bottom" then
      return ui.Rect { anchors = { left = true, right = true, [side] = true }, height = 1, z = z, color = color }
    end
    return ui.Item { anchors = { fill = true }, z = z,
      ui.Rect { anchors = { right = true, top = true, bottom = true }, width = 1, color = color,
        visible = at_right },
      ui.Rect { anchors = { left = true, top = true, bottom = true }, width = 1, color = color,
        visible = function() return not at_right() end } }
  end

  -- A bar's ground by its edge's style: none when flat, the header tone
  -- over a shade line when raised, a darker line with raised_border.
  local function bar(edge, side)
    return function(t)
      local function style() return t[side .. "_bar_style"] or "raised" end
      return ui.Item { anchors = { fill = true },
        ui.Rect { anchors = { fill = true },
          color = function() return style() == "flat" and "transparent" or P().headerbar_bg end },
        rule(t, edge, function()
          local p, s = P(), style()
          if s == "flat" then return "transparent" end
          if s == "raised_border" then return p.headerbar_darker_shade or p.headerbar_shade end
          return p.headerbar_shade
        end) }
    end
  end

  --- The window's grounds, slot by slot; `o.window` its edge, `o.content`
  --- a page ground of its own (the window's tone, over what the shell lays
  --- under it).
  local function frame(o)
    o = o or {}
    return {
      background = function() return ui.Rect { anchors = { fill = true }, color = function() return P().window_bg end } end,
      -- The window's edge, over its regions (in the toasts' layer, the
      -- topmost): a hairline, solid in high contrast.
      toasts = o.window and function()
        return draw.surface { anchors = { fill = true }, z = 60, size = "none", border = { width = 1,
          color = function() local p = P() return p.strong and p.border or fade(p.border, 0.9) end } }
      end or nil,
      content = o.content and function()
        return ui.Rect { anchors = { fill = true }, color = function() return P().window_bg end }
      end or nil,
      header_bar = bar("bottom", "top"),
      toolbar_top = bar("bottom", "top"),
      toolbar_bottom = bar("top", "bottom"),
      bottom_bar = bar("top", "bottom"),
      banner = function()
        return draw.surface { anchors = { fill = true }, size = "none",
          fill = function() local p = P() return fade(p.accent_bg, p.dark and 0.3 or 0.2) end,
          draw.flat { anchors = { left = true, right = true, bottom = true }, height = 1,
            color = function() return P().headerbar_shade end } }
      end,
      sidebar = function(t)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().sidebar_bg end,
            shadow = { color = function()
              local p = P()
              if not t.collapsed or p.strong then return morf.color("#000000"):alpha(0) end
              return morf.color("#000000"):alpha(p.dark and 0.36 or 0.16)
            end,
            blur = function() return t.collapsed and 12 or 0 end,
            offset_x = function() return t.collapsed and (t.mirrored and -2 or 2) or 0 end } },
          -- As a drawer the edge is the shade line: darker, it lifts the
          -- drawer off the page it covers.
          rule(t, "end", function()
            local p = P()
            return t.collapsed and p.sidebar_shade or p.sidebar_border
          end, 5) }
      end,
      inspector = function(t)
        return ui.Item { anchors = { fill = true },
          ui.Rect { anchors = { fill = true }, color = function() return P().secondary_sidebar_bg end },
          rule(t, "start", function() return P().secondary_sidebar_border end, 5) }
      end,
    }
  end

  S.Shell = frame { window = true }
  S.application_window = frame { window = true }
  S.toolbar_view = frame()
  S.breakpoint_bin = frame()
  S.clamp = frame()
  -- A split view's page is the window's tone beside the sidebar's.
  S.navigation_split_view = frame { content = true }
  S.overlay_split_view = frame { content = true }
  S.multi_layout_view = frame { content = true }
end
