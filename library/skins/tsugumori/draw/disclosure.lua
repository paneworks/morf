-- The tsugumori skin's accordion, halo's Tsugumori: each section's head a
-- chamfered plate on the panel ground edged in the line, in the primary
-- under the pointer and while open with a lit bar down its start, its
-- number and title in capitals, and a chevron that turns over in held
-- steps. Every other disclosure is the base skin's.
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local function num(v, d) v = get(v) return type(v) == "number" and v or d end
  local function eased(steps)
    if theme.reduced then return { duration = 0 } end
    return { duration = theme.duration.small, easing = fx.stepped(steps or 2) }
  end

  --- An accordion's section header, `spec.header_height` tall (46):
  --- `spec.index` numbers it, `spec.icon` before the title,
  --- `spec.over_header()` keeps the pointer's tone to the header.
  function S.accordion(t, spec)
    local H = num(spec.header_height, 46)
    local function width() return t.width or 0 end
    local function over() return t.hovered == true and (spec.over_header == nil or spec.over_header()) end
    local function open() return t.expanded == true end
    local title = tostring(spec.title or ""):upper()
    if spec.index then title = ("%02d | %s"):format(spec.index, title) end
    local left = spec.icon and 40 or 16
    local header = { width = width, height = H,
      draw.text { x = left, anchors = { vertical_center = true }, elide = "right", text = title,
        width = function() return math.max(60, width() - left - 40) end, font_size = theme.size.small,
        font_weight = 500, letter_spacing = 1,
        color = function() local p = P() return open() and p.accent_text or p.ink end } }
    if spec.icon then
      header[#header + 1] = draw.icon(spec.icon, 16, function() return P().ink_dim end,
        { x = 16, y = (H - 16) / 2, width = 16, height = 16 })
    end
    return {
      background = ui.Item { width = width, height = H,
        draw.surface { anchors = { fill = true, margins = 2 }, size = "small", t = t, focus = true,
          fill = function() local p = P() return over() and p.hover or p.surface_side end, fill_motion = eased(),
          border = { width = 1, color = function()
            local p = P()
            return (open() or over()) and p.accent_fill or p.line_strong
          end } },
        ui.Sdf(draw.edged { x = 2, y = 8, width = 8, height = H - 16, visible = open,
          fill_color = function() return P().accent_fill end, glow_color = function() return fade(P().accent_fill, 0.6) end,
          glow_radius = 6, ui.SdfShape { shape = "box", x = 0, width = 3, anchors = { top = true, bottom = true } } }) },
      header = ui.Item(header),
      indicator = ui.Item { x = function() return width() - 32 end, y = (H - 18) / 2, width = 18, height = 18,
        rotation = function() return open() and 180 or 0 end, behavior = { rotation = eased(2) },
        draw.icon("expand_more", 18, function() return P().accent_fill end) },
    }
  end
end
