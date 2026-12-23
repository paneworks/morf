-- The pixel skin's readings, each a row of square cells that fill in one
-- after the other: gauge, cells round an arc; meter, cells along a line,
-- across or up; dial, cells round a ring with a square at its middle;
-- emblem, a stepped plate that dissolves from one kind to the next;
-- status_banner, a lined strip with an emblem.
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")

-- Cells round the middle: thick wide, one every pitch radians clockwise
-- from start (0 at twelve o'clock), at of them there, the last growing.
ui.sdf_shape("pixel_ring", { params = { at = 0, pitch = 0.2, thick = 6, start = 0 }, lua = [[
  function distance(p, half, at, pitch, thick, start)
    local turn = 6.2831853
    local a = atan2(p.x, -p.y) - start
    a = a - floor(a / turn) * turn
    local i = floor(a / pitch)
    local mid = start + (i + 0.5) * pitch
    local s = sin(mid)
    local c = cos(mid)
    local out = p.x * s - p.y * c - (min(half.x, half.y) - thick * 0.5)
    local side = p.x * c + p.y * s
    return max(abs(out), abs(side)) - (clamp(at - i, 0, 1) * (thick * 0.5 + 1) - 1)
  end
]] })

-- Cells on a grid of cell px with a pixel between them, at px of them
-- there along turn, the last of them dithered over fuzz px.
for _, cell in ipairs { 3, 4, 5, 6 } do
  ui.sdf_shape("pixel_cells_" .. cell, { params = { at = 0, fuzz = 1, turn = 0 }, lua = ([[
    function distance(p, half, at, fuzz, turn)
      local q = p + half
      local g = floor(q / %d)
      local c = g * %d + %g
      local h = floor(g * 0.5)
      local t = fract(g.x * 0.5 + g.y * g.y * 0.75) + fract(h.x * 0.5 + h.y * h.y * 0.75) * 0.25
      local w = cos(turn)
      local v = sin(turn)
      local along = (c.x - half.x) * w + (c.y - half.y) * v + half.x * abs(w) + half.y * abs(v)
      local on = clamp((at - along) / max(fuzz, 0.01) + 0.5 - t, 0, 0.25) * 4
      local m = abs(q - c)
      return max(m.x, m.y) - on * %g + 0.5
    end
  ]]):format(cell, cell, (cell - 1) / 2, cell / 2) })
end

local ICON = { ok = "check", warn = "priority_high", alert = "priority_high", info = "info_i" }
local ROLE = { ok = "good", warn = "warn", alert = "bad", info = "info" }

return function(S, theme, draw)
  local P, get = theme.P, draw.get
  local function accent() return P().accent_fill end
  local function clamp01(v) v = tonumber(get(v)) or 0 return v ~= v and 0 or math.max(0, math.min(1, v)) end
  local function tone(color, share) return function() return get(color):alpha(share) end end
  local function settle(spec) return spec.motion or { duration = theme.duration.large or 0, easing = fx.OUT } end
  -- Hues of a scheme with no roles of the skin's.
  local function role(kind)
    return function()
      local p, k = P(), get(kind)
      return p[ROLE[k] or "info"] or p.accent_fill
    end
  end

  -- An arc's cells: how many of thick px stand along sweep degrees at
  -- radius r, and the angle each takes.
  local function cells(r, thick, sweep)
    local span = math.rad(sweep)
    local n = math.max(4, math.floor(span / ((thick + 2) / r) + 0.5))
    return n, span / n
  end

  --- An arc of cells: the value's in color, the rest in the track. spec as
  --- the material skin's; dot, gap and wave are accepted and not drawn.
  function S.gauge(spec)
    local s, thick = spec.size, math.floor((spec.thickness or 6) + 0.5)
    local from, sweep = spec.from or 0, spec.sweep or 360
    local color, inset = spec.color or accent, spec.radius and s / 2 - spec.radius - thick / 2 or 0
    inset = math.max(0, inset)
    local n, pitch = cells(s / 2 - inset - thick / 2, thick, sweep)
    local function v() return clamp01(spec.value) end
    local function ring(at, fill, behavior)
      return ui.Sdf { x = inset, y = inset, width = s - 2 * inset, height = s - 2 * inset, fill_color = fill,
        ui.SdfShape { shape = "pixel_ring", anchors = { fill = true }, at = at, pitch = pitch, thick = thick,
          start = math.rad(from), behavior = behavior } }
    end
    local node = { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = s, height = s,
      ring(n, spec.track or tone(color, 0.18)),
      ring(function() return v() > 0 and math.max(1, v() * n) or 0 end, color, { at = settle(spec) }) }
    for _, child in ipairs(spec) do node[#node + 1] = child end
    return ui.Item(node)
  end

  --- A level in cells along a line, or up one (vertical): the value's in
  --- color, its last cells dithered where the line is several cells
  --- thick, the rest in the track. spec as the material skin's.
  function S.meter(spec)
    local w, h, up = spec.width, spec.height, spec.vertical == true
    local color = spec.color or accent
    local thick = up and w or h
    local deep = type(thick) == "number" and thick or 6
    local cell = deep <= 5 and 4 or deep <= 11 and 5 or deep <= 17 and 4 or 5
    local rows = math.max(1, math.floor((deep + 1) / cell))
    local broad = rows * cell - 1
    local function long() return (up and get(h) or get(w)) or 0 end
    local function run() return math.max(cell - 1, math.floor((long() + 1) / cell) * cell - 1) end
    local fuzz = rows > 1 and cell * 2 or 0.01
    local function v() return clamp01(spec.value) end
    local function level(at, fill, behavior)
      local layer = { shape = "pixel_cells_" .. cell, at = at, fuzz = fuzz, turn = up and fx.WAY.up or 0, behavior = behavior,
        anchors = { fill = true } }
      local box = { fill_color = fill, edge = "hard", ui.SdfShape(layer) }
      if up then
        box.width, box.height = broad, run
        box.x, box.y = math.floor((deep - broad) / 2), function() return long() - run() end
      else
        box.width, box.height = run, broad
        box.y = math.floor((deep - broad) / 2)
      end
      return ui.Sdf(box)
    end
    local function past() return run() + 2 * fuzz end
    return ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = w, height = h,
      level(past, spec.track or tone(color, 0.18)),
      level(function()
        local x = v()
        if x <= 0 then return -2 * fuzz end
        if x >= 1 then return past() end
        return math.max(cell, x * run())
      end, color, { at = settle(spec) }) }
  end

  --- A dial: a ring of cells filled up to the value, the cell at its head
  --- in the ink, a square at the middle.
  function S.dial(spec)
    local s = spec.size
    local color = spec.color or accent
    local thick = math.max(4, math.floor(s / 13))
    local n, pitch = cells(s / 2 - thick / 2, thick, 360)
    local core = math.floor(s * 0.09) * 2
    local function v() return clamp01(spec.value) end
    local motion = settle(spec)
    local function ring(at, fill, behavior, start)
      return ui.Sdf { anchors = { fill = true }, fill_color = fill, ui.SdfShape { shape = "pixel_ring", anchors = { fill = true },
        at = at, pitch = pitch, thick = thick, start = start or 0, behavior = behavior } }
    end
    return ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = s, height = s,
      ring(n, spec.track or tone(color, 0.18)),
      ring(function() return v() > 0 and math.max(1, v() * n) or 0 end, color, { at = motion }),
      ui.Item { anchors = { fill = true }, rotation = function() return math.floor(v() * n) * 360 / n end,
        behavior = { rotation = motion }, ring(1, function() return P().ink end) },
      draw.surface { anchors = { center_in = true }, width = core, height = core, size = "small", radius = 2, fill = color },
    }
  end

  --- A status mark: a stepped plate in the kind's colour under its glyph;
  --- a change of kind bursts in from the middle. spec: kind, size (48),
  --- color, ink, icon, id.
  function S.emblem(spec)
    local s = spec.size or 48
    local function kind() local k = get(spec.kind) return ICON[k] and k or "info" end
    local plate = ui.Item { anchors = { fill = true },
      draw.surface { anchors = { fill = true }, size = s >= 32 and "medium" or "small",
        fill = spec.color or role(kind) },
      (spec.icon or draw.icon)(function() return ICON[kind()] end, math.floor(s * 0.56),
        spec.ink or function() return P().surface end, { anchors = { center_in = true } }) }
    local dissolve = fx.dissolve(plate, { from = function(w, h) return w / 2, h / 2 end, cell = s >= 40 and 4 or 3 })
    local last = kind()
    require("morf").effect("pixel.emblem." .. tostring(plate), function()
      local now = kind()
      if now == last then return end
      last = now
      dissolve.play(true)
    end, { owner = plate })
    return ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = s, height = s, plate }
  end

  --- A status banner: a strip lined in the kind's colour over a fade of it,
  --- its emblem at the start, title and subtitle beside it.
  function S.status_banner(spec)
    local w, s = spec.width, spec.size or 40
    local function kind() return get(spec.kind) or "info" end
    local color = spec.color or role(kind)
    local text = spec.text or draw.text
    local tw = w - s - 16
    local fs = math.min(15, math.floor(s * 0.38))
    local ty = math.floor((s - fs * 1.3 - (spec.subtitle and 14 or 0)) / 2)
    return ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = w, height = s,
      draw.surface { anchors = { fill = true }, size = "medium", fill = tone(color, 0.08),
        border = { width = 1, color = tone(color, 0.5) } },
      S.emblem { x = 7, y = 7, size = s - 14, kind = kind, color = color, ink = spec.mark_ink, icon = spec.icon },
      text { x = s + 2, y = ty, text = spec.title, font_size = fs, font_weight = 600,
        color = spec.ink or function() return P().ink end, width = tw, elide = "right" },
      spec.subtitle and text { x = s + 2, y = ty + fs * 1.3 - 1, height = 14, text = spec.subtitle,
        font_size = spec.subtitle_size or (theme.size.small - 2), font_weight = 500, color = color, width = tw,
        elide = "right" } or nil,
    }
  end
end
