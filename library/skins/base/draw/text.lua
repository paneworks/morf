-- The default kit's type: the `label` display widget, and the two helpers
-- every other file writes with -- `draw.text` (a `ui.Text` in the kit's face
-- and ink) and `draw.icon` (a symbolic icon by name, in the icon face).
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
    return ui.Text(props)
  end

  --- A symbolic icon by name (`"wifi_off"`), in the icon face; `props.fill`
  --- (a boolean or a binding) fills it in. The skin's `icon_scale` draws the
  --- glyph that much larger in a `size` box, for an icon face whose glyphs
  --- sit inset in their em.
  function draw.icon(name, size, color, props)
    props = props or {}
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
    props.axes = function()
      local on = fill
      if type(fill) == "function" then on = fill() end
      return { FILL = on and 1 or 0, wght = X.icon_weight or 500, GRAD = 0, opsz = math.max(20, math.min(48, box * scale)) }
    end
    return ui.Text(props)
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

  -- A label is no control a switch rebuilds: on each skin switched to
  -- after it was built, it takes that skin's face for its class.
  local function follow(node, spec, class)
    local skin, tokens = require("lib.kit.skin"), require("lib.kit.tokens")
    local first = true
    require("morf").effect("kit.label.face." .. tostring(node), function()
      skin.current()
      if first then first = false return end
      local all = tokens.all() or {}
      local face = class and all.type and all.type[class]
      local family = face and face.family or all.font or (all.type and all.type.body and all.type.body.family)
      if spec.font_family == nil and family then node.font_family = family end
      if face and spec.font_size == nil then node.font_size = face.size end
      if face and spec.font_weight == nil then node.font_weight = face.weight end
    end, { owner = node })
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
