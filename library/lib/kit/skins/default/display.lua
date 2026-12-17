-- The default kit's display widgets besides `label`, `box` and `frame`
-- (text.lua, containers.lua): image, avatar, spinner, progress_bar,
-- level_bar, separator, status_page, shortcut_label, window_title and
-- button_content, as libadwaita draws them. `draw.spinner` is the spinner
-- the presses and lists that wait draw too.
local morf = require("morf")
local ui = require("morf.ui")

local FIT = { contain = "preserve_aspect_fit", cover = "preserve_aspect_crop", fill = "stretch" }
-- An icon's colour classes, as a label's.
local TONE = { dim = "dim_fg", accent = "accent", success = "success", warning = "warning", error = "error" }

local function clamp01(x)
  x = tonumber(x) or 0
  if x ~= x then return 0 end
  return x < 0 and 0 or (x > 1 and 1 or x)
end

-- The spec's own node fields, as given.
local function place(spec, extra)
  local out = {}
  for _, k in ipairs { "id", "x", "y", "z", "anchors", "visible", "opacity", "layout", "width", "height" } do
    out[k] = spec[k]
  end
  for k, v in pairs(extra or {}) do if out[k] == nil then out[k] = v end end
  return out
end

-- SVG path data for an arc of `sweep` degrees clockwise from `from` (0 at
-- twelve o'clock), radius `r` about `(cx, cy)`.
local function arc(cx, cy, r, from, sweep)
  local function at(deg)
    local a = math.rad(deg)
    return cx + r * math.sin(a), cy - r * math.cos(a)
  end
  local x, y = at(from)
  local d = { ("M%.3f %.3f"):format(x, y) }
  local pieces = math.max(1, math.ceil(sweep / 90))
  for i = 1, pieces do
    local ex, ey = at(from + sweep * i / pieces)
    d[#d + 1] = ("A%.3f %.3f 0 0 1 %.3f %.3f"):format(r, r, ex, ey)
  end
  return table.concat(d, " ")
end

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local R = theme.radius
  local get = draw.get
  local press = require("lib.kit.archetypes.press")

  -- The spinner's liquid: one field of an arc of the ring (a ring cut by
  -- a sector), a round tail and a drop at its head melted on. Each turn the
  -- head runs three quarters of the way ahead and the tail follows; the arc
  -- keeps its volume, so drawn out it is a thin thread behind the drop and
  -- gathered a short fat one.
  local PERIOD, SAMPLES, LEAD, REST = 1600, 48, 270, 20
  local function in_out(u) return u < 0.5 and 4 * u ^ 3 or 1 - (-2 * u + 2) ^ 3 / 2 end
  local function ends(u)
    return 90 * u + LEAD * in_out(math.min(1, u / 0.55)), 90 * u + LEAD * in_out(math.max(0, (u - 0.45) / 0.55)) - REST
  end
  local function liquid_arc(size, stroke, color, rc)
    local c, D = size / 2, stroke * 1.4
    local ring = ui.SdfShape { shape = "ring" }
    local pie = ui.SdfShape { shape = "pie", operation = "intersect", x = 0, y = 0, width = size, height = size }
    local tail = ui.SdfShape { shape = "circle", operation = "union" }
    local drop = ui.SdfShape { shape = "circle", operation = "smooth_union", width = D, height = D }
    local keys = {}
    local function key(node, property, u, value)
      keys[node] = keys[node] or {}
      keys[node][property] = keys[node][property] or {}
      table.insert(keys[node][property], { at = u, value = value })
    end
    local function on_ring(theta, d)
      local a = math.rad(theta - 90)
      return c + rc * math.cos(a) - d / 2, c + rc * math.sin(a) - d / 2
    end
    for s = 0, SAMPLES do
      local u = s / SAMPLES
      local head, back = ends(u)
      local t = stroke * math.max(0.6, math.min(1.3, math.sqrt(110 / (head - back))))
      local o = rc + t / 2
      for property, value in pairs { x = c - o, y = c - o, width = 2 * o, height = 2 * o, thickness = t } do
        key(ring, property, u, value)
      end
      key(pie, "rotation", u, (head + back) / 2)
      key(pie, "angle", u, head - back)
      local tx, ty = on_ring(back, t)
      for property, value in pairs { x = tx, y = ty, width = t, height = t } do key(tail, property, u, value) end
      local hx, hy = on_ring(head, D)
      key(drop, "x", u, hx)
      key(drop, "y", u, hy)
    end
    local tracks = {}
    for node, properties in pairs(keys) do
      for property, list in pairs(properties) do
        node[property] = list[1].value
        tracks[#tracks + 1] = { node = node, property = property, duration = PERIOD, keyframes = list }
      end
    end
    return ui.Sdf { anchors = { fill = true }, fill_color = color, blend = stroke * 0.8, ring, pie, tail, drop }, tracks
  end

  --- libadwaita's spinner, `size` across, in `color` (the window's ink): an arc
  --- of liquid on a faint ring that draws out and gathers as it turns
  --- (with motion reduced, a still arc). `props.active()` runs it; stopped,
  --- it rests as the faint ring.
  function draw.spinner(size, color, props)
    props = props or {}
    local active = props.active or function() return true end
    local stroke = math.max(2, size / 9)
    local r = size / 2 - stroke * 0.7
    color = color or function() return P().window_fg end
    local node = ui.Item { id = props.id, x = props.x, y = props.y, anchors = props.anchors, width = size, height = size,
      visible = props.visible, accessible_role = "progress", accessible_name = props.accessible_name or "Loading",
      ui.Path { anchors = { fill = true }, view_box = { 0, 0, size, size }, d = arc(size / 2, size / 2, r, 0, 360),
        fill_color = "transparent", stroke_width = stroke, stroke_color = function() return draw.fade(get(color), 0.15) end } }
    if theme.reduced then
      ui.reparent(ui.Path { anchors = { fill = true }, view_box = { 0, 0, size, size }, d = arc(size / 2, size / 2, r, 0, 100),
        visible = function() return active() end,
        fill_color = "transparent", stroke_width = stroke, stroke_cap = "round", stroke_color = color }, node)
      return node
    end
    local sdf, tracks = liquid_arc(size, stroke, color, r)
    sdf.visible = function() return active() end
    ui.reparent(sdf, node)
    local running
    morf.effect("kit.default.spinner." .. tostring(sdf), function()
      local on = active() and (props.visible == nil or get(props.visible) ~= false)
      if on and not running then
        running = morf.animation.play { loops = "forever", { parallel = tracks } }
      elseif not on and running then
        running:stop() running = nil
      end
    end, { owner = sdf })
    return node
  end

  --- GtkImage / GtkPicture: `icon` (a symbolic name) at `pixel_size` (16)
  --- in `color`, or `source` (a file) fitted by `fit` ("cover", "contain",
  --- "fill") with `radius`, or `paintable` (a node drawn as a picture:
  --- widgets.spinner_paintable); `alt` its words to a screen reader.
  function S.image(spec)
    if spec.paintable then
      local node = ui.Item(place(spec, { width = spec.pixel_size or 16, height = spec.pixel_size or 16,
        accessible_role = "image", accessible_name = spec.alt }))
      spec.paintable.anchors = { center_in = true }
      ui.reparent(spec.paintable, node)
      return node
    end
    if spec.icon then
      local size = spec.pixel_size or spec.size or 16
      local color, tone = spec.color
      for class, role in pairs(TONE) do
        if color == nil and press.has(spec, class) then color = function() return P()[role] end tone = class end
      end
      local node = draw.icon(spec.icon, size, color, place(spec, { width = size, height = size,
        accessible_name = spec.alt, fill = spec.fill }))
      if color == nil then return draw.inked(node) end
      return tone == "dim" and draw.inked(node, theme.shape.dim_opacity) or node
    end
    local node = ui.Rect(place(spec, { width = 200, height = 140, clip = true, radius = spec.radius or 0,
      color = function() return P().thumbnail_bg end }))
    ui.reparent(ui.Image { anchors = { fill = true }, source = spec.source or "",
      fill_mode = FIT[spec.fit or "cover"] or "preserve_aspect_crop" }, node)
    node.accessible_role = "image"
    node.accessible_name = spec.alt or "Image"
    return node
  end

  -- AdwAvatar's colours, by class: the gradient's two stops and the ink.
  local AVATAR = {
    { "#83b6ec", "#337fdc", "#cfe1f5" }, { "#7ad9f1", "#0f9ac8", "#caeaf2" }, { "#8de6b1", "#29ae74", "#cef8d8" },
    { "#b5e98a", "#6ab85b", "#e6f9d7" }, { "#f8e359", "#d29d09", "#f9f4e1" }, { "#ffcb62", "#d68400", "#ffead1" },
    { "#ffa95a", "#ed5b00", "#ffe5c5" }, { "#f78773", "#e62d42", "#f8d2ce" }, { "#e973ab", "#e33b6a", "#fac7de" },
    { "#cb78d4", "#9945b5", "#e7c2e8" }, { "#9e91e8", "#7a59ca", "#d5d2f5" }, { "#e3cf9c", "#b08952", "#f2eade" },
    { "#be916d", "#785336", "#e5d6ca" }, { "#c0bfbc", "#6e6d71", "#d8d7d3" },
  }
  draw.avatar_colors = AVATAR

  --- The colour class AdwAvatar gives `text`: g_str_hash (djb2 over signed
  --- bytes) modulo the fourteen classes, from 1.
  function draw.avatar_color(text)
    local h = 5381
    for i = 1, #text do
      local c = text:byte(i)
      if c >= 128 then c = c - 256 end
      h = (h * 33 + c) % 4294967296
    end
    return h % #AVATAR + 1
  end

  --- AdwAvatar's initials: the first letter, and the one after the last space.
  function draw.initials(name)
    local text = (tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    if text == "" then return "" end
    local out = { utf8.char(utf8.codepoint(text, 1)) }
    local last = text:match(".* ()")
    if last and last <= #text then out[2] = utf8.char(utf8.codepoint(text, last)) end
    return table.concat(out):upper()
  end

  local function nth(text, i)
    local n = 0
    for _, c in utf8.codes(text) do n = n + 1 if n == i then return utf8.char(c) end end
    return ""
  end

  -- Letters a field can draw at the cap height: Latin, Greek, Cyrillic.
  local function drawable(text)
    for _, c in utf8.codes(text) do if c >= 0x0530 then return false end end
    return true
  end

  --- An avatar's initials as the letters of one distance field: when the
  --- name changes each letter morphs into its new one as they slide to
  --- where they sit, and a letter that comes or goes fades. Other
  --- scripts are written as text.
  local function initials(size, shown, ink)
    local fs = math.floor(size * 0.4)
    local cap, room = fs * 0.73, fs * 1.4
    local key = tostring(shown)
    local now_text = shown()
    local target = morf.signal("kit.default.avatar.target." .. key, now_text)
    local progress = morf.signal("kit.default.avatar.morph." .. key, 0)
    local glide = { duration = theme.reduced and 0 or 320, easing = "in_out_cubic" }
    local probes, shapes, fresh = {}, {}, {}
    for i = 1, 2 do
      probes[i] = draw.text { text = function() return i == 1 and nth(target:get(), 1) or target:get() end,
        font_size = fs, font_weight = 700, color = ink, anchors = { center_in = true },
        opacity = function() return (i == 2 and not drawable(target:get())) and 1 or 0 end }
      local first = nth(now_text, i)
      if first == "" then first = "A" end
      shapes[i] = ui.SdfShape { shape = "glyph", glyph = first, glyph_morph_to = first, font_family = theme.font,
        font_weight = 700, width = room, height = cap, y = (size - cap) / 2,
        opacity = function() return nth(target:get(), i) ~= "" and 1 or 0 end,
        behavior = { opacity = { duration = theme.reduced and 0 or 160 } } }
    end
    local busy, pending, sliding, moving = false, nil, false, nil
    local function start(text)
      local was = now_text
      now_text = text
      for i = 1, 2 do
        local c, before = nth(text, i), nth(was, i)
        fresh[i] = before == "" and c ~= ""
        if c == "" then shapes[i].glyph_morph_to = shapes[i].glyph
        elseif fresh[i] or theme.reduced then shapes[i].glyph, shapes[i].glyph_morph_to = c, c
        else shapes[i].glyph_morph_to = c end
      end
      sliding = not theme.reduced
      target:set(text)
      if theme.reduced then return end
      busy = true
      progress:set(1)
    end
    local field = ui.Sdf { anchors = { fill = true }, fill_color = ink, shapes[1], shapes[2],
      visible = function() return drawable(target:get()) end,
      morph_progress = function() return progress:get() end,
      behavior = { morph_progress = { duration = glide.duration, easing = glide.easing, on_finished = function()
        if progress:get() < 1 then return end
        for i = 1, 2 do shapes[i].glyph = shapes[i].glyph_morph_to end
        progress:set(0)
        busy = false
        if pending then
          local text = pending
          pending = nil
          morf.time.timer(16, function() if text ~= now_text and not busy then start(text) end end, false)
        end
      end } } }
    -- Each letter centred on its advance (the first's, and the pair's less
    -- it), the pair centred on the disc; after a change of name they slide
    -- there, otherwise they are put.
    morf.effect("kit.default.avatar.place." .. key, function()
      local a1, pair = probes[1].layout_width, probes[2].layout_width
      if a1 == nil or pair == nil then return end
      local a2 = math.max(0, pair - a1)
      local left = (size - a1 - a2) / 2
      local at = { left + a1 / 2 - room / 2, left + a1 + a2 / 2 - room / 2 }
      if moving then moving:stop() moving = nil end
      local tracks = {}
      for i = 1, 2 do
        if sliding and not fresh[i] then
          tracks[#tracks + 1] = { node = shapes[i], property = "x", to = at[i], duration = glide.duration,
            easing = glide.easing }
        else shapes[i].x = at[i] end
      end
      sliding, fresh = false, {}
      if #tracks > 0 then moving = morf.animation.play { { parallel = tracks }, on_finished = function() moving = nil end } end
    end, { owner = field })
    morf.effect("kit.default.avatar." .. key, function()
      local text = shown()
      if text == now_text then pending = nil return end
      if busy then pending = text return end
      start(text)
    end, { owner = field })
    return ui.Item { anchors = { fill = true }, probes[1], probes[2], field }
  end

  --- AdwAvatar: `text` (the name: its initials, on the gradient AdwAvatar
  --- hashes from it), `size` (32), `show_initials` (true), `icon_name`
  --- (drawn without initials; "person"), `custom_image` (a picture file or
  --- a node over both; `source` the same).
  function S.avatar(spec)
    local size = spec.size or 32
    local function name() return tostring(get(spec.text) or "") end
    local function colors() return AVATAR[draw.avatar_color(name())] end
    local node = ui.Rect(place(spec, { width = size, height = size, radius = size / 2, clip = true,
      gradient = function() local c = colors() return { angle = 180, stops = { c[1], c[2] } } end }))
    local function shown()
      if get(spec.show_initials) == false then return "" end
      return draw.initials(name())
    end
    local letters = initials(size, shown, function() return colors()[3] end)
    letters.visible = function() return shown() ~= "" end
    ui.reparent(letters, node)
    ui.reparent(draw.icon(spec.icon_name or "person", math.floor(size / 2), function() return colors()[3] end,
      { anchors = { center_in = true }, visible = function() return shown() == "" end }), node)
    local image = spec.custom_image or spec.source
    if type(image) == "userdata" or (type(image) == "table" and image.id ~= nil) then
      image.anchors = { fill = true }
      ui.reparent(image, node)
    elseif image then
      ui.reparent(ui.Image { anchors = { fill = true }, source = image, fill_mode = "preserve_aspect_crop",
        visible = function() return (get(image) or "") ~= "" end }, node)
    end
    node.accessible_role, node.accessible_name = "image", spec.accessible_name or name
    return node
  end

  --- AdwSpinner: `size` (32), `active` (a binding; on by default).
  function S.spinner(spec)
    return draw.spinner(spec.size or 32, spec.color, spec)
  end

  -- A busy bar's slug of liquid, `W` along a track `th` thick: it runs to
  -- the far end and back, drawing out as it sets off with its tail lagging
  -- and gathering against the end, thinner the longer it is; a bead lags
  -- behind on a thread and runs back in as it stops.
  local SLUG_PERIOD, SLUG_SAMPLES = 1800, 36
  local function slug(W, th, color)
    local L = math.max(24, W * 0.22)
    local travel = math.max(0, W - L)
    local body = ui.SdfShape { shape = "capsule" }
    local thread = ui.SdfShape { shape = "capsule", operation = "smooth_union" }
    local bead = ui.SdfShape { shape = "circle", operation = "smooth_union" }
    local keys = {}
    local function key(node, property, u, value)
      keys[node] = keys[node] or {}
      keys[node][property] = keys[node][property] or {}
      table.insert(keys[node][property], { at = u, value = value })
    end
    for s = 0, SLUG_SAMPLES do
      local u = s / SLUG_SAMPLES
      local back = u * 2 > 1
      local half = back and u * 2 - 1 or u * 2
      local lead = in_out(math.min(1, half / 0.94))
      local tail = in_out(math.max(0, (half - 0.06) / 0.94))
      local drag = in_out(math.max(0, (half - 0.15) / 0.85))
      local left, right, bx
      if back then
        left, right, bx = travel * (1 - lead), L + travel * (1 - tail), L + travel * (1 - drag)
      else
        left, right, bx = travel * tail, L + travel * lead, travel * drag
      end
      local h = th * math.max(0.62, math.min(1, math.sqrt(L / math.max(1, right - left))))
      for property, value in pairs { x = left, y = (th - h) / 2, width = right - left, height = h } do
        key(body, property, u, value)
      end
      local cx = back and bx - th * 0.6 or bx + th * 0.6
      local near = back and right or left
      local out = math.max(0, math.min(1, (math.abs(near - cx) - th * 0.6) / (th * 1.5)))
      local d, t = math.max(1e-3, th * 0.75 * out), math.max(1e-3, th * 0.3 * out)
      for property, value in pairs { x = cx - d / 2, y = (th - d) / 2, width = d, height = d } do
        key(bead, property, u, value)
      end
      for property, value in pairs { x = math.min(cx, near), y = (th - t) / 2, width = math.max(1e-3, math.abs(near - cx)), height = t } do
        key(thread, property, u, value)
      end
    end
    local tracks = {}
    for node, properties in pairs(keys) do
      for property, list in pairs(properties) do
        node[property] = list[1].value
        tracks[#tracks + 1] = { node = node, property = property, duration = SLUG_PERIOD, keyframes = list }
      end
    end
    return ui.Sdf { anchors = { fill = true }, fill_color = color, blend = th * 0.7, body, thread, bead }, tracks
  end

  --- GtkProgressBar: `fraction` (0..1, a binding), `pulse` (a binding:
  --- busy with no fraction, a slug of liquid running to and fro), `text`
  --- beside it; `osd` in white, for the dark osd ground.
  function S.progress_bar(spec)
    local osd = press.has(spec, "osd")
    local th = 6
    local node = ui.Item(place(spec, { width = 200, height = spec.text and 28 or th,
      accessible_role = "progress" }))
    local function w() return node.layout_width or 0 end
    local function fraction() return clamp01(get(spec.fraction)) end
    local function busy() return get(spec.pulse) and true or false end
    local function ink() return osd and morf.color("#ffffff") or P().accent_bg end
    ui.reparent(ui.Rect { anchors = { left = true, right = true, bottom = true }, height = th, radius = th / 2,
      color = function() return osd and morf.color("#ffffff"):alpha(0.25) or P().track end }, node)
    ui.reparent(ui.Rect { id = spec.id and (spec.id .. "-fill") or nil, anchors = { left = true, bottom = true },
      height = th, radius = th / 2, width = function() return busy() and 0 or w() * fraction() end, color = ink,
      behavior = { width = draw.quick() } }, node)
    if spec.pulse ~= nil then
      local lane = ui.Item { id = spec.id and (spec.id .. "-pulse") or nil, anchors = { left = true, right = true, bottom = true },
        height = th, visible = busy }
      ui.reparent(lane, node)
      local built, running
      local function halt() if running then running:stop() running = nil end end
      morf.effect("kit.default.pulse." .. tostring(lane), function()
        local W, on = w(), busy()
        if built and built.W ~= W then halt() ui.destroy(built.node) built = nil end
        if not on or W <= 0 then halt() return end
        if not built then
          if theme.reduced then
            local L = math.max(24, W * 0.22)
            built = { W = W, node = ui.Rect { x = (W - L) / 2, width = L, height = th, radius = th / 2, color = ink } }
          else
            local sdf, tracks = slug(W, th, ink)
            built = { W = W, node = sdf, tracks = tracks }
          end
          ui.reparent(built.node, lane)
        end
        if built.tracks and not running then
          running = morf.animation.play { loops = "forever", { parallel = built.tracks } }
        end
      end, { owner = lane })
    end
    if spec.text then
      ui.reparent(draw.text { anchors = { left = true, top = true }, height = 18, text = spec.text,
        font_size = theme.size.small, color = function() return P().dim_fg end }, node)
    end
    node.accessible = { value = fraction, minimum = 0, maximum = 1 }
    return node
  end

  --- GtkLevelBar: `value` (a binding) between `min_value` (0) and
  --- `max_value` (1); `mode` "continuous" or "discrete" (one block per
  --- step); `offsets` { low, high } colour it warning below low and success
  --- above high, the accent between.
  function S.level_bar(spec)
    local lo, hi = spec.min_value or 0, spec.max_value or 1
    local th = spec.thickness or 6
    local vertical = spec.orientation == "vertical"
    local node = ui.Item(place(spec, { width = vertical and th or 200, height = vertical and 120 or th,
      accessible_role = "meter" }))
    local function fraction() return clamp01(((tonumber(get(spec.value)) or 0) - lo) / math.max(1e-9, hi - lo)) end
    local function tone()
      local p, f, offsets = P(), fraction(), spec.offsets or {}
      if offsets.low and f < offsets.low then return p.warning_bg end
      if offsets.high and f >= offsets.high then return p.success_bg end
      return p.accent_bg
    end
    local blocks = spec.mode == "discrete" and math.max(1, math.floor(hi - lo)) or 1
    local gap = blocks > 1 and 2 or 0
    for i = 1, blocks do
      local function from() return (i - 1) / blocks end
      local function extent()
        local size = vertical and (node.layout_height or 0) or (node.layout_width or 0)
        return (size - gap * (blocks - 1)) / blocks
      end
      local function at() return (i - 1) * (extent() + gap) end
      local function full() return clamp01((fraction() - from()) * blocks) end
      ui.reparent(ui.Rect { radius = th / 2, color = function() return P().track end,
        x = not vertical and at or 0, y = vertical and at or 0,
        width = vertical and th or extent, height = vertical and extent or th }, node)
      ui.reparent(ui.Rect { radius = th / 2, color = tone,
        x = not vertical and at or 0,
        y = vertical and function() return at() + extent() * (1 - full()) end or 0,
        width = vertical and th or function() return extent() * full() end,
        height = vertical and function() return extent() * full() end or th,
        behavior = { width = draw.quick(), height = draw.quick() } }, node)
    end
    node.accessible = { value = function() return tonumber(get(spec.value)) or 0 end, minimum = lo, maximum = hi }
    return node
  end

  --- GtkSeparator: a hairline along `orientation` ("horizontal"), across
  --- its parent unless its length is given; the `spacer` variant keeps its
  --- room and draws nothing.
  function S.separator(spec)
    local vertical = spec.orientation == "vertical"
    local sized = (vertical and spec.height ~= nil) or (not vertical and spec.width ~= nil)
    return ui.Rect(place(spec, { width = vertical and 1 or nil, height = vertical and nil or 1,
      anchors = spec.anchors or (not sized and (vertical and { top = true, bottom = true } or { left = true, right = true })) or nil,
      color = function()
        if press.has(spec, "spacer") then return fade(P().border, 0) end
        return P().border
      end }))
  end

  --- AdwStatusPage: an `icon_name` large and dim (or `paintable`, a node in
  --- its place), `title`, `description`,
  --- and a child below; `compact` smaller, for a sidebar or a popover.
  function S.status_page(spec)
    local compact = press.has(spec, "compact")
    local column = { anchors = { center_in = true }, gap = compact and 6 or 12, align = "center" }
    if spec.paintable then
      column[#column + 1] = spec.paintable
    elseif spec.icon_name then
      column[#column + 1] = draw.icon(spec.icon_name, compact and 32 or 96, function() return fade(P().window_fg, 0.55) end)
    end
    local width = spec.width and function() return math.max(1, (get(spec.width) or 0) - 48) end or 360
    if spec.title then
      local face = theme.type[compact and "title_2" or "title_1"]
      column[#column + 1] = draw.text { text = spec.title, font_size = face.size, font_weight = face.weight,
        horizontal_alignment = "center", wrap = true, width = width, accessible_role = "heading" }
    end
    if spec.description then
      column[#column + 1] = draw.text { text = spec.description, horizontal_alignment = "center", wrap = true,
        width = width }
    end
    for _, child in ipairs(spec) do column[#column + 1] = child end
    local node = ui.Item(place(spec, { width = 400, height = 320 }))
    ui.reparent(ui.Column(column), node)
    return draw.holds(node, column)
  end

  --- GtkShortcutLabel: `accelerator` ("Ctrl+Shift+T"), each key a keycap.
  function S.shortcut_label(spec)
    local h = spec.height or 22
    local row = { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible, gap = 4,
      align = "center", accessible_role = "label", accessible_name = spec.accelerator }
    for key in tostring(get(spec.accelerator) or ""):gmatch("[^+]+") do
      local width = math.max(h + 2, utf8.len(key) * 8 + 14)
      row[#row + 1] = ui.Item { width = width, height = h,
        ui.Rect { anchors = { fill = true }, radius = R.small, color = draw.wash("button"),
          border_width = 1, border_color = function() local p = P() return p.strong and p.border or fade(p.window_fg, 0.12) end },
        draw.text { anchors = { center_in = true }, text = key, font_size = theme.size.small - 1, font_weight = 700,
          color = function() return P().dim_fg end } }
    end
    return ui.Row(row)
  end

  --- AdwWindowTitle: `title` bold and `subtitle` dim under it, centred.
  function S.window_title(spec)
    local column = { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors or { center_in = true },
      visible = spec.visible, gap = 0, align = "center", accessible_role = "heading",
      draw.text { text = spec.title or "", font_weight = 700, elide = "right", width = spec.width,
        horizontal_alignment = "center" } }
    if spec.subtitle then
      column[#column + 1] = draw.text { text = spec.subtitle, font_size = theme.size.small, elide = "right",
        width = spec.width, horizontal_alignment = "center", color = function() return P().dim_fg end }
    end
    return ui.Column(column)
  end

  --- AdwButtonContent: `icon_name` before `label`, as a button's child;
  --- `use_underline` underlines the letter after an underscore,
  --- `can_shrink` with a `width` elides the label to fit.
  function S.button_content(spec)
    local color = spec.color or function() return P().window_fg end
    local props = { font_weight = 700, color = color }
    local label = spec.label or ""
    if spec.use_underline and type(label) == "string" then props.spans = require("lib.kit.archetypes.press").mnemonic(label) else props.text = label end
    if spec.can_shrink and spec.width then
      props.width = math.max(1, spec.width - (spec.icon_name and 22 or 0))
      props.elide = "right"
    end
    return ui.Row { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors or { center_in = true },
      visible = spec.visible, gap = 6, align = "center",
      spec.icon_name and draw.icon(spec.icon_name, 16, color) or nil,
      draw.text(props) }
  end
end
