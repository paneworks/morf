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
  local seq = 0
  local function key(name) seq = seq + 1 return "kit.default.disclosure." .. name .. "." .. seq end

  --- The content fading as it is revealed or hidden: a mask on `node`
  --- (the control) while it moves -- the header whole, the content part
  --- fading in after the header (or out) -- taken away once it settles.
  --- Returns a node to put in a slot, which owns the watch.
  local function reveal(t, node, H)
    local owner = ui.Item {}
    local was = t.expanded
    morf.effect(key("reveal"), function()
      local now = t.expanded
      if now == was then return end
      was = now
      if theme.reduced or not node then return end
      local part = ui.Rect { anchors = { fill = true, top_margin = H }, color = "#ffffff", opacity = now and 0 or 1 }
      local mask = ui.Item { anchors = { fill = true },
        ui.Rect { anchors = { left = true, right = true, top = true }, height = H, color = "#ffffff" }, part }
      node.mask = mask
      morf.animation.play { { node = part, property = "opacity", to = now and 1 or 0,
        duration = now and 320 or 140, easing = now and theme.ease.decelerate or "linear" },
        on_finished = function() if node.mask == mask then node.mask = nil end end }
    end, { owner = owner })
    return owner
  end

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
      indicator = ui.Item { chevron(t, H, 20), reveal(t, node, H) },
    }
  end

  --- AdwExpanderRow's header: a boxed-list row holding the title, a dim
  --- subtitle and the chevron, which grows round the content (laid on the
  --- card's shade), a hairline between them once open.
  function S.expander_row(t, spec, node)
    local H = spec.header_height or 52
    local sub = spec.subtitle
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
            return p.card_bg:mix(morf.color("#000006"), p.strong and 0 or (p.dark and 0.18 or 0.035))
          end },
        ui.Rect { width = function() return t.width end, height = H, radius = R.large, color = wash(t),
          behavior = { color = quick() } } },
      header = ui.Item { width = function() return t.width end, height = H,
        title(spec, start, H, lines({ y = sub and (H / 2 - theme.size.normal * 1.3) or nil, width = width },
          spec.title_lines)),
        sub and draw.text(lines({ x = start, y = H / 2 + 1, text = sub, font_size = theme.size.small, color = dim,
          width = width, elide = "right" }, spec.subtitle_lines)) or nil,
        ring(t, R.large, H) },
      indicator = ui.Item { chevron(t, H, 20, { color = function() return t.expanded and P().accent or P().dim_fg end }),
        reveal(t, node, H) },
      content = ui.Rect { y = H, width = function() return t.width end, height = 1,
        color = function() return P().border end, opacity = function() return t.expanded and 1 or 0 end,
        behavior = { opacity = quick() } },
    }
  end

  --- A revealer's content pouring down from its top edge as it grows, and
  --- draining back up as it shrinks: while it moves, the control wears a
  --- mask of liquid whose front hangs in drops just short of the edge the
  --- control has reached; at rest it wears none.
  local DRIPS = { { 0.1, 0.7, 16 }, { 0.29, 1, 22 }, { 0.5, 0.6, 15 }, { 0.7, 0.9, 20 }, { 0.9, 0.65, 16 } }
  local function pour(t, node)
    local owner = ui.Item {}
    local full, last, settle, shapes = 0, nil, nil, nil
    -- The front: how far the drops hang below the body at height `h`.
    local function hang(h)
      if full <= 0 then return 0 end
      return math.min(h, 20 * math.sin(math.pi * math.max(0, math.min(1, h / full))))
    end
    local function shape(h)
      local W, drop = node.layout_width or 0, hang(h)
      local level = h - drop
      local body = shapes[1]
      body.x, body.y, body.width, body.height = -4, -4, W + 8, math.max(1e-3, level + 4)
      for i, drip in ipairs(DRIPS) do
        local s, d = shapes[i + 1], drip[3]
        s.x, s.y, s.width, s.height = W * drip[1] - d / 2, level - d, d, math.max(1e-3, d + drop * drip[2])
      end
    end
    -- (Made afresh each time: taking a mask away destroys it.)
    local function make()
      shapes = { ui.SdfShape { shape = "box" } }
      for _ = 1, #DRIPS do shapes[#shapes + 1] = ui.SdfShape { shape = "capsule", operation = "smooth_union" } end
      return ui.Sdf { fill_color = "#ffffff", blend = 14, table.unpack(shapes) }
    end
    -- Masked from the first frame it moves until it has kept still a moment;
    -- the height it rests at open is the one its drops are scaled to.
    morf.effect(key("pour"), function()
      local now, open = node.layout_height or 0, t.expanded
      if last == nil then
        last = now
        if open then full = now end
        return
      end
      if now == last then return end
      last = now
      if not shapes then node.mask = make() end
      shape(now)
      if settle then settle:cancel() end
      settle = morf.time.timer(60, function()
        settle, shapes = nil, nil
        node.mask = nil
        if t.expanded then full = node.layout_height or 0 end
      end, false)
    end, { owner = owner })
    return owner
  end

  --- GtkRevealer: no header, only its content, fading as it is revealed;
  --- `transition_type = "slide_down"` (AdwBanner's), pouring down instead.
  function S.revealer(t, spec, node)
    local slide = spec.transition_type == "slide_down" and not theme.reduced and node
    return { background = slide and pour(t, node) or reveal(t, node, 0), header = ui.Item {}, indicator = ui.Item {} }
  end

  --- Any other disclosure: the expander's row.
  S.Disclosure = S.expander
end
