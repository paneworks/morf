-- The adwaita skin's window chrome, libadwaita's client-side decorations:
-- a floating window's shadow (14 px soft, fainter while in the backdrop)
-- and its edge (a hairline, the border in high contrast, the ink at 15 %
-- once tiled), its corners squared where a side meets a tile or the
-- screen; the header bar's ground over its shade line, its backdrop tone
-- while inactive; the title buttons' glyphs (window-minimize, -maximize,
-- -restore and -close, symbolic) that the header bar sets in their 24 px
-- circles and hides when the compositor cannot honour them; resize edges
-- that draw nothing; and the grounds a dialog, popover, menu, tooltip and
-- drop-down list stand on.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local A = require("skins.adwaita.parts")(theme, draw)
  local P, fade = theme.P, draw.fade
  local BLACK = morf.color("#000000")
  local function eased() return theme.motion.transition or A.quick() end
  local function corner(t, i) return function() local c = t.corners return c and c[i] or 0 end end
  local function framed(t) return (t.left or 0) + (t.top or 0) + (t.right or 0) + (t.bottom or 0) > 0 end
  local function tiled(t) return t.tiled_left or t.tiled_right or t.tiled_top or t.tiled_bottom end
  local function whole(t) return t.maximized or t.fullscreen end

  --- A surface over the window's box inside the frame, cut to its corners.
  local function box(t, props)
    props.x = function() return t.left or 0 end
    props.y = function() return t.top or 0 end
    props.width = function() return t.width or 0 end
    props.height = function() return t.height or 0 end
    props.size = "large"
    props.radius = { corner(t, 1), corner(t, 2), corner(t, 3), corner(t, 4) }
    return draw.surface(props)
  end

  --- A glyph of the title buttons: `parts` boxes (x, y, w, h, rotation,
  --- outlined) in a 16 px field of the header bar's ink.
  local function glyph(parts, visible)
    local node = draw.surface { anchors = { center_in = true }, width = 16, height = 16, size = "none", plate = false,
      visible = visible }
    local field = draw.surface_of(node).field
    local function ink() return P().headerbar_fg or P().window_fg end
    for _, g in ipairs(parts) do
      local outline = g[6]
      ui.reparent(ui.SdfShape { shape = "box", x = g[1], y = g[2], width = g[3], height = g[4], rotation = g[5] or 0,
        radius = outline and 2 or 1, fill_color = outline and "transparent" or ink,
        stroke_color = outline and ink or nil, stroke_width = outline and 2 or nil, operation = "union" }, field)
    end
    return node
  end

  local GLYPHS = {
    minimize = { { 4, 10, 8, 2 } },
    maximize = { { 3, 3, 10, 10, 0, true } },
    restore = { { 5, 2, 9, 2 }, { 12, 2, 2, 9 }, { 2, 5, 9, 9, 0, true } },
    close = { { 2, 7, 12, 2, 45 }, { 2, 7, 12, 2, -45 } },
  }

  S.Window = {
    size = { margin = 20, grip = 8 },
    shadow = function(t)
      return box(t, { z = -2, fill = function() return P().window_bg end,
        visible = function() return framed(t) and not whole(t) end,
        shadow = { blur = function() return t.activated == false and 10 or 14 end, spread = 5,
          color = function()
            if tiled(t) then return BLACK:alpha(0) end
            return BLACK:alpha(t.activated == false and 0.08 or 0.15)
          end },
        behavior = { shadow_color = eased(), shadow_blur = eased() } })
    end,
    frame = function(t)
      return box(t, { z = 90, visible = function() return framed(t) and not whole(t) end,
        border = { width = 1, color = function()
          local p = P()
          if tiled(t) then return fade(p.window_fg, 0.15) end
          if p.strong then return p.border end
          return p.dark and A.white:alpha(0.07) or BLACK:alpha(0.05)
        end } })
    end,
    header_bar = function(t, spec)
      local node = draw.surface { anchors = { fill = true }, size = "none", fill_motion = eased(),
        fill = spec.color or function()
          local p = P()
          return t.activated == false and (p.headerbar_backdrop or p.headerbar_bg) or p.headerbar_bg
        end }
      ui.reparent(draw.box({ anchors = { left = true, right = true, bottom = true }, height = 1,
        fill_color = function() local p = P() return p.strong and p.border or p.headerbar_shade end }, "none", 0),
        draw.surface_of(node).field)
      return node
    end,
    title_button = function(t, spec)
      if spec.name == "maximize" then
        local function restored() return not whole(t) end
        return ui.Item { anchors = { center_in = true }, width = 16, height = 16,
          glyph(GLYPHS.maximize, restored), glyph(GLYPHS.restore, function() return not restored() end) }
      end
      return GLYPHS[spec.name] and glyph(GLYPHS[spec.name]) or nil
    end,
    resize_edge = function() return ui.Item { anchors = { fill = true } } end,
    dialog = function() return A.ground("dialog", { radius = theme.radius.window }) end,
    popover = function() return A.ground("popover", { radius = theme.radius.popover }) end,
    menu = function() return A.ground("popover", { radius = theme.radius.popover }) end,
    tooltip = function() return A.ground("tooltip", { radius = theme.radius.tooltip }) end,
    dropdown_list = function() return A.ground("popover", { radius = theme.radius.popover }) end,
  }
end
