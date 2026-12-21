-- The material skin's accordion: a section header on the raised tone
-- while open, rounded at the list's ends, an on-surface state layer under
-- the pointer, and a chevron that turns over, in the primary while open.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local effects = theme.motion.effects or theme.motion.spring
  local function num(v, d) v = get(v) return type(v) == "number" and v or d end

  --- An accordion's section header, `spec.header_height` tall (46):
  --- `spec.first` and `spec.last` round the list's ends (both when
  --- neither is given), `spec.over_header()` keeps the state layer to
  --- the header, `spec.icon` before the title.
  function S.accordion(t, spec)
    local H = num(spec.header_height, 46)
    local R = draw.corner("large").radius
    local top = spec.first ~= false and R or 0
    local function bottom() return spec.last ~= false and not t.expanded and R or 0 end
    local function over() return t.hovered == true and (spec.over_header == nil or spec.over_header()) end
    local function width() return t.width or 0 end
    local left = spec.icon and 52 or 16
    local header = { width = width, height = H,
      draw.text { x = left, anchors = { vertical_center = true }, elide = "right", text = spec.title or "",
        width = function() return math.max(60, width() - left - 48) end, font_weight = 500,
        color = function() return P().ink end },
      draw.surface { anchors = { fill = true, margins = 2 }, size = "small", z = 5, t = t, focus = true,
        border = { width = 0 } } }
    if spec.icon then
      header[#header + 1] = draw.icon(spec.icon, 20, function() return P().ink_dim end,
        { x = 18, y = (H - 20) / 2, width = 20, height = 20 })
    end
    return {
      background = draw.surface { width = width, height = H, size = "large", radius = { top, top, bottom, bottom },
        fill = function() local p = P() return t.expanded and p.surface_raised or fade(p.ink, 0) end, fill_motion = effects,
        t = t, on = { hover = over, press = function() return t.down == true and over() end },
        states = { hover = function() return fade(P().ink, 0.08) end, press = function() return fade(P().ink, 0.1) end } },
      header = ui.Item(header),
      indicator = ui.Item { x = function() return width() - 40 end, y = (H - 24) / 2, width = 24, height = 24,
        rotation = function() return t.expanded and 180 or 0 end, behavior = { rotation = draw.timing("disclose") },
        draw.icon("expand_more", 24, function() return t.expanded and P().accent_text or P().ink_dim end) },
    }
  end
end
