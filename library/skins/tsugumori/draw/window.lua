-- The tsugumori skin's window chrome (the contract's `windows.chrome`) on
-- fields: a floating window under the deep shade, edged in the line with
-- brackets on its free corners -- the primary while it is active, the line
-- while not -- and none on a corner that meets a screen edge or a tile;
-- its corners square, as its content is clipped. The header bar in the
-- side tone over a rule with a lit start; the title buttons' glyphs as
-- fields; resize edges that draw nothing; the dialog, popover, menu,
-- tooltip and drop-down grounds the skin's popups wear.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.tsugumori.draw.parts")(theme, draw)
  local P = theme.P
  local function framed(t) return (t.left or 0) + (t.top or 0) + (t.right or 0) + (t.bottom or 0) > 0 end
  -- The window's box on the surface, inside the frame.
  local function box(props, t)
    props.x = function() return t.left or 0 end
    props.y = function() return t.top or 0 end
    props.width = function() return t.width or 0 end
    props.height = function() return t.height or 0 end
    return props
  end
  local function free(t, side) return not (t.maximized or t.fullscreen or t["tiled_" .. side]) end
  -- Each corner's sides: top left, top right, bottom right, bottom left.
  local CORNERS = { { "left", "top" }, { "right", "top" }, { "right", "bottom" }, { "left", "bottom" } }
  -- A bracket on corner `i` of the window, shown while both its sides are free.
  local function bracket(t, i)
    local h, v = CORNERS[i][1], CORNERS[i][2]
    local L = 14
    return ui.Sdf(draw.edged { anchors = { [h] = true, [v] = true }, width = L, height = L, z = 1,
      visible = function() return framed(t) and free(t, h) and free(t, v) end,
      fill_color = function() return t.activated == false and P().line_strong or P().accent_fill end,
      ui.SdfShape { shape = "box", anchors = { [h] = true, [v] = true }, width = L, height = 2 },
      ui.SdfShape { shape = "box", anchors = { [h] = true, [v] = true }, width = 2, height = L } })
  end
  -- A popup look of the skin, its ground alone.
  local function look(widget)
    return function(t, spec)
      local s = {}
      for k, v in pairs(spec or {}) do s[k] = v end
      s.widget = widget
      local slots = (draw.skins or S).Popup(t or {}, s)
      for name, part in pairs(slots) do
        if name ~= "background" and type(part) ~= "function" then ui.destroy(part, true) end
      end
      return slots.background
    end
  end
  -- A title button's glyph, the field `props` 16 px across, hidden while
  -- the compositor refuses capability `cap`.
  local function glyph(t, cap, props)
    props.anchors, props.width, props.height = { center_in = true }, 16, 16
    props.visible = function() local c = t.capabilities return not (cap and type(c) == "table" and c[cap] == false) end
    return ui.Sdf(draw.edged(props))
  end
  local function ink() return P().ink end

  S.Window = {
    size = { margin = 20, grip = 8 },
    shadow = function(t)
      return draw.surface(box({ z = -2, size = "none", visible = function() return framed(t) end,
        fill = function() return P().window_bg end,
        depth = { "shadow", blur = function() return t.activated == false and 12 or 26 end, color = function()
          local p = P()
          return p.shade:alpha(p.strong and 0 or (t.activated == false and 0.6 or 1) * (p.shade.a or 1))
        end } }, t))
    end,
    frame = function(t)
      return ui.Item(box({ z = 90, visible = function() return framed(t) end,
        draw.surface { anchors = { fill = true }, size = "none",
          border = { width = 1, color = function() local p = P() return p.strong and p.border or p.line_strong end } },
        bracket(t, 1), bracket(t, 2), bracket(t, 3), bracket(t, 4) }, t))
    end,
    header_bar = function(_, spec)
      return ui.Item { anchors = { fill = true },
        draw.surface { anchors = { fill = true }, size = "none", fill = spec.color or function() return P().surface_side end },
        H.rule("bottom", function() return P().line end),
        draw.surface { anchors = { left = true, bottom = true }, width = 48, height = 2, size = "none", z = 2,
          fill = H.accent, depth = { "glow", color = H.tint(0.6) } } }
    end,
    title_button = function(t, spec)
      if spec.name == "minimize" then
        return glyph(t, "minimize", { fill_color = ink, ui.SdfShape { shape = "box", x = 3, y = 10, width = 10, height = 2 } })
      end
      if spec.name == "maximize" then
        local function restored() return not (t.maximized or t.fullscreen) end
        return glyph(t, "maximize", { fill_color = "transparent", stroke_color = ink, stroke_width = 1.5,
          stroke_alignment = "inside",
          ui.SdfShape { shape = "box", x = function() return restored() and 3 or 2 end,
            y = function() return restored() and 3 or 5 end,
            width = function() return restored() and 10 or 9 end, height = function() return restored() and 10 or 9 end },
          ui.SdfShape { shape = "box", x = 5, y = 2, width = 9, height = 9,
            opacity = function() return restored() and 0 or 1 end } })
      end
      if spec.name == "close" then
        return glyph(t, nil, { fill_color = ink,
          ui.SdfShape { shape = "box", x = 1.5, y = 7.25, width = 13, height = 1.5, rotation = 45 },
          ui.SdfShape { shape = "box", x = 1.5, y = 7.25, width = 13, height = 1.5, rotation = -45 } })
      end
    end,
    resize_edge = function() return ui.Item { anchors = { fill = true } } end,
    dialog = look("dialog"),
    popover = look("popover"),
    menu = look("popover_menu"),
    tooltip = look("tooltip"),
    dropdown_list = look("dropdown"),
  }
end
