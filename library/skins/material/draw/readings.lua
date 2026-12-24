-- The material skin's readings, Material 3 Expressive's: `gauge`, an arc
-- of progress -- the value, a gap, the rest of the track and a stop dot,
-- wavy when asked, round a tonal disc; `meter`, the same along a line,
-- across or up; `dial`, the value round an outline ring with a knob riding
-- it and a cookie at its centre; `emblem`, a status shape that morphs and
-- turns with its kind under a glyph; `status_banner`, a tonal pill with an
-- emblem, a title, a subtitle and a trailing pill. None is a contract
-- entry: an app asks for one by name (`require("lib.kit.skin").find`).
local ui = require("morf.ui")
local shapes = require("lib.theme.shapes")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get

  local function clamp01(x)
    x = tonumber(get(x)) or 0
    if x ~= x then return 0 end
    return math.max(0, math.min(1, x))
  end
  local function accent() return P().accent_fill end
  local function tone(color, share) return function() return fade(get(color), share) end end
  local function settle(spec)
    return spec.motion or { duration = theme.duration.large or 500, easing = theme.ease.decelerate }
  end
  local function spatial(length) return { duration = theme.duration[length], easing = theme.ease.spatial } end

  -- An arc's path: `sweep` degrees clockwise from `from` (0 at twelve
  -- o'clock), radius `r` about `(c, c)`, in pieces of at most 90 degrees;
  -- `wave` swings its radius in `waves` even waves.
  local function arc(c, r, from, sweep, wave, waves)
    local function at(deg, rr)
      local a = math.rad(deg)
      return c + rr * math.sin(a), c - rr * math.cos(a)
    end
    local d = {}
    if wave and wave > 0 then
      local n = math.max(48, math.ceil(sweep / 1.5))
      for i = 0, n do
        local x, y = at(from + sweep * i / n, r + wave * math.sin(2 * math.pi * waves * i / n))
        d[#d + 1] = ("%s%.2f %.2f"):format(i == 0 and "M" or "L", x, y)
      end
      return table.concat(d, " ")
    end
    d[1] = ("M%.3f %.3f"):format(at(from, r))
    local pieces = math.max(1, math.ceil(sweep / 90))
    for i = 1, pieces do
      local ex, ey = at(from + sweep * i / pieces, r)
      d[#d + 1] = ("A%.3f %.3f 0 0 1 %.3f %.3f"):format(r, r, ex, ey)
    end
    return table.concat(d, " ")
  end

  -- A round field of `color`, radius `r` about `(cx, cy)`.
  local function disc(cx, cy, r, color, props)
    props = props or {}
    props.x, props.y, props.width, props.height = cx - r, cy - r, 2 * r, 2 * r
    props.size, props.radius, props.fill = "full", r, color
    return draw.surface(props)
  end

  --- An arc of progress: the value in `color`, a gap, the rest of the
  --- `track` and a stop dot at its end. `spec`: `value` (0..1), `size`,
  --- `thickness` (6), `from` and `sweep` (degrees clockwise from twelve
  --- o'clock; 0 and 360), `gap` (4 px between the caps; `close_gap` false
  --- runs a full circle's track on to the value's start), `wave` (px the
  --- value's arc swings, in `waves` waves), `radius` (the arc's), `dot`
  --- (its size; false for none), `disc` (a colour: a disc inside the arc,
  --- `inset` px clear of it), `motion`, `id`, children laid over it.
  function S.gauge(spec)
    local s, thick, wave = spec.size, spec.thickness or 6, spec.wave or 0
    local r = spec.radius or (s / 2 - thick / 2 - wave)
    local from, sweep = spec.from or 0, spec.sweep or 360
    local color = spec.color or accent
    local length = 2 * math.pi * r * sweep / 360
    local gap = ((spec.gap or 4) + thick) / length
    local closed = sweep >= 360 and spec.close_gap ~= false
    local motion = settle(spec)
    local function v() return clamp01(spec.value) end
    local flat = arc(s / 2, r, from, sweep)
    local node = { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = s, height = s }
    if spec.disc then
      node[#node + 1] = disc(s / 2, s / 2, r - thick / 2 - (spec.inset or math.max(5, s * 0.06)), spec.disc)
    end
    node[#node + 1] = ui.Path { anchors = { fill = true }, view_box = { 0, 0, s, s }, d = flat,
      fill_color = "transparent", stroke_width = thick, stroke_cap = "round",
      stroke_color = spec.track or tone(color, 0.22),
      trim_start = function() local x = v() return x <= 0 and 0 or math.min(1, x + gap) end,
      trim_end = function() return (closed and v() > 0) and math.max(0, 1 - gap) or 1 end,
      behavior = { trim_start = motion, trim_end = motion } }
    local waves = spec.waves or math.max(6, math.floor(length / (thick * 3.4)))
    node[#node + 1] = ui.Path { anchors = { fill = true }, view_box = { 0, 0, s, s },
      d = wave > 0 and arc(s / 2, r, from, sweep, wave, waves) or flat,
      fill_color = "transparent", stroke_width = thick, stroke_cap = "round", stroke_join = "round",
      stroke_color = color, opacity = function() return v() > 0.002 and 1 or 0 end,
      trim_end = function() return math.max(0.001, v()) end, behavior = { trim_end = motion } }
    if sweep < 360 and spec.dot ~= false then
      local a, dot = math.rad(from + sweep), spec.dot or math.max(3, thick * 0.45)
      node[#node + 1] = disc(s / 2 + r * math.sin(a), s / 2 - r * math.cos(a), dot / 2, color)
    end
    for _, child in ipairs(spec) do node[#node + 1] = child end
    return ui.Item(node)
  end

  --- A level along a line: the value in `color` from the start (the foot,
  --- `vertical`), a gap, the rest of the `track` and a stop dot at its
  --- end; `gap` 0 lays the value over the whole track, with no dot.
  --- `spec`: `width`, `height`, `value` (0..1), `color`, `track`, `gap`
  --- (4), `dot` (false for none), `vertical`, `motion`, `id`; `wave`
  --- (px) swings the value's line, not a vertical one's.
  function S.meter(spec)
    local w, h = spec.width, spec.height
    local up = spec.vertical == true
    local long, thick = up and h or w, up and w or h
    local gap = spec.gap or 4
    local color = spec.color or accent
    local motion = settle(spec)
    local function v() return clamp01(spec.value) end
    local function split() return (gap <= 0 or v() <= 0) and 0 or math.min(long, v() * long + gap) end
    -- A pill `from()` along the line and `len()` long.
    local function pill(from, len, fill, props)
      props.size, props.radius, props.fill = "full", thick / 2, fill
      if up then
        props.x, props.width, props.height = 0, thick, len
        props.y = function() return long - from() - len() end
        props.behavior = { y = motion, height = motion }
      else
        props.y, props.height, props.x, props.width = 0, thick, from, len
        props.behavior = { x = motion, width = motion }
      end
      return draw.surface(props)
    end
    local function rest() return math.max(0, long - split()) end
    local shown = function() return v() > 0 and 1 or 0 end
    local rail = pill(split, rest, spec.track or tone(color, 0.22), { visible = function() return rest() > 0.5 end })
    local swing = not up and type(long) == "number" and spec.wave or 0
    local value
    if swing > 0 then
      -- Whole swings from end to end, each two curves.
      local high = thick + 2 * swing
      local n = math.max(1, math.floor((long - thick) / (thick * 5) + 0.5))
      local half = (long - thick) / n / 2
      local d = ("M%g %g"):format(thick / 2, high / 2)
        .. (" q%g %g %g 0 q%g %g %g 0"):format(half / 2, 2 * swing, half, half / 2, -2 * swing, half):rep(n)
      value = ui.Path { y = -swing, width = long, height = high, view_box = { 0, 0, long, high }, d = d,
        fill_color = "transparent", stroke_width = thick, stroke_cap = "round", stroke_join = "round", stroke_color = color,
        trim_end = function() return math.max(0.001, v()) end, opacity = shown, behavior = { trim_end = motion } }
    else
      value = pill(function() return 0 end, function() return math.max(thick, v() * long) end, color, { opacity = shown })
    end
    local node = { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = w, height = h,
      rail, value }
    if spec.dot ~= false and gap > 0 then
      local dot = thick * 0.7
      node[#node + 1] = draw.surface { size = "full", radius = dot / 2, fill = color, width = dot, height = dot,
        x = up and thick * 0.15 or long - dot, y = up and 0 or thick * 0.15 }
    end
    return ui.Item(node)
  end

  --- A dial: an outline ring, the value as a thick arc round its track
  --- with a knob springing round to its head, a tonal disc and a cookie at
  --- its centre. `spec`: `size`, `value` (0..1), `color`, `track`, `line`
  --- (the outline's colour), `disc`, `rim` (round the knob), `motion`,
  --- `knob_motion`, `id`.
  function S.dial(spec)
    local s = spec.size
    local c = s / 2
    local color = spec.color or accent
    local thick = math.max(4, math.floor(s / 16))
    local r1 = c - thick / 2 - 6
    local r2 = r1 - thick / 2 - 6
    local motion = settle(spec)
    local function v() return clamp01(spec.value) end
    local full = arc(c, r1, 0, 360)
    local dot, core = thick * 1.9, math.floor(s * 0.24)
    local ground = function() return P().surface_raised end
    return ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = s, height = s,
      disc(c, c, c - 1, "transparent",
        { border = { width = 1.5, color = spec.line or function() return P().line end } }),
      ui.Path { anchors = { fill = true }, view_box = { 0, 0, s, s }, d = full, fill_color = "transparent",
        stroke_width = thick, stroke_color = spec.track or tone(color, 0.2) },
      ui.Path { anchors = { fill = true }, view_box = { 0, 0, s, s }, d = full, fill_color = "transparent",
        stroke_width = thick, stroke_cap = "round", stroke_color = color,
        opacity = function() return v() > 0.002 and 1 or 0 end,
        trim_end = function() return math.max(0.001, v()) end, behavior = { trim_end = motion } },
      disc(c, c, r2, spec.disc or ground),
      shapes.Shape { x = c - core / 2, y = c - core / 2, width = core, height = core, shape = "cookie9",
        color = tone(color, 0.45) },
      ui.Item { anchors = { fill = true }, rotation = function() return 360 * v() end,
        behavior = { rotation = spec.knob_motion or draw.timing("spring_gentle") },
        disc(c, c - r1, dot / 2, color, { border = { width = 2, color = spec.rim or ground } }) },
    }
  end

  -- Each kind's shape, glyph and palette role.
  local EMBLEM = {
    ok = { shape = "cookie9", icon = "check", role = "good" },
    warn = { shape = "triangle", icon = "priority_high", lift = 0.07, role = "warn" },
    alert = { shape = "soft_burst", icon = "priority_high", role = "bad" },
    info = { shape = "cookie4", icon = "info_i", role = "info" },
  }
  local function role(kind) return function() return P()[(EMBLEM[get(kind)] or EMBLEM.info).role] end end

  --- A status mark: `kind` (alert, warn, ok, info; a binding may change
  --- it, and the shape then morphs into the next one on `motion` while it
  --- turns once on `turn_motion`), `size` (48), `color` (the kind's role),
  --- `ink` (the glyph's), `icon` (a builder as `draw.icon`), `id`.
  function S.emblem(spec)
    local s = spec.size or 48
    local function kind() local k = get(spec.kind) return EMBLEM[k] and k or "info" end
    local turns, last = 0, kind()
    local function turn()
      local k = kind()
      if k ~= last then last, turns = k, turns + 1 end
      return turns * 360
    end
    local icon = spec.icon or draw.icon
    return ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = s, height = s,
      ui.Item { anchors = { fill = true }, rotation = turn,
        behavior = { rotation = spec.turn_motion or spatial("large") },
        shapes.Shape { anchors = { fill = true }, shape = function() return EMBLEM[kind()].shape end,
          color = spec.color or role(kind),
          behavior = { morph_progress = spec.motion or spatial("normal"),
            fill_color = { duration = theme.duration.small } } },
      },
      icon(function() return EMBLEM[kind()].icon end, math.floor(s * 0.5),
        spec.ink or function() return P().surface end,
        { anchors = { horizontal_center = true, vertical_center = true },
          y = function() return s * (EMBLEM[kind()].lift or 0) end, fill = true }),
    }
  end

  --- A status banner: a tonal pill of the kind's colour, its emblem at the
  --- start, `title` and `subtitle` beside it and a solid pill of the colour
  --- trailing at its end. `spec`: `width`, `size` (the height; 40),
  --- `kind`, `color`, `title`, `subtitle`, `ink` (the title's), `mark_ink`
  --- (the emblem's glyph), `subtitle_size`, `text` and `icon` (builders as
  --- `draw.text` and `draw.icon`), `motion` and `turn_motion` (the
  --- emblem's), `id`.
  function S.status_banner(spec)
    local w, s = spec.width, spec.size or 40
    local function kind() return get(spec.kind) or "info" end
    local color = spec.color or role(kind)
    local text = spec.text or draw.text
    local trail = math.min(64, math.floor(w * 0.14))
    local tw = w - s - trail - 28
    local fs = math.floor(s * 0.38)
    local ty = math.floor((s - fs * 1.3 - (spec.subtitle and 14 or 0)) / 2)
    local ph = math.max(6, math.floor(s * 0.26))
    return ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = w, height = s,
      draw.surface { anchors = { fill = true }, size = "full", radius = s / 2, fill = tone(color, 0.14),
        fill_motion = { duration = theme.duration.normal } },
      S.emblem { x = 4, y = 4, size = s - 8, kind = kind, color = color, ink = spec.mark_ink, icon = spec.icon,
        motion = spec.motion, turn_motion = spec.turn_motion },
      text { x = s + 6, y = ty, text = spec.title, font_size = fs, font_weight = 500,
        color = spec.ink or function() return P().ink end, width = tw, elide = "right" },
      spec.subtitle and text { x = s + 6, y = ty + fs * 1.3 - 1, height = 14, text = spec.subtitle,
        font_size = spec.subtitle_size or (theme.size.small - 2), font_weight = 500, color = color, width = tw,
        elide = "right" } or nil,
      draw.surface { x = w - trail - s * 0.3, y = (s - ph) / 2, width = trail, height = ph, size = "full",
        radius = ph / 2, fill = color },
    }
  end
end
