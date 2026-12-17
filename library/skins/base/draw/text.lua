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
      return { FILL = on and 1 or 0, wght = X.icon_weight or 500, GRAD = 0, opsz = math.max(20, math.min(48, size or 16)) }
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
