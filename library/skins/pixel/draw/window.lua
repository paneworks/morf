-- The pixel skin's windows. The Shell archetype: the window's ground; a
-- header bar and toolbars over a rule one cell thick; a sidebar in the side
-- tone that, as a drawer, lifts off the page on a hard shadow; the
-- inspector in the side tone; a banner in the accent; the window's edge the
-- strong line. Every Shell widget is drawn here, by widget, through the
-- archetype. The Window chrome: a floating window with stepped corners
-- (square where it meets a screen edge or a tile) on a hard shadow three
-- cells deep, two while inactive; title buttons as icons; resize edges that
-- draw nothing; and the popup grounds of skins.pixel.draw.popup.
local ui = require("morf.ui")

local SHELLS = { "application_window", "header_bar", "toolbar_view", "navigation_split_view", "overlay_split_view",
  "breakpoint_bin", "clamp", "multi_layout_view" }
-- The widgets that are a whole window, and those whose page has a ground
-- of its own beside a sidebar.
local WINDOW = { application_window = true }
local PAGED = { navigation_split_view = true, overlay_split_view = true, multi_layout_view = true }

return function(S, theme, draw)
  local P, fade = theme.P, draw.fade
  local px = require("skins.pixel.parts")(theme, draw)
  local GRID = px.GRID

  local line, quiet = px.line, px.rule
  -- A rule one cell thick in `color` along one edge of what it is in: `side`
  -- "top", "bottom", "start" or "end" (mirrored right to left).
  local function rule(t, side, color)
    if side == "top" or side == "bottom" then
      return ui.Rect { anchors = { left = true, right = true, [side] = true }, height = GRID, z = 5, color = color }
    end
    return ui.Rect { anchors = { top = true, bottom = true, right = (side == "end") ~= (t.mirrored == true),
      left = (side == "end") == (t.mirrored == true) }, width = GRID, z = 5, color = color }
  end

  -- A bar's ground by its edge's style: none when flat, the header tone
  -- over the rule when raised.
  local function bar(edge, which)
    return function(t)
      local function flat() return (t[which .. "_bar_style"] or "raised") == "flat" end
      return draw.surface { anchors = { fill = true }, size = "none",
        fill = function() return flat() and fade(P().ink, 0) or P().headerbar_bg end,
        rule(t, edge, function() return flat() and fade(P().ink, 0) or quiet() end) }
    end
  end

  local function frame(widget)
    return {
      background = function()
        return draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().window_bg end }
      end,
      toasts = WINDOW[widget] and function()
        return draw.surface { anchors = { fill = true }, z = 60, size = "none", border = { color = line } }
      end or nil,
      content = PAGED[widget] and function()
        return draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().window_bg end }
      end or nil,
      header_bar = bar("bottom", "top"), toolbar_top = bar("bottom", "top"),
      toolbar_bottom = bar("top", "bottom"), bottom_bar = bar("top", "bottom"),
      banner = function(t)
        return draw.surface { anchors = { fill = true }, size = "none",
          fill = function() return P().accent_soft end, rule(t, "bottom", quiet) }
      end,
      sidebar = function(t)
        return draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().sidebar_bg end,
          depth = px.shadow(function() return t.collapsed == true end),
          rule(t, "end", function() return t.collapsed and line() or quiet() end) }
      end,
      inspector = function(t)
        return draw.surface { anchors = { fill = true }, size = "none",
          fill = function() return P().secondary_sidebar_bg end,
          rule(t, "start", quiet) }
      end,
    }
  end

  local FRAMES = {}
  for _, widget in ipairs(SHELLS) do
    FRAMES[widget] = frame(widget)
    S[widget] = nil
  end

  --- Every Shell widget's grounds, by its widget.
  function S.Shell(t, spec, node)
    local slots = FRAMES[spec.widget] or FRAMES.application_window
    local out = {}
    for name, make in pairs(slots) do out[name] = make(t, spec, node) end
    return out
  end

  -- The window's box on its surface, inside the frame, cut at its corners.
  local function box(props, t)
    local function corner(i) return function() local c = t.corners return c and c[i] or 0 end end
    props.x, props.y = function() return t.left or 0 end, function() return t.top or 0 end
    props.width, props.height = function() return t.width or 0 end, function() return t.height or 0 end
    props.size, props.radius = "large", { corner(1), corner(2), corner(3), corner(4) }
    props.visible = function() return (t.left or 0) + (t.top or 0) + (t.right or 0) + (t.bottom or 0) > 0 end
    return props
  end
  local function ink() return P().window_fg end
  local shadow = px.shadow(nil, 3)
  local looks = {}
  for slot, widget in pairs { dialog = "dialog", popover = "popover", menu = "popover_menu", tooltip = "tooltip",
    dropdown_list = "dropdown" } do
    looks[slot] = function(t, spec) return px.popup(widget, t, spec) end
  end

  S.Window = {
    size = { margin = 4 * GRID, grip = 8 },
    shadow = function(t)
      local deep = { "shadow", color = shadow.color, offset_x = function() return t.activated == false and 2 * GRID or 3 * GRID end }
      deep.offset_y = deep.offset_x
      return draw.surface(box({ z = -2, fill = function() return P().window_bg end, depth = deep }, t))
    end,
    frame = function(t)
      return draw.surface(box({ z = 90, border = { color = line } }, t))
    end,
    header_bar = function(_, spec)
      return draw.surface { anchors = { fill = true }, size = "none",
        fill = spec.color or function() return P().headerbar_bg end,
        rule({}, "bottom", quiet) }
    end,
    title_button = function(t, spec)
      if spec.name == "maximize" then
        return draw.icon(function() return (t.maximized or t.fullscreen) and "copy" or "square" end, 16, ink,
          { anchors = { center_in = true } })
      end
      return draw.icon(spec.name == "minimize" and "remove" or "close", 16, ink, { anchors = { center_in = true } })
    end,
    resize_edge = function() return ui.Item { anchors = { fill = true } } end,
    dialog = looks.dialog, popover = looks.popover, menu = looks.menu, tooltip = looks.tooltip,
    dropdown_list = looks.dropdown_list,
  }
end
