-- The default kit's Navigation skin, in the Adwaita manner. Every widget
-- moves its pages its own way: a navigation view's new page slides over
-- the old one, which drifts back and dims; a view stack pours the new page
-- over the old; a stack cuts or cross-fades as it is told
-- (`transition_type`); a carousel and a tab view slide their pages side by
-- side. With `chrome = true` in its spec a navigation view also draws a
-- header with a back button and the page's title on a window's ground, and
-- a carousel its dots and arrows; a composite that
-- draws its own leaves `chrome` out. The page's name is
-- `spec.titles[name]`, or the name itself.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local SH = theme.shape or {}
  local quick = draw.quick
  local function slide() return draw.timing("slide") end
  local function names_of(spec)
    local out = {}
    for _, name in ipairs(type(spec.pages) == "table" and spec.pages or {}) do
      if type(name) == "string" then out[#out + 1] = name end
    end
    return out
  end
  local function index_of(t, spec)
    for i, name in ipairs(names_of(spec)) do if name == t.current then return i end end
    return 0
  end
  local function title_of(spec, name)
    local titles = spec.titles or {}
    local text = titles[name] or tostring(name or "")
    return (text:gsub("^%l", string.upper))
  end

  -- -------------------------------------------------------- transitions --

  -- ------------------------------------------------------------ chrome --

  local function hairline(y)
    return ui.Rect { anchors = { left = true, right = true }, y = y, height = 1,
      color = function() local p = P() return p.strong and p.border or fade(p.border, 0.8) end }
  end

  --- A flat round back button that shows while there is somewhere to go
  --- back to, sliding in from the left.
  local function back_button(t, send, x, y)
    return ui.MouseArea { x = x, y = y, width = 34, height = 34, cursor = "pointer",
      accessible_role = "button", accessible_name = "Back",
      visible = function() return t.can_go_back end,
      opacity = function() return t.can_go_back and 1 or 0 end,
      on_clicked = function() send("pop") end,
      behavior = { opacity = quick() },
      draw.surface { anchors = { fill = true }, size = "full", fill = draw.wash("hover") },
      draw.icon("arrow_back", 20, function() return P().window_fg end, { anchors = { center_in = true } }) }
  end

  --- A header bar: the back button, the current page's title centred
  --- (cross-fading as it changes), a hairline under it.
  local function header(t, spec, send, opts)
    opts = opts or {}
    local H = opts.height or 44
    local text = draw.text { anchors = { vertical_center = true }, text = function() return title_of(spec, t.current) end, font_weight = 700,
      font_size = opts.size or theme.size.normal, color = function() return P().window_fg end }
    local holder = ui.Item { y = 0, width = function() return t.width end, height = H,
      draw.surface { anchors = { fill = true }, size = "large",
        radius = { draw.corner("large").radius, draw.corner("large").radius, 0, 0 },
        fill = function() return P().headerbar_bg end },
      hairline(H - 1),
      ui.Item { y = 0, height = H,
        x = function()
          if opts.left then return t.can_go_back and 50 or 14 end
          return ((t.width or 0) - (text.layout_width or 0)) / 2
        end,
        behavior = { x = slide() }, text },
    }
    ui.reparent(back_button(t, send, 6, (H - 34) / 2), holder)
    return holder
  end

  local function ground()
    return draw.surface { anchors = { fill = true }, size = "large", fill = function() return P().window_bg end,
      border = { width = function() return P().strong and 2 or 1 end } }
  end

  -- ------------------------------------------------------------ widgets --

  --- AdwNavigationView: the new page slides over the old.
  function S.navigation_view(t, spec, _, send)
    return {
      transition = draw.motion.swap(t, spec, { over = true, under = 0.3 }),
      background = spec.chrome and ground() or nil,
      page = spec.chrome and header(t, spec, send) or nil,
    }
  end

  --- AdwViewStack: the new page pours over the old.
  function S.view_stack(t, spec)
    return {
      transition = draw.motion.swap(t, spec, { pour = true, duration = spec.transition_duration or 460 }),
      background = spec.chrome and ground() or nil,
    }
  end

  --- GtkStack: `transition_type` "crossfade" (the default), "slide_left_right"
  --- or "none".
  function S.stack(t, spec)
    local kind = spec.transition_type or "crossfade"
    if kind == "none" then return { transition = draw.motion.swap(t, spec, { duration = 0 }) } end
    if kind == "slide_left_right" then
      return { transition = draw.motion.swap(t, spec, { in_x = 1, out_x = 1,
        duration = spec.transition_duration or draw.timing("page_slide").duration }) }
    end
    return S.view_stack(t, spec)
  end

  --- AdwTabView: the pages slide side by side (a tab bar draws the tabs).
  function S.tab_view(t, spec)
    return { transition = draw.motion.swap(t, spec, { in_x = 1, out_x = 1, duration = draw.timing("page_slide").duration }) }
  end

  --- AdwCarousel: slides side by side, the old one shrinking back as it
  --- goes; dots under them, an accent pill running to the current one,
  --- and round arrow buttons at the sides.
  function S.carousel(t, spec, _, send)
    local slots = { transition = draw.motion.swap(t, spec, { in_x = 1, out_x = 0.5, out_scale = 0.9, out_opacity = 0,
      fade_out = draw.timing("carousel_fade").duration, duration = draw.timing("carousel").duration }) }
    if not spec.chrome then return slots end
    local names = names_of(spec)
    local DOT, GAP = 8, 10
    local sq = SH.pill == "square"
    local dr = sq and 0 or DOT / 2
    local function row_x() return ((t.width or 0) - (#names * DOT + (#names - 1) * GAP)) / 2 end
    local dots = ui.Item { anchors = { left = true, right = true, bottom = true }, height = 32 }
    for i, name in ipairs(names) do
      ui.reparent(ui.MouseArea { x = function() return row_x() + (i - 1) * (DOT + GAP) - 4 end, y = 8, width = DOT + 8,
        height = 16, cursor = "pointer", accessible_name = title_of(spec, name), on_clicked = function() send("go", name) end,
        draw.surface { x = 4, y = 4, width = DOT, height = DOT, size = "full",
          fill = function() local p = P() return fade(p.window_fg, p.strong and 0.6 or 0.25) end } }, dots)
    end
    -- The accent pill is a liquid drop (draw.motion.body) that runs between dots.
    local pill = draw.motion.body { radius = dr, size = sq and "none" or "full", color = function() return P().accent_bg end }
    ui.reparent(pill.node, dots)
    local was
    morf.effect("kit.default.carousel.pill." .. tostring(pill.track), function()
      local at = math.max(1, index_of(t, spec))
      local box = { row_x() + (at - 1) * (DOT + GAP) - 6, 12, 20, DOT }
      if was and was ~= at then pill.go(box) else pill.place(box) end
      was = at
    end, { owner = pill.track })
    local function arrow(icon, x, event, show)
      return ui.MouseArea { x = x, y = function() return (t.height or 0) - 30 end, width = 28, height = 28,
        cursor = "pointer", accessible_role = "button", accessible_name = event,
        opacity = function() return show() and 1 or 0 end, visible = show, behavior = { opacity = quick() },
        on_clicked = function() send(event) end,
        draw.surface { anchors = { fill = true }, size = "full", fill = draw.wash("hover") },
        draw.icon(icon, 18, function() return P().window_fg end, { anchors = { center_in = true } }) }
    end
    slots.background = ground()
    slots.indicator = dots
    local right = arrow("chevron_right", 0, "next", function() return index_of(t, spec) < #names end)
    right.x = function() return (t.width or 0) - 36 end
    slots.back = ui.Item { anchors = { fill = true },
      arrow("chevron_left", 8, "previous", function() return index_of(t, spec) > 1 end), right }
    return slots
  end

  --- A page change anywhere else: the new page slides a little in from
  --- its side as it fades up over the old one, which fades away. Instant
  --- with motion off.
  function S.Navigation(t, spec)
    return { transition = draw.motion.swap(t, spec, { in_x = 0.06, in_opacity = 0, out_opacity = 0, fade_in = 200,
      fade_out = 120 }) }
  end
end
