-- The default kit's type: the `label` display widget, and the two helpers
-- every other file writes with -- `draw.text` (a `ui.Text` in the kit's face
-- and ink) and `draw.icon` (a symbolic icon by name, in the icon face) --
-- and `draw.morph_digits`, a number as letters of one field that morph.
--
-- A label's variants are libadwaita's type classes (title_1 .. title_4,
-- heading, body, caption, caption_heading, monospace, numeric) and its
-- colour classes (dim, accent, success, warning, error). Labels and icons
-- in the default ink take an osd box's light one, dim ones at the dim
-- opacity, also inside the kit's plain containers in it (`draw.reink`).
local ui = require("morf.ui")

local TYPE = { "title_1", "title_2", "title_3", "title_4", "heading", "body", "caption", "caption_heading",
  "monospace", "numeric" }
local TONE = { dim = "dim_fg", accent = "accent", success = "success", warning = "warning", error = "error" }
local inked = setmetatable({}, { __mode = "k" })
local held = setmetatable({}, { __mode = "k" })

return function(S, theme, draw)
  local P = theme.P

  --- A palette colour at `a` of its own alpha: the same as `:alpha(a)` on
  --- an opaque palette, and libadwaita's mixing on one whose inks carry
  --- alpha (lib.kit.skins.adwaita).
  function draw.fade(color, a) return color:alpha((color.a or 1) * a) end
  local press = require("lib.kit.archetypes.press")

  --- Text in the kit's face; `props` as a `ui.Text`'s.
  function draw.text(props)
    props.font_family = props.font_family or theme.font
    props.font_size = props.font_size or theme.size.normal
    if props.color == nil then props.color = function() return P().window_fg end end
    return ui.Text(props)
  end

  --- A symbolic icon by name (`"wifi_off"`), in the icon face; `props.fill`
  --- (a boolean or a binding) fills it in.
  function draw.icon(name, size, color, props)
    props = props or {}
    props.text = name
    if props.accessible_name == nil and props.accessible_hidden == nil then props.accessible_hidden = true end
    props.font_family = theme.icon_font
    props.font_size = size or 16
    props.color = color or function() return P().window_fg end
    local fill = props.fill
    props.fill = nil
    props.axes = function()
      local on = fill
      if type(fill) == "function" then on = fill() end
      return { FILL = on and 1 or 0, wght = 500, GRAD = 0, opsz = math.max(20, math.min(48, size or 16)) }
    end
    return ui.Text(props)
  end

  --- Digits as the letters of one distance field (`o.text`, a binding):
  --- when the number changes each digit morphs into its new one, counted
  --- from the end, as they slide to where they sit; one that comes or goes
  --- fades. `o.width`, `o.height`, `o.align` ("left", "center",
  --- "right"), `o.font_size`, `o.font_weight`, `o.color`, `o.max` (6
  --- digits). Returns the node and `drawn()`: whether the field shows the
  --- text, which it does while it is only digits.
  function draw.morph_digits(o)
    local fs, weight, N = o.font_size or theme.size.normal, o.font_weight or 400, o.max or 6
    local cap, room = fs * 0.73, fs * 1.4
    local function ok(s) return #s > 0 and #s <= N and s:match("^%d+$") ~= nil end
    local function at(s, j) local k = #s - j + 1 return k >= 1 and s:sub(k, k) or "" end
    local function value() return tostring(o.text() or "") end
    local key = tostring(o)
    local now_text = value()
    local target = morf.signal("kit.digits.target." .. key, now_text)
    local progress = morf.signal("kit.digits.morph." .. key, 0)
    local glide = { duration = theme.reduced and 0 or 280, easing = "in_out_cubic" }
    local probes, shapes, fresh = {}, {}, {}
    local function height() return (type(o.height) == "function" and o.height() or o.height) or math.ceil(fs * 1.3) end
    for k = 1, N do
      probes[k] = draw.text { text = function() local s = target:get() return k <= #s and s:sub(1, k) or "" end,
        font_size = fs, font_weight = weight, opacity = 0, accessible_hidden = true }
      local c = at(now_text, k)
      if not ok(now_text) or c == "" then c = "0" end
      shapes[k] = ui.SdfShape { shape = "glyph", glyph = c, glyph_morph_to = c, font_family = theme.font,
        font_weight = weight, width = room, height = cap, y = function() return (height() - cap) / 2 end,
        visible = function() return k <= #target:get() + 1 end,
        opacity = function() local s = target:get() return (ok(s) and at(s, k) ~= "") and 1 or 0 end,
        behavior = { opacity = { duration = theme.reduced and 0 or 140 } } }
    end
    local busy, pending, sliding, moving = false, nil, false, nil
    local function start(text)
      local was = ok(now_text) and now_text or ""
      now_text = text
      local digits = ok(text)
      for j = 1, N do
        local c, before = digits and at(text, j) or "", at(was, j)
        fresh[j] = before == "" and c ~= ""
        if c == "" then shapes[j].glyph_morph_to = shapes[j].glyph
        elseif fresh[j] or theme.reduced then shapes[j].glyph, shapes[j].glyph_morph_to = c, c
        else shapes[j].glyph_morph_to = c end
      end
      sliding = digits and was ~= "" and not theme.reduced
      target:set(text)
      if not sliding then return end
      busy = true
      progress:set(1)
    end
    local list = { anchors = { fill = true }, fill_color = o.color or function() return P().window_fg end,
      visible = function() return ok(target:get()) end,
      morph_progress = function() return progress:get() end,
      behavior = { morph_progress = { duration = glide.duration, easing = glide.easing, on_finished = function()
        if progress:get() < 1 then return end
        for j = 1, N do shapes[j].glyph = shapes[j].glyph_morph_to end
        progress:set(0)
        busy = false
        if pending then
          local text = pending
          pending = nil
          morf.time.timer(16, function() if text ~= now_text and not busy then start(text) end end, false)
        end
      end } } }
    for j = 1, N do list[j] = shapes[j] end
    local field = ui.Sdf(list)
    -- Each digit centred on its advance (the widths of the text up to it and
    -- up to the one before), the run aligned in the box; after a change
    -- they slide there, otherwise they are put.
    morf.effect("kit.digits.place." .. key, function()
      local n = #now_text
      local widths = { [0] = 0 }
      for k = 1, math.min(n, N) do
        widths[k] = probes[k].layout_width
        if widths[k] == nil then return end
      end
      if not ok(now_text) then return end
      local W = (type(o.width) == "function" and o.width() or o.width) or 0
      local off = 0
      if o.align == "right" then off = W - widths[n] elseif o.align == "center" then off = (W - widths[n]) / 2 end
      if moving then moving:stop() moving = nil end
      local tracks = {}
      for j = 1, n do
        local k = n - j + 1
        local x = off + (widths[k - 1] + widths[k]) / 2 - room / 2
        if sliding and not fresh[j] then
          tracks[#tracks + 1] = { node = shapes[j], property = "x", to = x, duration = glide.duration,
            easing = glide.easing }
        else shapes[j].x = x end
      end
      sliding, fresh = false, {}
      if #tracks > 0 then moving = morf.animation.play { { parallel = tracks }, on_finished = function() moving = nil end } end
    end, { owner = field })
    morf.effect("kit.digits." .. key, function()
      local text = value()
      if text == now_text then pending = nil return end
      if busy then pending = text return end
      start(text)
    end, { owner = field })
    local node = ui.Item { width = o.width, height = height }
    for k = 1, N do ui.reparent(probes[k], node) end
    ui.reparent(field, node)
    return node, function() return ok(target:get()) end
  end

  --- Marks `node`, a label or an icon, as drawn in the default ink, or at
  --- `share` of its alpha (a dim one).
  function draw.inked(node, share) inked[node] = share or 1 return node end

  --- Records, for `draw.reink`, those of `children` it reaches: the marked
  --- ones and the containers holding some; returns `node`, their container.
  function draw.holds(node, children)
    local kept = {}
    for _, child in ipairs(children) do
      if inked[child] or held[child] then kept[#kept + 1] = child end
    end
    if #kept > 0 then held[node] = kept end
    return node
  end

  --- Gives `color`, a binding, to those of `nodes` drawn in the default
  --- ink, at their share of it, and to those the containers among them hold.
  function draw.reink(nodes, color)
    for _, node in ipairs(nodes) do
      local share = inked[node]
      if share == 1 then node.color = color
      elseif share then node.color = function() return draw.fade(color(), share) end
      elseif held[node] then draw.reink(held[node], color) end
    end
  end

  --- GtkLabel: `text` and a `ui.Text`'s props; `variant` its classes.
  function S.label(spec)
    local props = {}
    for k, v in pairs(spec) do
      if k ~= "variant" and k ~= "widget" then props[k] = v end
    end
    for _, class in ipairs(TYPE) do
      if press.has(spec, class) then
        local face = theme.type[class]
        props.font_size = props.font_size or face.size
        props.font_weight = props.font_weight or face.weight
        props.font_family = props.font_family or face.family
        if class == "title_1" or class == "title_2" or class == "title_3" or class == "title_4" or class == "heading" then
          props.accessible_role = props.accessible_role or "heading"
        end
      end
    end
    local tone
    for class, role in pairs(TONE) do
      if press.has(spec, class) and props.color == nil then
        props.color = function() return P()[role] end
        tone = class
      end
    end
    if props.color == nil then return draw.inked(draw.text(props)) end
    if tone == "dim" then return draw.inked(draw.text(props), theme.shape.dim_opacity) end
    return draw.text(props)
  end
end
