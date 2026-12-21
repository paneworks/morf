-- The base skin's popup verbs (lib.kit.motion): `appear`, the pose a
-- popup comes in from and the springs that carry it, by how it hangs --
-- a menu grows out of its button, a sheet rises, a toast drips up from
-- the window's foot; `pour`, a dialog's ground poured out of the press
-- that opened it. `o` of `pour`: `radius`, `plain` (the ground at rest),
-- `color` and `dress(props)` (the field's shadow).
local morf = require("morf")
local ui = require("morf.ui")

return function(theme, draw, verbs)
  local R = theme.radius
  local get = draw.get

  local ALONG = { start = 0, center = 0.5, ["end"] = 1 }

  -- How each comes in: grows out of its anchor's side, from the middle,
  -- rises by its own size (a sheet), drips up from the window's foot (a
  -- toast), slides in from the
  -- right (a notification), zooms (an about dialog).
  local HOW = {
    popover_menu = "anchored", popover_menu_bar = "anchored", popover = "anchored", tooltip = "anchored",
    dropdown = "anchored", dialog = "center", alert_dialog = "center", about_dialog = "zoom",
    preferences_dialog = "center", shortcuts_dialog = "center", bottom_sheet = "rise",
    toast = "drip", notification = "slide",
  }

  --- The pose a popup comes in from (and is put back in while it is shut):
  --- its scale, horizontal scale, offsets and opacity, about an origin on
  --- the side it hangs from. `w`, `h`: its size, as far as it is known.
  local function pose(widget, placement_, w, h)
    local how = HOW[widget] or "center"
    local side, align = tostring(placement_ or "center"):match("^(%a+)%-?(%a*)$")
    side, align = side or "center", (align ~= nil and align ~= "") and align or "center"
    local p = { ox = 0.5, oy = 0.5, tx = 0, ty = 0, s = 1, sx = 1, op = 0 }
    if how == "anchored" then
      p.s = 0.94
      if side == "bottom" then p.oy, p.ty, p.ox = 0, -6, ALONG[align]
      elseif side == "top" then p.oy, p.ty, p.ox = 1, 6, ALONG[align]
      elseif side == "right" then p.ox, p.tx, p.oy = 0, -6, ALONG[align]
      elseif side == "left" then p.ox, p.tx, p.oy = 1, 6, ALONG[align]
      else p.s = 0.9 end
    elseif how == "center" then p.s = 0.92
    elseif how == "rise" then p.ty, p.op = h + 48, 1
    elseif how == "from_end" then p.tx, p.op = w + 48, 1
    elseif how == "from_start" then p.tx, p.op = -(w + 48), 1
    elseif how == "drop" then p.oy, p.ty, p.s = 0, -18, 0.96
    elseif how == "stretch" then p.sx, p.s, p.ty = 0.55, 0.9, 14
    elseif how == "drip" then p.ty, p.op = h + 40, 1
    elseif how == "slide" then p.tx, p.s = 56, 0.98
    elseif how == "zoom" then p.s = 0.82 end
    return p
  end

  local function known(v, fallback) v = get(v) return (type(v) == "number" and v > 0) and v or fallback end

  --- How a popup comes in and goes (lib.kit.archetypes.popup asks the
  --- skin's `popup_motion`): its pose, at rest while `state.open()` and
  --- back in the one it comes in from while shut -- so every opening
  --- travels the same way -- and the springs that carry it. Adwaita's
  --- springs do not overshoot; a toast's and a picture's do, a little.
  function verbs.appear(widget, spec, state)
    local how = HOW[widget] or "center"
    local glide = draw.spring(how == "anchored" and 520 or 380)
    local spring = require("lib.kit.motion").spring
    local pop = theme.reduced and { duration = 0 } or spring { stiffness = 380, damping = 20 }
    local grow = (how == "stretch" or how == "zoom") and pop or glide
    local rise = how == "drip" and (theme.reduced and { duration = 0 } or spring { stiffness = 260, damping = 21 }) or glide
    -- (Its size as the spec gives it: a pose that read the node's own
    -- layout would chase itself.)
    -- (A dialog that pours stays put: its ground moves, not its node.)
    local rest = spec.pour and { ox = 0.5, oy = 0.5, tx = 0, ty = 0, s = 1, sx = 1, op = 1 }
      or pose(widget, spec.placement, known(spec.width, 280), known(spec.height, 280))
    local function now() return rest end
    local function shut(key, rest) return function() if state.open() then return rest end return now()[key] end end
    local beak = (widget == "popover" or widget == "popover_menu"
      or (widget == "dropdown" and (theme.extra or {}).dropdown_beak ~= false)) and spec.has_arrow ~= false
    return {
      -- How long it stays in the layer once shut, while it goes.
      linger = function()
        if theme.reduced or (theme.duration.small or 0) <= 0 then return 0 end
        return how == "drip" and 480 or 220
      end,
      -- How far it hangs from its anchor: past the beak's tip.
      gap = beak and 12 or nil,
      behavior = { scale = grow, scale_x = grow, translate_x = glide, translate_y = rise,
        opacity = { duration = theme.duration.small, easing = theme.ease.decelerate } },
      transform_origin_x = function() return now().ox end, transform_origin_y = function() return now().oy end,
      scale = shut("s", 1), scale_x = shut("sx", 1), translate_x = shut("tx", 0), translate_y = shut("ty", 0),
      opacity = function() return (state.open() or now().op == 1) and 1 or 0 end,
    }
  end

  local SEAM_POUR, OPEN_POUR, SHUT_POUR = 30, 280, 200
  --- A dialog's ground poured out of the press that opened it (`spec.pour`):
  --- one field of its body, which travels from that press's box to its own
  --- as a liquid does, and a mouth left on the press, melted to it by a
  --- seam that thins away as it lands; its content shows once it has, and
  --- shut, it drains back the way it came. With no press it swells from its
  --- middle; as a sheet it rises from below. `plain` is the ground at rest.
  function verbs.pour(t, spec, o)
    local radius, plain, frame = o.radius, o.plain, o.frame
    local pour, content = spec.pour, spec.pour.content
    local body = ui.Item {}
    local mouth = ui.SdfShape { shape = "box", operation = "smooth_union", radius = R.medium, opacity = 0 }
    local field = ui.Sdf(o.dress({ visible = false, blend = 0, fill_color = o.color,
      ui.SdfShape { shape = "box", track = body, radius = radius }, mouth }))
    local holder = ui.Item { anchors = { fill = true }, plain, field, body }
    local function set_plain(v)
      plain.opacity = v
      if frame then frame.opacity = v end
    end
    set_plain(0)
    content.opacity = 0
    local running, moving, token, was = nil, nil, 0, false
    local function stop()
      if running then running:stop() running = nil end
      if moving then moving:stop() moving = nil end
    end
    -- Where it comes from, in its own space, and the press it leaves.
    local function origin(b)
      if t.presented == "bottom_sheet" then return { 0, b[4] + 40, b[3], b[4] } end
      local node = pour.source() and pour.opener()
      local src = node and require("lib.kit.app").rect_in(node, holder)
      if src then return src, node end
      return { b[3] * 0.35, b[4] * 0.35, b[3] * 0.3, b[4] * 0.3 }
    end
    -- The field only as big as the way between the two boxes.
    local function cover(a, b)
      local pad = SEAM_POUR + 24
      local x0, y0 = math.min(a[1], b[1]) - pad, math.min(a[2], b[2]) - pad
      field.x, field.y = x0, y0
      field.width = math.max(a[1] + a[3], b[1] + b[3]) + pad - x0
      field.height = math.max(a[2] + a[4], b[2] + b[4]) + pad - y0
    end
    local function play(a, b, node, duration, steps)
      stop()
      cover(a, b)
      body.x, body.y, body.width, body.height = a[1], a[2], a[3], a[4]
      mouth.track = node
      field.visible = true
      set_plain(0)
      moving = draw.motion.travel(body, a, b, duration)
      running = morf.animation.play { { parallel = steps } }
      token = token + 1
      return token
    end
    local function open(b)
      local a, node = origin(b)
      mouth.opacity = node and 1 or 0
      local d = OPEN_POUR
      local mine = play(a, b, node, d, {
        { node = field, property = "blend", duration = d, keyframes = {
          { at = 0, value = SEAM_POUR }, { at = 0.45, value = SEAM_POUR }, { at = 1, value = 0 } } },
        { node = mouth, property = "opacity", to = 0, delay = math.floor(d * 0.25), duration = math.floor(d * 0.35) },
        { node = content, property = "opacity", to = 1, delay = math.floor(d * 0.72), duration = math.floor(d * 0.28),
          easing = "in_quad" } })
      morf.time.timer(d + 16, function()
        if mine ~= token then return end
        set_plain(1)
        field.visible, mouth.track = false, nil
      end, false)
    end
    local function shut(b)
      local a, node = origin(b)
      mouth.opacity = 0
      local d = SHUT_POUR
      play(b, a, node, d, {
        { node = content, property = "opacity", to = 0, duration = math.floor(d * 0.3) },
        { node = field, property = "blend", duration = d, keyframes = {
          { at = 0, value = 0 }, { at = 0.5, value = SEAM_POUR }, { at = 1, value = SEAM_POUR } } },
        { node = mouth, property = "opacity", to = node and 1 or 0, delay = math.floor(d * 0.5),
          duration = math.floor(d * 0.4) },
        { node = field, property = "opacity", to = 0, delay = math.floor(d * 0.55),
          duration = math.floor(d * 0.45), easing = "in_quad" } })
    end
    local function size() return { 0, 0, holder.layout_width or 0, holder.layout_height or 0 } end
    -- (Opening, a beat late: its content is laid out and wrapped by then.)
    morf.effect("kit.default.dialog.pour." .. tostring(field), function()
      local now = t.open == true
      local b = size()
      if now == was or b[3] <= 0 or b[4] <= 0 then return end
      was = now
      field.opacity = 1
      if theme.reduced then
        stop()
        set_plain(1)
        content.opacity, field.visible = now and 1 or 0, false
      elseif now then
        token = token + 1
        local mine = token
        morf.time.timer(32, function() if mine == token then open(size()) end end, false)
      else shut(b) end
    end, { owner = holder })
    return holder
  end
end
