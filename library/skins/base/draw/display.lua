-- The default kit's display widgets besides `label`, `box` and `frame`
-- (text.lua, containers.lua): image, avatar, spinner, progress_bar,
-- level_bar, separator, status_page, shortcut_label, window_title and
-- button_content, as libadwaita draws them; the spinner and the busy
-- bar's slug are motion verbs (`draw.motion.busy`, `busy_bar`).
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

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local X = theme.extra or {}
  local square = theme.shape and theme.shape.pill == "square"
  local get = draw.get
  local press = require("lib.kit.archetypes.press")
  -- The spinner and busy bar are verbs; a kit that loads this file alone gets the base ones.
  require("lib.kit.motion").attach(theme, draw)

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
    local r = spec.radius or 0
    local props = place(spec, { width = 200, height = 140, clip = true,
      draw.surface { anchors = { fill = true }, size = "none", radius = r, fill = function() return P().thumbnail_bg end } })
    local node = r == 0 and ui.Item(props) or draw.clip(props, "none", r)
    ui.reparent(ui.Image { anchors = { fill = true }, source = spec.source or "",
      fill_mode = FIT[spec.fit or "cover"] or "preserve_aspect_crop" }, node)
    node.accessible_role = "image"
    node.accessible_name = spec.alt or "Image"
    return node
  end

  -- AdwAvatar's colours, by class: a pale and a full tone, and the ink.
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
  local function initials(size, shown, ink, first, static)
    local fs = math.floor(size * 0.4)
    local weight = X.label_weight or 700
    if static or X.plain_initials then
      return draw.text { anchors = { center_in = true }, text = shown, font_size = fs, font_weight = weight,
        color = ink, horizontal_alignment = "center", vertical_alignment = "center" }
    end
    local cap, room = fs * 0.73, fs * 1.4
    local key = tostring(shown) .. "." .. size
    local now_text = first or shown()
    local glide = draw.timing("morph")
    local plain = draw.text { anchors = { center_in = true }, text = now_text, font_size = fs, font_weight = weight,
      color = ink, horizontal_alignment = "center", vertical_alignment = "center" }
    local container = ui.Item { anchors = { fill = true }, plain }
    local target, progress, probes, shapes, fresh, field
    local busy, pending, sliding, moving = false, nil, false, nil
    local start
    local function build(initial)
      target = morf.signal("kit.default.avatar.target." .. key, initial)
      progress = morf.signal("kit.default.avatar.morph." .. key, 0)
      probes, shapes, fresh = {}, {}, {}
      for i = 1, 2 do
        probes[i] = draw.text { text = function() return i == 1 and nth(target:get(), 1) or target:get() end,
          font_size = fs, font_weight = weight, color = ink, anchors = { center_in = true },
          horizontal_alignment = "center", vertical_alignment = "center",
          opacity = function() return (i == 2 and not drawable(target:get())) and 1 or 0 end }
        local first_ch = nth(initial, i)
        if first_ch == "" then first_ch = "A" end
        shapes[i] = ui.SdfShape { shape = "glyph", glyph = first_ch, glyph_morph_to = first_ch, font_family = theme.font,
          font_weight = weight, width = room, height = cap, anchors = { vertical_center = true },
          opacity = function() return nth(target:get(), i) ~= "" and 1 or 0 end,
          behavior = { opacity = { duration = theme.reduced and 0 or 160 } } }
      end
      field = ui.Sdf { anchors = { fill = true }, fill_color = ink, shapes[1], shapes[2],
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
      plain.visible = false
      ui.reparent(probes[1], container)
      ui.reparent(probes[2], container)
      ui.reparent(field, container)
    end
    start = function(text)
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
    morf.effect("kit.default.avatar." .. key, function()
      local text = shown()
      if text == now_text then pending = nil return end
      if not field then
        require("lib.kit.props").untracked(function()
          build(now_text)
          start(text)
        end)
        return
      end
      if busy then pending = text return end
      start(text)
    end, { owner = container })
    return container
  end

  --- AdwAvatar: `text` (the name: its initials, on the full tone of the
  --- colour AdwAvatar hashes from it), `size` (32), `show_initials` (true), `icon_name`
  --- (drawn without initials; "person"), `custom_image` (a picture file or
  --- a node over both; `source` the same). `look`, from a skin drawing
  --- its own over this one: `gradient`, the disc's in place of the tone, and `mask`, a node
  --- the disc and its picture are cut by in place of the disc's corners.
  function S.avatar(spec, look)
    look = look or {}
    local function size() return get(spec.size) or 32 end
    local function name() return tostring(get(spec.text) or "") end
    local function colors() return AVATAR[draw.avatar_color(name())] end
    local function radius() return (square or look.mask) and 0 or size() / 2 end
    local face = ui.Item { anchors = { fill = true } }
    local props = place(spec, { width = size, height = size, mask = look.mask,
      ui.Sdf(draw.edged { anchors = { fill = true },
        gradient = look.gradient, fill_color = not look.gradient and function() return colors()[2] end or nil,
        draw.box({ anchors = { fill = true } }, "full", radius) }), face })
    local node = look.mask and ui.Item(props) or draw.clip(props, "full", radius)
    local function shown()
      if get(spec.show_initials) == false then return "" end
      return draw.initials(name())
    end
    local static_text = type(spec.text) ~= "function"
    local now = shown()
    if not static_text or type(spec.show_initials) == "function" then
      morf.effect("kit.default.avatar.now." .. tostring(node), function() now = shown() end, { owner = node })
    end
    local function image() return get(spec.custom_image) or get(spec.source) end
    local function is_node(v) return type(v) == "userdata" or (type(v) == "table" and v.id ~= nil) end
    -- What a size or a picture given as a node changes, made again.
    require("lib.kit.props").fill(face, "kit.default.avatar.fill." .. tostring(node), function()
      return { size(), image() }
    end, function(v)
      local s, pic = v[1], v[2]
      local ink = function() return colors()[3] end
      local letters = initials(s, static_text and now or shown, ink, now, static_text)
      letters.visible = function() return shown() ~= "" end
      local out = { letters, draw.icon(function() return get(spec.icon_name) or "person" end, math.floor(s / 2), ink,
        { anchors = { center_in = true }, visible = function() return shown() == "" end }) }
      if is_node(pic) then
        pic.anchors = { fill = true }
        out[#out + 1] = pic
      elseif pic ~= nil then
        out[#out + 1] = ui.Image { anchors = { fill = true }, source = function() return image() or "" end,
          fill_mode = "preserve_aspect_crop", visible = function() return (image() or "") ~= "" end }
      end
      return out
    end, { keep = is_node })
    node.accessible_role, node.accessible_name = "image", spec.accessible_name or name
    return node
  end

  --- AdwSpinner: `size` (32), `active` (a binding; on by default).
  function S.spinner(spec)
    return draw.motion.busy(spec.size or 32, spec.color, spec)
  end

  --- GtkProgressBar: `fraction` (0..1, a binding), `pulse` (a binding:
  --- busy with no fraction, a slug of liquid running to and fro), `text`
  --- beside it; `osd` in white, for the dark osd ground.
  function S.progress_bar(spec)
    local osd = press.has(spec, "osd")
    -- A skin's own bar (`tokens.extra.progress`): its `height`, and `line`,
    -- its trough and fill lined in the strong line.
    local own = X.progress or {}
    local th = own.height or 6
    local pr = square and 0 or th / 2
    local lined = own.line and not osd and { color = function()
      local p = P()
      return p.strong and p.border or (p.line_strong or p.border)
    end } or nil
    local node = ui.Item(place(spec, { width = 200, height = spec.text and 28 or th,
      accessible_role = "progress" }))
    local function w() return node.layout_width or 0 end
    local function fraction() return clamp01(get(spec.fraction)) end
    local function busy() return get(spec.pulse) and true or false end
    local function osd_ink() local p = P() return p.ink_inverse or morf.color("#ffffff") end
    local function ink() return osd and osd_ink() or P().accent_bg end
    ui.reparent(own.dots and not osd and draw.dots({ width = w,
      anchors = { left = true, bottom = true, bottom_margin = th / 2 - 1 } }, function() return P().line_strong or P().track end)
      or draw.surface { anchors = { left = true, right = true, bottom = true }, height = th, size = "full",
        radius = pr, border = lined, fill = function() return osd and fade(osd_ink(), 0.25) or P().track end }, node)
    ui.reparent(draw.surface { id = spec.id and (spec.id .. "-fill") or nil, anchors = { left = true, bottom = true },
      height = th, size = "full", radius = pr, width = function() return busy() and 0 or w() * fraction() end,
      border = lined, fill = ink, behavior = { width = draw.quick() } }, node)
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
            built = { W = W, node = draw.surface { x = (W - L) / 2, width = L, height = th, size = "full", radius = pr,
              fill = ink } }
          else
            local sdf, tracks = draw.motion.busy_bar(W, th, ink)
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
    -- A skin's block meter (`tokens.extra.meter`): cells `block` wide,
    -- `gap` apart, stretched to fill the width; on a pixel edge exactly so,
    -- as many as fit and the level in whole ones.
    local M = X.meter
    if M and not vertical and spec.mode ~= "discrete" then
      local whole = (theme.shape or {}).edge == "pixel"
      local function w() return node.layout_width or 0 end
      local function count() return math.max(1, math.floor((w() + M.gap) / (M.block + M.gap))) end
      local function row(color)
        if whole then
          return ui.Sdf(draw.edged { height = th, fill_color = color,
            width = function() return count() * (M.block + M.gap) - M.gap end,
            ui.SdfShape { shape = "box", anchors = { fill = true }, repeat_cell = M.block, repeat_gap = M.gap } })
        end
        return ui.Path { width = w, height = th, fill_color = color,
          d = function() return morf.geometry.segments(w(), th, count(), M.gap) end }
      end
      ui.reparent(row(function() return P().track end), node)
      local fill = ui.Item { clip = true, height = th, width = 0,
        visible = function() return w() > 0 and fraction() > 0 end, row(tone) }
      local last_f, running
      morf.effect("kit.default.level_bar.meter." .. tostring(fill), function()
        local W, f = w(), fraction()
        local target = whole and math.floor(count() * f + 0.5) * (M.block + M.gap) or W * f
        if W <= 0 or last_f == nil or last_f == f or theme.reduced then
          if running then running:stop() running = nil end
          fill.width = target
        else
          if running then running:stop() end
          running = morf.animation.play {
            { node = fill, property = "width", to = target, duration = theme.duration.small, easing = theme.ease.standard },
            on_finished = function() running = nil end,
          }
        end
        if W > 0 then last_f = f end
      end, { owner = fill })
      ui.reparent(fill, node)
      node.accessible = { value = function() return tonumber(get(spec.value)) or 0 end, minimum = lo, maximum = hi }
      return node
    end
    local blocks = spec.mode == "discrete" and math.max(1, math.floor(hi - lo)) or 1
    local gap = blocks > 1 and 2 or 0
    local lr = square and 0 or th / 2
    for i = 1, blocks do
      local function from() return (i - 1) / blocks end
      local function extent()
        local size = vertical and (node.layout_height or 0) or (node.layout_width or 0)
        return (size - gap * (blocks - 1)) / blocks
      end
      local function at() return (i - 1) * (extent() + gap) end
      local function full() return clamp01((fraction() - from()) * blocks) end
      ui.reparent(draw.surface { size = "full", radius = lr, fill = function() return P().track end,
        x = not vertical and at or 0, y = vertical and at or 0,
        width = vertical and th or extent, height = vertical and extent or th }, node)
      local fill = draw.surface { size = "full", radius = lr, fill = tone,
        visible = function() return extent() > 0 and full() > 0 end,
        x = not vertical and at or 0,
        y = vertical and function() return at() + extent() * (1 - full()) end or 0,
        width = vertical and th or 0,
        height = vertical and 0 or th }
      local last_f, running
      morf.effect("kit.default.level_bar.block." .. tostring(fill), function()
        local ext, f = extent(), full()
        local target = math.max(0, ext * f)
        local prop = vertical and "height" or "width"
        if ext <= 0 or last_f == nil or last_f == f or theme.reduced then
          if running then running:stop() running = nil end
          fill[prop] = target
          if vertical then fill.y = at() + ext * (1 - f) end
        else
          if running then running:stop() end
          local steps = { { node = fill, property = prop, to = target, duration = theme.duration.small, easing = theme.ease.standard } }
          if vertical then
            steps[2] = { node = fill, property = "y", to = at() + ext * (1 - f), duration = theme.duration.small, easing = theme.ease.standard }
          end
          running = morf.animation.play { { parallel = steps }, on_finished = function() running = nil end }
        end
        if ext > 0 then last_f = f end
      end, { owner = fill })
      ui.reparent(fill, node)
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

  --- AdwStatusPage: an `icon_name` at 128 px and dim (or `paintable`, a
  --- node in its place) 24 px over `title` in title-1 and `description`,
  --- clamped to 600 px, and its children (or `child`) 36 px below; 36 px margins, centred
  --- in a given `height` and scrolled when taller, else as tall as they are.
  --- `compact` takes a 96 px icon 12 px over a title-2 title and 24 px
  --- margins, for a sidebar or a popover; `spinner` the same with a 64 px
  --- icon, for a spinner's paintable.
  function S.status_page(spec)
    local compact, spinning = press.has(spec, "compact"), press.has(spec, "spinner")
    local small = compact or spinning
    local margin = small and 24 or 36
    local node
    local function host_w()
      local w = get(spec.width)
      if type(w) == "number" and w > 0 then return w end
      if node and (node.layout_width or 0) > 0 then return node.layout_width end
      return 424
    end
    local function inner()
      return math.max(1, math.min(600, host_w() - 24))
    end
    local under = small and 12 or 24
    local column = ui.Column { gap = margin, align = "center" }
    -- The icon or picture, the words and the children, made again when one is set.
    local given = {}
    for _, child in ipairs(spec) do given[child] = true end
    local function caller(n) return given[n] == true end
    local shown_picture, pieces
    require("lib.kit.props").fill(column, "kit.default.status_page." .. tostring(column), function()
      return { get(spec.title), get(spec.description), get(spec.paintable), get(spec.icon_name), get(spec.child) }
    end, function(v)
      local head = { gap = 12, align = "center" }
      local title, description, p, icon_name = v[1], v[2], v[3], v[4]
      local worded = title ~= nil or description ~= nil
      shown_picture = p
      if p then
        given[p] = true
        head[#head + 1] = worded and ui.Item { width = function() return p.layout_width or 0 end,
          height = function() return (p.layout_height or 0) + under end, p } or p
      elseif icon_name then
        local size = spinning and 64 or (compact and 96 or 128)
        local icon = draw.icon(icon_name, size, function()
          local pal = P()
          return fade(pal.window_fg, pal.strong and 0.9 or (pal.dark and 0.45 or (theme.shape.dim_opacity or 0.55)))
        end)
        head[#head + 1] = worded and ui.Item { width = size, height = size + under, icon } or icon
      end
      if title then
        local face = theme.type[small and "title_2" or "title_1"]
        head[#head + 1] = draw.text { text = title, font_size = face.size,
          font_weight = face.weight, horizontal_alignment = "center", wrap = true, width = inner,
          accessible_role = "heading" }
      end
      if description then
        head[#head + 1] = draw.text { text = description, horizontal_alignment = "center", wrap = true,
          width = inner }
      end
      pieces = {}
      for i = 1, #head do pieces[i] = head[i] end
      if node then draw.holds(node, pieces) end
      local out = { ui.Column(head) }
      local child = v[5]
      if child then given[child] = true out[#out + 1] = child end
      for _, c in ipairs(spec) do out[#out + 1] = c end
      return out
    end, { keep = caller, rescue = function() return { shown_picture } end })
    column.x = function() return math.floor((host_w() - (column.layout_width or 0)) / 2) end
    local function tall() return (column.layout_height or 0) + 2 * margin end
    local stretched = spec.anchors and (spec.anchors.fill or (spec.anchors.left and spec.anchors.right))
    if spec.height == nil then
      node = ui.Item(place(spec, { width = not stretched and 424 or nil, height = tall }))
      column.y = margin
      ui.reparent(column, node)
    else
      local function room() return get(spec.height) or 0 end
      column.y = function() return math.max(margin, math.floor((room() - (column.layout_height or 0)) / 2)) end
      local content = ui.Item { width = spec.width or host_w, height = function() return math.max(room(), tall()) end, column }
      node = ui.Item(place(spec, { width = not stretched and 424 or nil }))
      ui.reparent((require("lib.kit.archetypes.scroll").make("scrolled_window", { width = spec.width or host_w,
        height = spec.height, clip = true, focus_policy = "none",
        variant = spec.scroll_variant or "undershoot_top", content })), node)
    end
    return draw.holds(node, pieces or {})
  end


  function S.shortcut_label(spec)
    local h = spec.height or 22
    local function keys() return tostring(get(spec.accelerator) or "") end
    local row = ui.Row { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible, gap = 4,
      align = "center", accessible_role = "label",
      accessible_name = function() local k = keys() if k == "" then return get(spec.disabled_text) or "" end return k end }
    -- One keycap per key, made again when the accelerator is set.
    return require("lib.kit.props").fill(row, "kit.default.shortcut_label." .. tostring(row), function()
      return { keys(), get(spec.disabled_text) }
    end, function(v)
      local out, now, disabled = {}, v[1], v[2]
      if now == "" and disabled then
        out[1] = draw.text { text = disabled, font_size = theme.size.normal, color = function() return P().dim_fg end }
      end
      for key in now:gmatch("[^+]+") do
        local lbl = draw.text { anchors = { center_in = true }, text = key, font_size = theme.size.small - 1,
          font_weight = 700, color = function() local p = P() return p.strong and p.window_fg or fade(p.window_fg, 0.88) end }
        out[#out + 1] = ui.Item {
          width = function() return math.max(h + 2, math.ceil((lbl.layout_width or 0) + 14)) end,
          height = h,
          draw.surface { anchors = { fill = true }, size = "small", fill = draw.wash("button"),
            border = { width = 1, color = function() local p = P() return p.strong and p.border or fade(p.window_fg, 0.12) end },
            shadow = { color = function()
              local p = P()
              return p.strong and fade(p.shade, 0) or (p.shade or morf.color("#000006")):alpha(p.dark and 0.25 or 0.12)
            end, offset_y = 1, blur = 1 } },
          lbl }
      end
      return out
    end)
  end


  function S.window_title(spec)
    local column = ui.Column { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors or { center_in = true },
      visible = spec.visible, gap = 1, align = "center", accessible_role = "heading",
      accessible_name = function() return tostring(get(spec.title) or "") end }
    -- The subtitle's line is there only while it has one.
    return require("lib.kit.props").fill(column, "kit.default.window_title." .. tostring(column), function()
      return { get(spec.title), get(spec.subtitle) }
    end, function(v)
      local out = { draw.text { text = tostring(v[1] or ""), font_weight = 700, line_height = 1.05,
        elide = "right", width = spec.width, horizontal_alignment = "center" } }
      local subtitle = v[2]
      if subtitle ~= nil and subtitle ~= "" then
        out[2] = draw.text { text = tostring(subtitle), line_height = 1.05,
          font_size = theme.size.small - 1, elide = "right", width = spec.width, horizontal_alignment = "center",
          color = function() return P().dim_fg end }
      end
      return out
    end)
  end


  local function plain_mnemonic(label)
    local out = {}
    for _, run in ipairs(press.mnemonic(label)) do out[#out + 1] = type(run) == "table" and run.text or run end
    return table.concat(out)
  end

  function S.button_content(spec)
    local row = ui.Row { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors or { center_in = true },
      visible = spec.visible, gap = 6, align = "center" }
    local color = spec.color or (draw.content_ink and draw.content_ink(row)) or function() return P().window_fg end
    local items = {}
    if not spec.color and draw.content_ink then
      draw.content_ink(row, function(fn)
        color = fn or function() return P().window_fg end
        draw.reink(items, color)
      end)
    end
    -- The icon and label, made again when one of them is set.
    require("lib.kit.props").fill(row, "kit.default.button_content." .. tostring(row), function()
      return { get(spec.label) or "", get(spec.icon_name), get(spec.width), get(spec.use_underline), get(spec.can_shrink) }
    end, function(v)
      local props = { font_weight = X.label_weight or 700, color = color }
      local label, icon_name, width = v[1], v[2], v[3]
      if v[4] and type(label) == "string" then props.text = plain_mnemonic(label) else props.text = label end
      if v[5] and width then
        props.width = math.max(1, width - (icon_name and 22 or 0))
        props.elide = "right"
      end
      local out = {}
      if icon_name then
        local icon = draw.icon(icon_name, 16, color)
        out[1] = spec.color and icon or draw.inked(icon)
      end
      local text = draw.text(props)
      out[#out + 1] = spec.color and text or draw.inked(text)
      items = out
      return out
    end)
    return row
  end
end
