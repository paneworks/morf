-- The material skin's window chrome, M3's: a floating window lifted on a
-- wide soft shade, deeper while it is active, with no edge but in high
-- contrast; its corners the window's, square on a screen edge or a tile;
-- the header bar on the header tone with no rule; the title buttons'
-- glyphs Material Symbols Rounded (a bar, a square, two squares once
-- maximized, a cross); resize edges that draw nothing. The dialog,
-- popover, menu, tooltip and drop-down list are the skin's popup grounds.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P = theme.P
  local function corner(t, i) return function() local c = t.corners return c and c[i] or 0 end end
  local function framed(t) return (t.left or 0) + (t.top or 0) + (t.right or 0) + (t.bottom or 0) > 0 end
  local function active(t) return t.activated ~= false end

  --- A surface on the window's box inside the frame, its corners the window's.
  local function on_box(t, props)
    props.x = function() return t.left or 0 end
    props.y = function() return t.top or 0 end
    props.width = function() return t.width or 0 end
    props.height = function() return t.height or 0 end
    props.size = "large"
    props.radius = { corner(t, 1), corner(t, 2), corner(t, 3), corner(t, 4) }
    props.visible = function() return framed(t) end
    return draw.surface(props)
  end

  --- A popup's ground as the skin's Popup draws it for `widget`.
  local function look(widget)
    return function(t, spec)
      local s = {}
      for k, v in pairs(spec or {}) do s[k] = v end
      s.widget = widget
      local slots = S.Popup(t, s)
      for name, part in pairs(slots) do
        if name ~= "background" and type(part) ~= "function" then ui.destroy(part, true) end
      end
      return slots.background
    end
  end

  local GLYPHS = { minimize = "remove", close = "close" }
  S.Window = {
    size = { margin = 24, grip = 8 },
    shadow = function(t)
      return on_box(t, { z = -2, fill = function() return P().surface end,
        depth = { "shadow", offset_y = function() return active(t) and 4 or 1 end,
          blur = function() return active(t) and 18 or 8 end,
          opacity = function() return P().strong and 0 or (active(t) and 0.34 or 0.18) end } })
    end,
    frame = function(t)
      return on_box(t, { z = 90, border = { width = function() return P().strong and 1 or 0 end,
        color = function() return P().ink end } })
    end,
    header_bar = function(_, spec)
      return draw.surface { anchors = { fill = true }, size = "none",
        fill = spec.color or function() return P().header end,
        draw.surface { anchors = { left = true, right = true, bottom = true }, height = 1, size = "none",
          visible = function() return P().strong end, fill = function() return P().ink end } }
    end,
    title_button = function(t, spec)
      local function name()
        if spec.name ~= "maximize" then return GLYPHS[spec.name] end
        return (t.maximized or t.fullscreen) and "filter_none" or "crop_square"
      end
      if not (GLYPHS[spec.name] or spec.name == "maximize") then return nil end
      return draw.icon(name, 18, function() return P().ink end, { anchors = { center_in = true } })
    end,
    resize_edge = function() return ui.Item { anchors = { fill = true } } end,
    dialog = look("dialog"),
    popover = look("popover"),
    menu = look("popover_menu"),
    tooltip = look("tooltip"),
    dropdown_list = look("dropdown"),
  }
end
