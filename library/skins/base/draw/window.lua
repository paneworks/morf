-- The default kit's window chrome, in the libadwaita manner: a floating
-- window's soft shadow in the frame round it and a hairline at its edge,
-- its corners rounded but where it meets a screen edge or a tile; the
-- header bar's ground over a shade line; the title buttons' glyphs (a low
-- bar, an open square, two squares once maximized); resize edges that draw
-- nothing. The dialog, popover, menu, tooltip and drop-down list are the
-- skin's popup looks, found along the current skin's chain.
--
-- Each slot is `(t, spec)`: `t` the window's live state -- `maximized`,
-- `fullscreen`, `activated`, `tiled_left` .. `tiled_bottom`, the frame
-- shown (`left`, `top`, `right`, `bottom`), the window's `width` and
-- `height` and its `corners` ({ tl, tr, br, bl }) -- and `spec` the piece's
-- settings (`name` of a title button, `edge` of a resize edge, `color` of
-- a header bar).
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local function shade(a) return morf.color("#000000"):alpha(a) end
  local function corner(t, i) local c = t.corners return c and c[i] or 0 end
  -- The window's box on the surface, inside the frame, a surface cut at
  -- the window's corners.
  local function box(props, t)
    props.x = function() return t.left or 0 end
    props.y = function() return t.top or 0 end
    props.width = function() return t.width or 0 end
    props.height = function() return t.height or 0 end
    props.size = "none"
    props.radius = { function() return corner(t, 1) end, function() return corner(t, 2) end,
      function() return corner(t, 3) end, function() return corner(t, 4) end }
    return draw.surface(props)
  end
  -- A title button's glyph, the field `props` 16 px across.
  local function glyph(props)
    props.anchors, props.width, props.height = { center_in = true }, 16, 16
    return ui.Sdf(draw.edged(props))
  end
  local function framed(t) return (t.left or 0) + (t.top or 0) + (t.right or 0) + (t.bottom or 0) > 0 end

  -- A popup look of the current skin, its ground alone.
  local function look(widget)
    return function(t, spec, node, send)
      local found = require("lib.kit.skin").find(widget)
      local slots = type(found) == "function" and found(t, spec or {}, node, send) or nil
      if not slots then return nil end
      for name, part in pairs(slots) do
        if name ~= "background" and type(part) ~= "function" then ui.destroy(part, true) end
      end
      return slots.background
    end
  end

  S.Window = {
    -- The frame round a floating window: shadow, and how far into it a
    -- resize edge reaches.
    size = { margin = 20, grip = 8 },
    -- Under the window, in the frame: its shadow, deeper while active.
    shadow = function(t)
      return box({ z = -2, visible = function() return framed(t) end,
        fill = function() return P().window_bg end,
        shadow = { offset_y = 2, blur = function() return t.activated == false and 8 or 14 end, color = function()
          local p = P()
          if p.strong then return shade(0) end
          return shade((p.dark and 0.42 or 0.16) * (t.activated == false and 0.6 or 1))
        end } }, t)
    end,
    -- Over the window: its edge, a hairline along the rounded box.
    frame = function(t)
      return box({ z = 90, visible = function() return framed(t) end, border = { width = 1,
        color = function() local p = P() return p.strong and p.border or fade(p.shade, p.dark and 0.9 or 0.6) end } }, t)
    end,
    header_bar = function(_, spec)
      return ui.Rect { anchors = { fill = true }, color = spec.color or function() return P().headerbar_bg end,
        ui.Rect { anchors = { left = true, right = true, bottom = true }, height = 1,
          color = function() return P().headerbar_shade end } }
    end,
    title_button = function(t, spec)
      local tokens = require("lib.kit.tokens")
      local ink = tokens.color("window_fg")
      local function r(v) return function() return (tokens.shape("button_radius") or 0) == 0 and 0 or v end end
      if spec.name == "minimize" then
        return glyph { fill_color = ink, ui.SdfShape { shape = "box", x = 3, y = 10, width = 10, height = 1.75, radius = r(0.875) } }
      end
      if spec.name == "maximize" then
        local function restored() return not (t.maximized or t.fullscreen) end
        local function stacked() return not restored() end
        return ui.Item { anchors = { center_in = true }, width = 16, height = 16,
          glyph { visible = restored, fill_color = "transparent", stroke_color = ink, stroke_width = 1.75,
            stroke_alignment = "inside", ui.SdfShape { shape = "box", x = 3.5, y = 3.5, width = 9, height = 9, radius = r(1.5) } },
          glyph { visible = stacked, fill_color = ink,
            ui.SdfShape { shape = "box", x = 5.5, y = 2.5, width = 8, height = 1.5 },
            ui.SdfShape { shape = "box", x = 12, y = 2.5, width = 1.5, height = 8 } },
          glyph { visible = stacked, fill_color = "transparent", stroke_color = ink, stroke_width = 1.5,
            stroke_alignment = "inside", ui.SdfShape { shape = "box", x = 2.5, y = 5.5, width = 8, height = 8, radius = r(1.5) } } }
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
