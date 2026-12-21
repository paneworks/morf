-- The adwaita skin's Shell drawings, libadwaita's window chrome: the
-- window's ground and its edge, a toolbar view's bars by AdwToolbarStyle
-- (flat on the window, raised in the header bar's tone over its shade
-- line, raised_border over a darker one), a sidebar in the sidebar's tone
-- with its border at the inner edge (the shade and a shadow as a drawer),
-- an inspector in the secondary sidebar's, AdwBanner's ground the accent
-- mixed into the window. Each ground is one surface, its
-- lines boxes of the same field.
local ui = require("morf.ui")

return function(S, theme, draw)
  local A = require("skins.adwaita.parts")(theme, draw)
  local P = theme.P

  --- A line along `side` ("top", "bottom", "start", "end", mirrored right
  --- to left) of a field, in `color` (a binding).
  local function line(t, field, side, color)
    local function add(anchors, visible)
      local box = draw.box({ anchors = anchors, fill_color = color, visible = visible }, "none", 0)
      if anchors.top or anchors.bottom then box.height = 1 else box.width = 1 end
      ui.reparent(box, field)
    end
    if side == "top" or side == "bottom" then return add({ left = true, right = true, [side] = true }) end
    local function at_right() return (side == "end") ~= (t.mirrored == true) end
    add({ right = true, top = true, bottom = true }, at_right)
    add({ left = true, top = true, bottom = true }, function() return not at_right() end)
  end

  --- A ground of `fill` (a binding) with `lines`: { side, colour } each.
  local function band(t, fill, lines, props)
    props = props or {}
    props.anchors, props.size, props.fill, props.fill_motion = { fill = true }, "none", fill, A.quick()
    local node = draw.surface(props)
    local field = draw.surface_of(node).field
    for _, l in ipairs(lines or {}) do line(t, field, l[1], l[2]) end
    return node
  end

  --- A toolbar view's bar along `edge` by its style on `side` ("top" or
  --- "bottom"): flat, raised (the header bar's tone over its shade) or
  --- raised_border (over the darker shade).
  local function bar(edge, side)
    return function(t)
      local function style() return t[side .. "_bar_style"] or "raised" end
      return band(t, function() return style() == "flat" and P().headerbar_bg:alpha(0) or P().headerbar_bg end,
        { { edge, function()
          local p, s = P(), style()
          if s == "flat" then return p.headerbar_shade:alpha(0) end
          if s == "raised_border" then return p.headerbar_darker_shade or p.headerbar_shade end
          return p.headerbar_shade
        end } })
    end
  end

  local function window(t)
    return band(t, function() return P().window_bg end)
  end

  local SPLIT = { navigation_split_view = true, overlay_split_view = true, multi_layout_view = true }
  local EDGED = { Shell = true, application_window = true }

  S.Shell = {
    background = window,
    -- The window's edge, over its regions: a hairline, solid in high contrast.
    toasts = function(t, spec)
      if not EDGED[spec.widget or "Shell"] then return nil end
      return draw.surface { anchors = { fill = true }, z = 60, size = "none", border = { width = 1, color = function()
        local p = P()
        if p.strong then return p.border end
        return p.dark and A.white:alpha(0.07) or p.shade
      end } }
    end,
    content = function(t, spec) if SPLIT[spec.widget] then return window(t) end end,
    header_bar = bar("bottom", "top"),
    toolbar_top = bar("bottom", "top"),
    toolbar_bottom = bar("top", "bottom"),
    bottom_bar = bar("top", "bottom"),
    banner = function(t) return band(t, function() return P().accent_bg:alpha(0.3) end) end,
    sidebar = function(t)
      return band(t, function() return P().sidebar_bg end,
        { { "end", function() local p = P() return t.collapsed and p.sidebar_shade or p.sidebar_border end } },
        { shadow = { color = function()
          local p = P()
          if not t.collapsed or p.strong then return p.shade:alpha(0) end
          return A.shade(0.16)()
        end, blur = function() return t.collapsed and 12 or 0 end,
          offset_x = function() return t.collapsed and (t.mirrored and -2 or 2) or 0 end } })
    end,
    inspector = function(t)
      return band(t, function() return P().secondary_sidebar_bg end,
        { { "start", function() return P().secondary_sidebar_border end } })
    end,
  }
end
