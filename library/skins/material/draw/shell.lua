-- The material skin's window regions, M3's, with no hairlines but in high
-- contrast: bars in the header tone, a bottom bar and sidebar on the side
-- container, a drawer round at its free edge over a deep shade, and the
-- page beside a split view's sidebar on the content tone, round at its top.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P = theme.P
  local R = theme.radius
  local effects = theme.motion.effects or theme.motion.spring
  local function strong() return P().strong end
  local function line() return function() local p = P() return p.strong and p.ink or p.line end end

  -- A bar by its edge's style: nothing when flat, the header tone raised, a
  -- line toward the page with raised_border.
  local function bar(edge, side, tone)
    return function(t)
      local function style() return t[side .. "_bar_style"] or "raised" end
      return draw.surface { anchors = { fill = true }, size = "none", fill_motion = effects,
        fill = function() local p = P() return style() == "flat" and p[tone]:alpha(0) or p[tone] end,
        draw.surface { anchors = { left = true, right = true, [edge] = true }, height = 1, size = "none",
          visible = function() return style() == "raised_border" or (strong() and style() ~= "flat") end,
          fill = line() } }
    end
  end

  -- A side pane on the side container: round at its free edge and lifted
  -- over the page while it is a drawer.
  local function pane(t, at_end)
    local function free() return (at_end ~= (t.mirrored == true)) end
    local function r(open_side)
      return function() return (t.collapsed and free() == open_side) and R.large or 0 end
    end
    return draw.surface { anchors = { fill = true }, size = "large",
      radius = { r(false), r(true), r(true), r(false) },
      fill = function() return P().surface_side end,
      depth = { "shadow", offset_y = 0, blur = 18, opacity = function() return t.collapsed and 0.6 or 0 end },
      border = { width = function() return strong() and 1 or 0 end, color = line() } }
  end

  --- The window's grounds, slot by slot; `o.window` its edge (a line in
  --- high contrast), `o.content` a pane of its own.
  local function frame(o)
    return {
      background = function()
        return draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().surface end }
      end,
      toasts = o.window and function()
        return draw.surface { anchors = { fill = true }, z = 60, size = "none",
          border = { width = function() return strong() and 1 or 0 end, color = line() } }
      end or nil,
      content = o.content and function(t)
        local function round() return t.collapsed and 0 or R.large end
        return draw.surface { anchors = { fill = true }, size = "large",
          radius = { function() return t.mirrored and 0 or round() end, function() return t.mirrored and round() or 0 end, 0, 0 },
          fill = function() return P().surface_content end }
      end or nil,
      banner = function()
        return draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().surface_raised end,
          border = { width = function() return strong() and 1 or 0 end, color = line() } }
      end,
      header_bar = bar("bottom", "top", "header"),
      toolbar_top = bar("bottom", "top", "header"),
      toolbar_bottom = bar("top", "bottom", "surface_side"),
      bottom_bar = bar("top", "bottom", "surface_side"),
      sidebar = function(t) return pane(t, true) end,
      inspector = function(t) return pane(t, false) end,
    }
  end

  local FRAMES = { Shell = { window = true }, application_window = { window = true }, toolbar_view = {},
    breakpoint_bin = {}, clamp = {},
    navigation_split_view = { content = true }, overlay_split_view = { content = true },
    multi_layout_view = { content = true } }
  for name, o in pairs(FRAMES) do
    for slot, fill in pairs(frame(o)) do S[name][slot] = fill end
  end
end
