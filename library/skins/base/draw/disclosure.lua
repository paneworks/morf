-- The default kit's Disclosure skin, in the Adwaita manner: a GtkExpander's
-- flat row with its chevron, an expander row's card, a revealer that is
-- only its content. The archetype opens and closes; the glue grows the
-- control to its content on a spring. Every look turns its indicator as
-- it opens, and while the content is growing or shrinking it fades with
-- it: for that moment the control wears a mask whose content part fades
-- (nothing is masked at rest).
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local R = theme.radius
  local get, quick = draw.get, draw.quick
  local turn = draw.spring(320, 36)

  local function ink() return P().window_fg end
  local function dim() return P().dim_fg end
  local function wash(t)
    return function()
      local p = P()
      if t.down then return fade(p.window_fg, p.wash.active) end
      return t.hovered and fade(p.window_fg, p.wash.hover) or fade(p.window_fg, 0)
    end
  end
  local function ring(t, radius, H)
    return ui.Rect { width = function() return t.width end, height = H, radius = radius, color = "transparent", z = 5,
      border_width = function() return t.visual_focus and 2 or 0 end,
      border_color = function() local p = P() return p.strong and p.focus or fade(p.focus, 0.6) end }
  end
  local function chevron(t, H, size, props)
    props = props or {}
    local item = ui.Item { x = props.x or function() return (t.width or 0) - size - 12 end, y = (H - size) / 2,
      width = size, height = size,
      rotation = function() return t.expanded and (props.open or 180) or (props.closed or 0) end,
      behavior = { rotation = turn },
      draw.icon(props.icon or "expand_more", size, props.color or dim) }
    return item
  end
  local function title(spec, x, H, props)
    props = props or {}
    props.x, props.text = x, spec.title or ""
    props.y = props.y or (H - (props.font_size or theme.size.normal) * 1.4) / 2
    props.font_size = props.font_size or theme.size.normal
    props.color = props.color or ink
    if props.width then props.elide = "right" end
    return draw.text(props)
  end
  local function room(t, used) return function() return math.max(0, (t.width or 0) - used) end end

  --- GtkExpander: a flat row, the title and a chevron that turns over.
  function S.expander(t, spec, node)
    local H = spec.header_height or 44
    return {
      background = ui.Rect { width = function() return t.width end, height = H, radius = R.large, color = wash(t),
        behavior = { color = quick() } },
      header = ui.Item { width = function() return t.width end, height = H,
        title(spec, 12, H, { width = room(t, 56) }), ring(t, R.large, H) },
      indicator = ui.Item { chevron(t, H, 20), draw.motion.reveal(t, node, { header = H }) },
    }
  end

  --- AdwExpanderRow's header: a boxed-list row holding the title, a dim
  --- subtitle and the chevron, which grows round the content (laid on the
  --- card's shade), a hairline between them once open.
  function S.expander_row(t, spec, node)
    local H = spec.header_height or 52
    -- Room the row's own prefixes (`header_start`) and suffixes
    -- (`header_end`) take at the header's ends.
    local function start() return 12 + (get(spec.header_start) or 0) end
    local function width() return math.max(0, (t.width or 0) - 60 - (get(spec.header_start) or 0) - (get(spec.header_end) or 0)) end
    local function lines(props, n)
      if n then props.wrap, props.max_lines = true, n > 0 and n or nil end
      return props
    end
    return {
      background = ui.Item { anchors = { fill = true },
        ui.Rect { y = H, width = function() return t.width end,
          height = function() return math.max(0, (t.height or 0) - H) end,
          color = function()
            local p = P()
            return morf.color("#000006"):alpha(p.strong and 0 or (p.dark and 0.18 or 0.035))
          end },
        ui.Rect { width = function() return t.width end, height = H, radius = R.large, color = wash(t),
          behavior = { color = quick() } } },
      -- The title, and a subtitle under it while there is one, made again when set.
      header = require("lib.kit.props").fill(ui.Item { width = function() return t.width end, height = H,
        ring(t, R.large, H) }, "kit.default.expander.header." .. tostring(node), function()
        return { get(spec.subtitle), get(spec.title_lines), get(spec.subtitle_lines) }
      end, function(v)
        local sub = v[1]
        if sub == "" then sub = nil end
        return { title(spec, start, H, lines({ y = sub and (H / 2 - theme.size.normal * 1.3) or nil, width = width },
            v[2])),
          sub and draw.text(lines({ x = start, y = H / 2 + 1, text = tostring(sub), font_size = theme.size.small,
            color = dim, width = width, elide = "right" }, v[3])) or nil }
      end),
      indicator = ui.Item { chevron(t, H, 20, { color = function() return t.expanded and P().accent or P().dim_fg end }),
        draw.motion.reveal(t, node, { header = H }) },
      content = ui.Rect { y = H, width = function() return t.width end, height = 1,
        color = function() return P().border end, opacity = function() return t.expanded and 1 or 0 end,
        behavior = { opacity = quick() } },
    }
  end

  --- GtkRevealer: no header, only its content, fading as it is revealed;
  --- `transition_type = "slide_down"` (AdwBanner's), pouring down instead.
  function S.revealer(t, spec, node)
    local slide = spec.transition_type == "slide_down" and not theme.reduced and node
    return { background = slide and draw.motion.reveal(t, node, { edge = "top" }) or draw.motion.reveal(t, node, { header = 0 }),
      header = ui.Item {}, indicator = ui.Item {} }
  end

  --- Any other disclosure: the expander's row.
  S.Disclosure = S.expander
end
