-- The pixel skin's icons (skins.pixel.icons): each drawn on its own 24 px
-- grid, or a whole multiple of it, as a field with no antialiasing, so its
-- strokes are always whole cells. A name with none is the Material Symbols
-- Sharp glyph drawn as a field (the base skin's `icon_mode = "field"`).
local ui = require("morf.ui")
local PATHS = require("skins.pixel.icons.paths")
local NAMES = require("skins.pixel.icons.names")

local GRID = 24

local PLACE = { "id", "x", "y", "anchors", "visible", "opacity", "scale", "z", "translate_x", "translate_y",
  "rotation", "transform_origin_x", "transform_origin_y", "accessible_name", "accessible_hidden" }

local docs = {}
-- The SVG document of the icon drawn for `name`, or nil.
local function drawing(name)
  local key = NAMES[name] or name
  local d = key and PATHS[key]
  if not d then return nil end
  docs[key] = docs[key] or ("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'>"
    .. "<path fill-rule='evenodd' d='%s'/></svg>"):format(d)
  return docs[key]
end

return function(_, theme, draw)
  local P, glyph, ink_icon = theme.P, draw.icon, draw.ink_icon
  local field_props = (theme.extra or {}).icon_field or {}
  local inks = setmetatable({}, { __mode = "k" })

  function draw.ink_icon(node, color)
    local set = inks[node]
    if set then return set(color) end
    return ink_icon(node, color)
  end

  --- An icon by name in a box `size` wide: 24 px across for any size up to
  --- 38, then twice that, and on; `name` may be a binding.
  function draw.icon(name, size, color, props)
    size = size or 16
    props = props or {}
    local dynamic = type(name) == "function"
    if not dynamic and not drawing(name) then return glyph(name, size, color, props) end
    local ink = color or function() return P().window_fg end
    local px = GRID * math.max(1, math.floor(size / GRID + 0.4))
    local source = dynamic and function() return drawing(name()) or "" end or drawing(name)
    local field = { fill_color = ink, anchors = { center_in = true }, width = px, height = px,
      ui.SdfShape { source = source, fit = "canvas", anchors = { fill = true } } }
    for key, value in pairs(field_props) do field[key] = value end
    if props.behavior and props.behavior.color then field.behavior = { fill_color = props.behavior.color } end
    local box = { width = props.width or size, height = props.height or size }
    for _, key in ipairs(PLACE) do box[key] = props[key] end
    if box.accessible_name == nil and box.accessible_hidden == nil then box.accessible_hidden = true end
    if props.behavior then
      local rest = {}
      for key, value in pairs(props.behavior) do
        if key ~= "axes" and key ~= "color" then rest[key] = value end
      end
      if next(rest) ~= nil then box.behavior = rest end
    end
    local sdf, face = nil, nil
    if dynamic then
      field.visible = function() return drawing(name()) ~= nil end
      face = glyph(name, size, ink, { anchors = { center_in = true },
        visible = function() return drawing(name()) == nil end })
    end
    sdf = ui.Sdf(field)
    box[1], box[2] = sdf, face
    local node = ui.Item(box)
    local function set(c)
      sdf.fill_color = c
      if face then ink_icon(face, c) end
    end
    inks[node] = set
    return draw.reink_with(node, set)
  end
end
