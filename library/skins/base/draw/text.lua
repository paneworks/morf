-- The default kit's type: the `label` display widget, and the two helpers
-- every other file writes with -- `draw.text` (a `ui.Text` in the kit's face
-- and ink) and `draw.icon` (a symbolic icon by name, in the icon face).
--
-- A label's variants are libadwaita's type classes (title_1 .. title_4,
-- heading, body, caption, caption_heading, monospace, numeric) and its
-- colour classes (dim, accent, success, warning, error). Labels and icons
-- in the default ink take an osd box's light one, dim ones at the dim
-- opacity, also inside the kit's plain containers in it (`draw.reink`).
local morf = require("morf")
local ui = require("morf.ui")

local TYPE = { "title_1", "title_2", "title_3", "title_4", "heading", "body", "caption", "caption_heading",
  "monospace", "numeric" }
local TONE = { dim = "dim_fg", accent = "accent", success = "success", warning = "warning", error = "error" }
local inked = setmetatable({}, { __mode = "k" })
local reinkers = setmetatable({}, { __mode = "k" })
local held = setmetatable({}, { __mode = "k" })
local labels = setmetatable({}, { __mode = "k" })
local content_inks = setmetatable({}, { __mode = "k" })
local content_ink_hooks = setmetatable({}, { __mode = "k" })
local labels_hooked = false

return function(S, theme, draw)
  local P = theme.P
  local X = theme.extra or {}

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
    if X.fit_text then X.fit_text(props) end
    return ui.Text(props)
  end

  --- A column of labels, each a `draw.text`'s props (or false for none),
  --- that end in an ellipsis at its width, which `props.anchors` give it.
  --- `aside` (`{ width, visible }`) keeps that much of it free at the end
  --- while `visible()`.
  function draw.lines(props, labels, aside)
    local gap = props.gap or 0
    if aside then props.gap = nil end
    local column = ui.Column(aside and { gap = gap, layout = { grow = 1, minimum_width = 0 } } or props)
    column.align = "stretch"
    for _, label in ipairs(labels) do
      if label then
        label.elide = label.elide or "right"
        ui.reparent(draw.text(label), column)
      end
    end
    if not aside then return column end
    local row = ui.Flex(props)
    ui.reparent(column, row)
    ui.reparent(ui.Item { width = aside.width, height = 1, visible = aside.visible }, row)
    return row
  end

  --- A row of small squares `size` (2) across, `gap` (4) apart, in
  --- `color`, as many as `props.width` holds: a trough a skin draws dotted.
  function draw.dots(props, color, size, gap)
    size, gap = size or 2, gap or 4
    props.height, props.fill_color = size, color
    props[#props + 1] = ui.SdfShape { shape = "box", anchors = { fill = true }, repeat_cell = size, repeat_gap = gap }
    return ui.Sdf(props)
  end

  local field_icons = setmetatable({}, { __mode = "k" })
  local TEXT_ONLY = { fill = true, trace = true, color = true, font_family = true, font_size = true, font_weight = true,
    line_height = true, horizontal_alignment = true, vertical_alignment = true, axes = true, text = true }

  --- Gives an icon `color`: its fill when it is drawn as a field, its
  --- colour when it is drawn as text.
  function draw.ink_icon(node, color)
    if field_icons[node] then node.fill_color = color else node.color = color end
  end

  -- An icon as a `ui.Sdf` of the glyph run's outline, for a skin whose
  -- `icon_mode` is "field": `icon_field` adds to the field, `icon_shape`
  -- to its layer, and `props.trace` strokes its outline that far round.
  local function field_icon(name, size, color, props)
    local box, scale = size or 16, X.icon_scale or 1
    local fill, ink = props.fill, color or function() return P().window_fg end
    local wght, opsz = X.icon_weight or 500, math.max(20, math.min(48, box * scale))
    local axes = { FILL = fill and 1 or 0, wght = wght, GRAD = 0, opsz = opsz }
    if type(fill) == "function" then
      axes = function() return { FILL = fill() and 1 or 0, wght = wght, GRAD = 0, opsz = opsz } end
    end
    local shape = { text = name, font_family = theme.icon_font, axes = axes, fit = "canvas",
      width = box * scale, height = box * scale, anchors = { center_in = true } }
    for key, value in pairs(X.icon_shape or {}) do shape[key] = value end
    local field = { fill_color = ink, ui.SdfShape(shape) }
    for key, value in pairs(props) do
      if not TEXT_ONLY[key] then field[key] = value end
    end
    if props.behavior then
      field.behavior = {}
      for key, value in pairs(props.behavior) do
        if key ~= "axes" then field.behavior[key == "color" and "fill_color" or key] = value end
      end
    end
    if not (props.anchors and props.anchors.fill) then
      field.width, field.height = props.width or box, props.height or box
    end
    if field.accessible_name == nil and field.accessible_hidden == nil then field.accessible_hidden = true end
    for key, value in pairs(X.icon_field or {}) do field[key] = value end
    if props.trace ~= nil then
      field.stroke_color, field.stroke_width, field.stroke_trim_end = ink, field.stroke_width or 1, props.trace
    end
    local node = ui.Sdf(field)
    field_icons[node] = true
    return draw.reink_with(node, function(c) node.fill_color = c end)
  end

  --- A symbolic icon by name (`"wifi_off"`), in the icon face; `props.fill`
  --- (a boolean or a binding) fills it in. The skin's `icon_scale` draws the
  --- glyph that much larger in a `size` box, for an icon face whose glyphs
  --- sit inset in their em. A skin whose `icon_mode` is "field" draws it as
  --- a distance field of the glyph's outline instead.
  function draw.icon(name, size, color, props)
    props = props or {}
    if X.icon_mode == "field" then return field_icon(name, size, color, props) end
    props.text = name
    if props.accessible_name == nil and props.accessible_hidden == nil then props.accessible_hidden = true end
    props.font_family = theme.icon_font
    local box, scale = size or 16, X.icon_scale or 1
    props.font_size = box * scale
    if scale ~= 1 then
      if not (props.anchors and props.anchors.fill) then
        props.width = props.width or box
        props.height = props.height or box
      end
      if props.line_height == nil then props.line_height = 1 end
      props.horizontal_alignment = props.horizontal_alignment or "center"
      props.vertical_alignment = props.vertical_alignment or "center"
      if props.width == box and props.translate_x == nil then
        props.translate_x = -0.5 * (scale - 1) * box
      end
      if props.height == box and props.translate_y == nil then
        props.translate_y = -0.5 * (scale - 1) * box
      end
    end
    props.color = color or function() return P().window_fg end
    local fill = props.fill
    props.fill = nil
    local wght, opsz = X.icon_weight or 500, math.max(20, math.min(48, box * scale))
    if type(fill) == "function" then
      props.axes = function()
        return { FILL = fill() and 1 or 0, wght = wght, GRAD = 0, opsz = opsz }
      end
    else
      props.axes = { FILL = fill and 1 or 0, wght = wght, GRAD = 0, opsz = opsz }
    end
    return ui.Text(props)
  end

  --- An app's icon, `size` across: `entry.picture` (a file's path, or an
  --- icon theme's name) where there is one, else `entry.icon` or
  --- `fallback`, a symbolic icon's name. An `icon` no symbolic one could be
  --- called, or that is the `picture` too, is a picture's.
  function draw.app_icon(entry, fallback, size, color, props)
    local picture, icon = entry.picture, entry.icon
    if icon == "" or icon == picture or (icon and not tostring(icon):match("^[%l%d_]+$")) then
      picture, icon = picture or icon, nil
    end
    local path = tostring(picture or "")
    if path:sub(1, 1) ~= "/" then
      local ok, found = pcall(morf.image.icon, path, nil, size * 2)
      path = ok and found or ""
    elseif not morf.fs.exists(path) then
      path = ""
    end
    if path == "" then return draw.icon(icon or fallback, size, color, props) end
    props = props or {}
    props.width, props.height, props.source_width, props.source_height = size, size, size * 2, size * 2
    props.source, props.fill_mode = path, "preserve_aspect_fit"
    return ui.Image(props)
  end

  --- Marks `node`, a label or an icon, as drawn in the default ink, or at
  --- `share` of its alpha (a dim one).
  function draw.inked(node, share) inked[node] = share or 1 return node end

  --- Registers a custom ink setter for non-Text icon nodes.
  function draw.reink_with(node, setter) reinkers[node] = setter return node end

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
      if share then
        local c = share == 1 and color or function() return draw.fade(color(), share) end
        local custom = reinkers[node]
        if custom then custom(c) else node.color = c end
      elseif held[node] then draw.reink(held[node], color) end
    end
  end

  --- Propagates a button ink binding to a child node such as `button_content`.
  --- Returns whether the child takes it; one of its own content keeps its inks.
  function draw.set_content_ink(node, ink_fn)
    if not node then return false end
    content_inks[node] = ink_fn
    local hook = content_ink_hooks[node]
    if hook then hook(ink_fn) return true end
    if not (inked[node] or held[node]) then return false end
    draw.reink({ node }, ink_fn)
    return true
  end

  --- Registers an ink update hook for `node` and returns any active ink binding.
  function draw.content_ink(node, on_change)
    if on_change then content_ink_hooks[node] = on_change end
    return content_inks[node]
  end

  -- Updates registered labels when a skin switch changes theme typography.
  local function follow(node, spec, class)
    if spec.font_family ~= nil and (class == nil or (spec.font_size ~= nil and spec.font_weight ~= nil)) then return end
    labels[node] = { class = class, family = spec.font_family == nil, size = spec.font_size == nil,
      weight = spec.font_weight == nil }
    if labels_hooked then return end
    labels_hooked = true
    local skin, tokens = require("lib.kit.skin"), require("lib.kit.tokens")
    skin.on_switch(function()
      local all = tokens.all() or {}
      local default_family = all.font or (all.type and all.type.body and all.type.body.family)
      for target, info in pairs(labels) do
        local face = info.class and all.type and all.type[info.class]
        local family = face and face.family or default_family
        local ok = pcall(function()
          if info.family and family then target.font_family = family end
          if face and info.size then target.font_size = face.size end
          if face and info.weight then target.font_weight = face.weight end
        end)
        if not ok then labels[target] = nil end
      end
    end)
  end

  --- GtkLabel: `text` and a `ui.Text`'s props; `variant` its classes.
  function S.label(spec)
    local props = {}
    for k, v in pairs(spec) do
      if k ~= "variant" and k ~= "widget" then props[k] = v end
    end
    local first_class
    for _, class in ipairs(TYPE) do
      if press.has(spec, class) then
        first_class = first_class or class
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
    -- A skin's own look for a class (`tokens.extra.label`): `caps`, and the
    -- `role` of its ink when the label sets none.
    local own = first_class and X.label and X.label[first_class]
    if own then
      if own.caps and type(props.text) == "string" then props.text = props.text:upper()
      elseif own.caps and type(props.text) == "function" then
        local text = props.text
        props.text = function() return tostring(text() or ""):upper() end
      end
      if own.role and props.color == nil then props.color = function() return P()[own.role] end tone = "own" end
    end
    local node
    if props.color == nil then node = draw.inked(draw.text(props))
    elseif tone == "dim" then node = draw.inked(draw.text(props), theme.shape.dim_opacity)
    else node = draw.text(props) end
    follow(node, spec, first_class)
    return node
  end
end
