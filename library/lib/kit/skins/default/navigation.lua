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
  local R = theme.radius
  local quick = draw.quick
  local function slide() return draw.spring(380, 40) end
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

  --- The edge of a page sliding over another as a meniscus: a box with a
  --- lens melted onto its leading side, the middle ahead of the corners
  --- while the page is still on its way and flat once it has landed. The
  --- page behind gets the same front in its own box, inverted.
  local function meniscus(front, back, push, W, H, under, d, go)
    local B, c0 = 40, math.max(24, math.min(64, W * 0.1))
    local p0, p1 = push and 1 or 0, push and 0 or 1
    local s0, s1 = push and W or under * W, push and under * W or W
    local function shade() return fade(morf.color("#000006"), P().dark and 0.25 or 0.07) end
    -- The front's mask, the inverted one behind it, and the front's shadow
    -- cast over the page behind, which darkens under the shade.
    local edge = ui.Sdf { anchors = { fill = true }, z = 1001, fill_color = "#00000000", blend = c0 * 0.7,
      shadow_color = function() return fade(morf.color("#000006"), P().dark and 0.5 or 0.16) end, shadow_blur = 14 }
    local dim = ui.Rect { anchors = { fill = true }, z = 1000, color = shade }
    local masks = {}
    for i, shift in ipairs { { 0, 0 }, { s0, s1 }, { s0, s1 } } do
      local mask = i == 3 and edge or ui.Sdf { fill_color = "#ffffff", blend = c0 * 0.7 }
      local box = ui.SdfShape { shape = "box", y = -B, height = H + 2 * B }
      local lens = ui.SdfShape { shape = "ellipse", operation = "smooth_union", y = H * 0.1, height = H * 0.8 }
      ui.reparent(box, mask)
      ui.reparent(lens, mask)
      go(box, "x", shift[1] + c0 * p0, shift[2] + c0 * p1, d)
      go(box, "width", W + B - c0 * p0, W + B - c0 * p1, d)
      go(lens, "x", shift[1], shift[2], d)
      go(lens, "width", 2 * c0 * p0, 2 * c0 * p1, d)
      masks[i] = mask
    end
    front.mask, front.mask_invert = masks[1], false
    back.mask, back.mask_invert = masks[2], true
    ui.reparent(dim, back)
    ui.reparent(edge, back)
    go(dim, "opacity", 1 - p0, 1 - p1, d)
    return { edge, dim }
  end

  --- A transition from `o`: `to` comes from (`in_x` widths along the
  --- direction, `in_y` px, `in_opacity`, `in_scale`), `from` leaves to the
  --- `out_*` values; `over`, the page in front slides the full width behind
  --- a meniscus while the one behind drifts `under` widths; `pour`, the
  --- new page floods over the old from the side it comes from, through a
  --- mask of drops melted into one front, the middle one leading; the old
  --- one is shown only past the front.
  local function mover(t, spec, o)
    local latest
    -- Which pour last masked a page: one that finishes (or is cut short)
    -- takes away only the masks still its own.
    local owner, pours = setmetatable({}, { __mode = "k" }), 0
    local function width(node) return tonumber(draw.get(spec.width)) or (node and node.layout_width) or t.width or 400 end
    return function(from, to, direction)
      latest = to
      direction = direction or 1
      local W = width(to)
      local function reset(node) node.translate_x, node.translate_y, node.opacity, node.scale, node.z = 0, 0, 1, 1, 0 end
      if theme.reduced or not from then
        reset(to)
        if from and from ~= to then from.visible = false reset(from) end
        return
      end
      local steps = {}
      local function go(node, prop, a, b, duration, easing, delay)
        node[prop] = a
        steps[#steps + 1] = { node = node, property = prop, to = b, duration = duration, easing = easing or "out_cubic",
          delay = delay }
      end
      local d = o.duration or theme.duration.page
      if o.pour then
        reset(to)
        to.z, from.z = 1, 0
        local H = to.layout_height or t.height or 400
        local x0 = direction > 0 and 0 or W
        local reach = 2.1 * math.sqrt(W * W + H * H)
        local seam = math.max(24, math.min(W, H) * 0.12)
        -- The two masks, and the front itself: a wash of the accent with a
        -- rim, inside the new page, gone by the time it has landed.
        local wet = ui.Sdf { anchors = { fill = true }, z = 1000, blend = seam,
          fill_color = function() return fade(P().accent_bg, 0.06) end,
          stroke_color = function() return fade(P().accent_bg, 0.3) end, stroke_width = 2 }
        local masks = { ui.Sdf { fill_color = "#ffffff", blend = seam }, ui.Sdf { fill_color = "#ffffff", blend = seam }, wet }
        for _, mask in ipairs(masks) do
          for k, along in ipairs { 0.5, 0.12, 0.88 } do
            local cy = H * along
            local drop = ui.SdfShape { shape = "circle", operation = k > 1 and "smooth_union" or nil,
              x = x0, y = cy, width = 0, height = 0 }
            ui.reparent(drop, mask)
            local D, delay = reach * (k == 1 and 1 or 0.9), k == 1 and 0 or 60
            for prop, value in pairs { x = x0 - D / 2, y = cy - D / 2, width = D, height = D } do
              steps[#steps + 1] = { node = drop, property = prop, to = value, duration = d, easing = "in_out_quad",
                delay = delay }
            end
          end
        end
        pours = pours + 1
        local mine = pours
        to.mask, to.mask_invert = masks[1], false
        from.mask, from.mask_invert = masks[2], true
        owner[to], owner[from] = mine, mine
        ui.reparent(wet, to)
        steps[#steps + 1] = { node = wet, property = "opacity", duration = d + 60,
          keyframes = { { at = 0, value = 1 }, { at = 0.3, value = 1 }, { at = 0.7, value = 0 }, { at = 1, value = 0 } } }
        morf.animation.play { { parallel = steps }, on_finished = function()
          ui.destroy(wet)
          for _, node in ipairs { to, from } do
            if owner[node] == mine then node.mask, node.mask_invert, owner[node] = nil, false, nil end
          end
          if from ~= latest then from.visible = false reset(from) end
          if to == latest then to.z = 0 end
        end }
        return
      end
      local marks = {}
      if o.over then
        local front, back = to, from
        if direction < 0 then front, back = from, to end
        front.z, back.z = 1, 0
        local extra = meniscus(front, back, direction > 0, W, front.layout_height or t.height or 400, o.under or 0.3, d, go)
        pours = pours + 1
        marks = { front, back, mine = pours, extra = extra }
        owner[front], owner[back] = pours, pours
        if direction > 0 then
          go(to, "translate_x", W, 0, d)
          go(from, "translate_x", 0, -W * (o.under or 0.3), d)
          to.opacity, from.opacity = 1, 1
        else
          go(from, "translate_x", 0, W, d)
          go(to, "translate_x", -W * (o.under or 0.3), 0, d)
          to.opacity, from.opacity = 1, 1
        end
      else
        go(to, "translate_x", direction * W * (o.in_x or 0), 0, d, o.easing)
        go(to, "translate_y", o.in_y or 0, 0, d, o.easing)
        go(to, "opacity", o.in_opacity or 1, 1, o.fade_in or d, "linear", o.delay)
        go(to, "scale", o.in_scale or 1, 1, d, o.easing)
        steps[#steps + 1] = { node = from, property = "translate_x", to = -direction * W * (o.out_x or 0), duration = d,
          easing = o.easing or "out_cubic" }
        steps[#steps + 1] = { node = from, property = "translate_y", to = o.out_y or 0, duration = d, easing = "out_cubic" }
        steps[#steps + 1] = { node = from, property = "opacity", to = o.out_opacity or 1, duration = o.fade_out or d,
          easing = "linear" }
        steps[#steps + 1] = { node = from, property = "scale", to = o.out_scale or 1, duration = d, easing = "out_cubic" }
      end
      morf.animation.play { { parallel = steps }, on_finished = function()
        for _, node in ipairs(marks.extra or {}) do ui.destroy(node) end
        for _, node in ipairs(marks) do
          if owner[node] == marks.mine then node.mask, node.mask_invert, owner[node] = nil, false, nil end
        end
        if from ~= latest then from.visible = false reset(from) end
        if to == latest then to.z = 0 end
      end }
    end
  end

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
      ui.Rect { anchors = { fill = true }, radius = 17, color = function() return fade(P().window_fg, P().wash.hover) end },
      draw.icon("arrow_back", 20, function() return P().window_fg end, { anchors = { center_in = true } }) }
  end

  --- A header bar: the back button, the current page's title centred
  --- (cross-fading as it changes), a hairline under it.
  local function header(t, spec, send, opts)
    opts = opts or {}
    local H = opts.height or 44
    local text = draw.text { text = function() return title_of(spec, t.current) end, font_weight = 700,
      font_size = opts.size or theme.size.normal, color = function() return P().window_fg end }
    local holder = ui.Item { y = 0, width = function() return t.width end, height = H,
      ui.Rect { anchors = { fill = true }, top_left_radius = R.large, top_right_radius = R.large,
        color = function() return P().headerbar_bg end },
      hairline(H - 1),
      ui.Item { y = (H - (opts.size or theme.size.normal) * 1.4) / 2, height = H,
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
    return ui.Rect { anchors = { fill = true }, radius = R.large, color = function() return P().window_bg end,
      border_width = function() return P().strong and 2 or 1 end,
      border_color = function() return P().border end }
  end

  -- ------------------------------------------------------------ widgets --
  -- ------------------------------------------------------------ widgets --

  --- AdwNavigationView: the new page slides over the old.
  function S.navigation_view(t, spec, _, send)
    return {
      transition = mover(t, spec, { over = true, under = 0.3 }),
      background = spec.chrome and ground() or nil,
      page = spec.chrome and header(t, spec, send) or nil,
    }
  end

  --- AdwViewStack: the new page pours over the old.
  function S.view_stack(t, spec)
    return {
      transition = mover(t, spec, { pour = true, duration = 460 }),
      background = spec.chrome and ground() or nil,
    }
  end

  --- GtkStack: `transition_type` "crossfade" (the default), "slide_left_right"
  --- or "none".
  function S.stack(t, spec)
    local kind = spec.transition_type or "crossfade"
    if kind == "none" then return { transition = mover(t, spec, { duration = 0 }) } end
    if kind == "slide_left_right" then return { transition = mover(t, spec, { in_x = 1, out_x = 1, duration = 300 }) } end
    return S.view_stack(t, spec)
  end

  --- AdwTabView: the pages slide side by side (a tab bar draws the tabs).
  function S.tab_view(t, spec)
    return { transition = mover(t, spec, { in_x = 1, out_x = 1, duration = 300 }) }
  end

  --- AdwCarousel: slides side by side, the old one shrinking back as it
  --- goes; dots under them, an accent pill running to the current one,
  --- and round arrow buttons at the sides.
  function S.carousel(t, spec, _, send)
    local slots = { transition = mover(t, spec, { in_x = 1, out_x = 0.5, out_scale = 0.9, out_opacity = 0, fade_out = 260,
      duration = 360 }) }
    if not spec.chrome then return slots end
    local names = names_of(spec)
    local DOT, GAP = 8, 10
    local function row_x() return ((t.width or 0) - (#names * DOT + (#names - 1) * GAP)) / 2 end
    local dots = ui.Item { anchors = { left = true, right = true, bottom = true }, height = 32 }
    for i, name in ipairs(names) do
      ui.reparent(ui.MouseArea { x = function() return row_x() + (i - 1) * (DOT + GAP) - 4 end, y = 8, width = DOT + 8,
        height = 16, cursor = "pointer", accessible_name = title_of(spec, name), on_clicked = function() send("go", name) end,
        ui.Rect { x = 4, y = 4, width = DOT, height = DOT, radius = DOT / 2,
          color = function() local p = P() return fade(p.window_fg, p.strong and 0.6 or 0.25) end } }, dots)
    end
    -- The accent pill is a liquid drop (draw.liquid) that runs between dots.
    local pill = draw.liquid { radius = DOT / 2, color = function() return P().accent_bg end }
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
        ui.Rect { anchors = { fill = true }, radius = 14, color = function() return fade(P().window_fg, P().wash.hover) end },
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
    return { transition = mover(t, spec, { in_x = 0.06, in_opacity = 0, out_opacity = 0, fade_in = 200,
      fade_out = 120 }) }
  end
end
