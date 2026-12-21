-- The default kit's containers: `box` and `frame`, and the state helpers
-- every control's skin is built with -- `draw.quick`, `draw.spring` and
-- `draw.timing` (its motion), `draw.wash` (the ink at a state layer's alpha), `draw.ring` (the
-- keyboard's focus ring), `draw.get` (a value or a binding's), `draw.none` (a slot that draws
-- nothing).
--
-- A box is GtkBox: children packed along `orientation` ("horizontal",
-- "vertical"; left out, placed by their own `x`, `y` and anchors) with
-- `spacing` between, and its variants libadwaita's classes -- `card` (the
-- card ground, 12 px corners, a hairline in light), `view` (the view's
-- ground), `osd` (dark and translucent, the labels and icons in it light),
-- `toolbar` (6 px around and between), `linked` (no room between),
-- `boxed_list` (a card whose children are rows with hairlines between).
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local SH = theme.shape or {}
  local press = require("lib.kit.archetypes.press")

  function draw.get(v) if type(v) == "function" then return v() end return v end
  function draw.quick() return { duration = theme.duration.small, easing = theme.ease.standard } end

  --- A spring for a `behavior`; with motion reduced, an instant step.
  --- Critically damped, as libadwaita's are: no overshoot.
  function draw.spring(stiffness, damping)
    if theme.reduced then return { duration = 0 } end
    local k = stiffness or 320
    return require("lib.kit.motion").spring { stiffness = k, damping = math.max(damping or 26, 2 * math.sqrt(k) * 0.95) }
  end

  local fallback = {}
  --- The tokens' motion `name` as a behaviour takes it: a spring, or a
  --- tween `{ duration, easing }` (no length, its curve kept, with motion
  --- reduced). A skin whose tokens lack it moves by base's.
  function draw.timing(name)
    local m = theme.motion[name]
    if m == nil then
      local key = theme.reduced and "reduced" or "full"
      fallback[key] = fallback[key] or require("skins.base.tokens").motion(theme.reduced)
      m = fallback[key][name]
      if m.kind == "spring" then m = require("lib.kit.motion").styled(m) end
    end
    if m.kind == "spring" then return ui.spring { mass = m.mass, stiffness = m.stiffness, damping = m.damping } end
    return { duration = m.duration or 0, easing = m.easing }
  end

  --- The ink at the alpha the palette gives a state layer.
  function draw.wash(kind) return function() local p = P() return fade(p.window_fg, p.wash[kind]) end end

  --- The keyboard's ring: the focus tone just inside the edge, as wide as
  --- the tokens' `focus_ring_width`, cut as size class `size` at `radius`,
  --- built the first time the control is reached (most never are).
  function draw.ring(t, radius, size)
    return function()
      return draw.surface { anchors = { fill = true }, z = 50, size = size, radius = radius,
        border = { width = (theme.shape or {}).focus_ring_width or 2, color = function() return P().focus end },
        visible = function() return t.visual_focus end }
    end
  end

  local none = setmetatable({}, { __mode = "k" })
  --- `node` marked as drawing nothing: a slot a composite fills itself.
  --- The skin checker takes a drawing whose slots are all so as empty;
  --- `draw.is_none(node)` reads the mark.
  function draw.none(node) none[node] = true return node end
  function draw.is_none(node) return none[node] == true end

  function draw.card_fill(p)
    return p.card_bg
  end

  local function inner_radius(r, inset)
    inset = inset or 1
    if type(r) == "function" then return function() return math.max(0, (r() or 0) - inset) end end
    return math.max(0, (r or 0) - inset)
  end

  -- Dual-line optical bevel on a raised surface: a subtle inner light rim
  -- (inset 1px inside the outer dark border) plus an optional crisp top
  -- catch-light line for macOS-like micro-depth.
  function draw.bevel(node, o)
    o = o or {}
    local r = o.radius or 0
    local z = o.z or 2
    local rim = draw.surface {
      anchors = { fill = true, margins = 1 }, z = z, size = "small", radius = inner_radius(r, 1),
      border = { width = 1, color = o.light or function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#ffffff"):alpha(p.dark and (o.dark_alpha or 0.065) or (o.light_alpha or 0.55))
      end },
    }
    ui.reparent(rim, node)
    if o.top ~= false then
      local inset = type(r) == "number" and math.max(1, math.min(r, 14)) or 2
      local catch = ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = inset, right_margin = inset, top_margin = 1 },
        z = z + 1, height = 1,
        color = o.top_color or function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return morf.color("#ffffff"):alpha(p.dark and (o.top_alpha or 0.09) or (o.top_light_alpha or 0.72))
        end,
      }
      ui.reparent(catch, node)
    end
    return rim
  end

  -- Inverted micro-depth bevel for recessed troughs (tracks, off switches,
  -- trays): faint dark top edge and subtle light bottom catch-light.
  function draw.recess(node, o)
    o = o or {}
    local r = o.radius or 0
    local z = o.z or 2
    local inset = type(r) == "number" and math.max(1, math.min(r, 12)) or 2
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, top = true, left_margin = inset, right_margin = inset, top_margin = 0 },
      z = z, height = 1,
      color = o.top or function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and (o.dark_alpha or 0.34) or (o.light_alpha or 0.14))
      end,
    }, node)
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, bottom = true, left_margin = inset, right_margin = inset, bottom_margin = 0 },
      z = z, height = 1,
      color = o.bottom or function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#ffffff"):alpha(p.dark and (o.bottom_alpha or 0.06) or (o.bottom_light_alpha or 0.45))
      end,
    }, node)
  end

  local GROUND = {
    card = function(props)
      props.color = props.color or function() return draw.card_fill(P()) end
      props.border_width = function()
        local p = P()
        if p.strong then return 2 end
        if SH.lift == "outline" then return 1 end
        return p.dark and 0 or 1
      end
      props.border_color = function()
        local p = P()
        if p.strong then return p.border end
        if SH.lift == "outline" then return p.line or p.border end
        return (p.shade or morf.color("#000006")):alpha(0.10)
      end
      -- Lifted off the page by a soft shade, as libadwaita's card is.
      props.shadow_color = props.shadow_color or function()
        local p = P()
        if p.strong or SH.lift == "outline" then return (p.shade or morf.color("#000006")):alpha(0) end
        return (p.shade or morf.color("#000006")):alpha(p.dark and 0.28 or 0.14)
      end
      props.shadow_blur, props.shadow_offset_y = props.shadow_blur or 6, props.shadow_offset_y or 1
    end,
    view = function(props)
      props.color = props.color or function() return P().view_bg end
      if props.border_width == nil then
        props.border_width = function() return P().strong and 2 or 1 end
        props.border_color = props.border_color or function() return P().border end
      end
      if props.clip == nil then props.clip = true end
    end,
    osd = function(props, children)
      props.color = props.color or function()
        return morf.color("#000000"):alpha(P().strong and 0.9 or 0.7)
      end
      draw.reink(children, function() return morf.color("#ffffff"):alpha(0.9) end)
    end,
  }
  GROUND.boxed_list = GROUND.card
  local SIZE = { card = "large", boxed_list = "large", view = "medium", osd = "large" }

  -- The keys of a grounded box's props its surfaces draw.
  local LOOK = { "radius", "color", "border_width", "border_color", "shadow_color", "shadow_blur",
    "shadow_offset_x", "shadow_offset_y", "shadow_spread", "clip" }

  -- A grounded box: an Item holding its ground (a surface), `content`
  -- clipped to the ground's corners when `clip`, and its outline in the
  -- ground or, when `over`, in a surface over the content.
  local function grounded(props, size, content, clip, over)
    local look = {}
    for _, k in ipairs(LOOK) do look[k] = props[k] props[k] = nil end
    if look.clip ~= nil then clip = look.clip end
    local border = look.border_width ~= nil and { width = look.border_width, color = look.border_color } or nil
    local box = ui.Item(props)
    local ground = { anchors = { fill = true }, size = size, radius = look.radius, fill = look.color,
      border = not over and border or nil, control = box }
    if look.shadow_color then
      ground.shadow = { color = look.shadow_color, blur = look.shadow_blur, spread = look.shadow_spread,
        offset_x = look.shadow_offset_x, offset_y = look.shadow_offset_y }
    end
    ui.reparent(draw.surface(ground), box)
    if clip then
      local r = look.radius
      if r == nil then r = draw.corner(size).radius end
      local body = { anchors = { fill = true }, radius = r, color = "transparent", clip = true }
      for i, n in ipairs(content) do body[i] = n end
      ui.reparent(ui.Rect(body), box)
    else
      for _, n in ipairs(content) do ui.reparent(n, box) end
    end
    if over and border then
      ui.reparent(draw.surface { anchors = { fill = true }, z = 40, size = size, radius = look.radius,
        border = border }, box)
    end
    return box
  end

  -- The flex `inner` filling a box of `props`, which takes what the flex
  -- lays out on each axis it was not given.
  local function fitted(props, inner)
    if props.anchors ~= nil then inner.anchors = { fill = true }
    else
      if props.width ~= nil then inner.width = props.width
      else props.width = function() return inner.layout_width or 0 end end
      if props.height ~= nil then inner.height = props.height
      else props.height = function() return inner.layout_height or 0 end end
    end
    return inner
  end

  --- GtkBox.
  function S.box(spec)
    local props, children = {}, {}
    for k, v in pairs(spec) do
      if type(k) == "number" then children[k] = v
      elseif k ~= "variant" and k ~= "widget" and k ~= "orientation" and k ~= "spacing" then props[k] = v end
    end
    local size
    for class, ground in pairs(GROUND) do
      if press.has(spec, class) then ground(props, children) size = size or SIZE[class] end
    end
    local toolbar, linked, boxed = press.has(spec, "toolbar"), press.has(spec, "linked"), press.has(spec, "boxed_list")
    local orientation = spec.orientation or ((toolbar and "horizontal") or (boxed and "vertical") or nil)
    local card = press.has(spec, "card")
    if not orientation then
      if not size then
        for i, child in ipairs(children) do props[i] = child end
        return draw.holds(ui.Item(props), children)
      end
      return grounded(props, size, children, card, card)
    end
    local flex = { direction = orientation == "vertical" and "column" or "row",
      gap = (linked or boxed) and 0 or (spec.spacing or (toolbar and 6 or 0)),
      padding = toolbar and 6 or nil, align = spec.align or (orientation == "vertical" and "stretch" or "center"),
      justify = spec.justify }
    for i, child in ipairs(children) do
      if boxed and i > 1 then
        flex[#flex + 1] = ui.Rect { height = 1, color = function() return P().border end }
      end
      flex[#flex + 1] = child
    end
    if linked and not size then
      -- Linked children's own surfaces join one region, met by the seam.
      local region = draw.region { anchors = { fill = true } }
      props[1], props[2] = region.node, fitted(props, ui.Flex(flex))
      for _, child in ipairs(children) do region.adopt(child) end
      return draw.holds(ui.Item(props), children)
    end
    if not size then
      for k, v in pairs(props) do flex[k] = v end
      return draw.holds(ui.Flex(flex), children)
    end
    local inner = fitted(props, ui.Flex(flex))
    local is_card = boxed or card
    -- A boxed list's rows that can be activated share one liquid hover
    -- under them, which runs from row to row with the pointer.
    local rows = {}
    for _, child in ipairs(boxed and children or {}) do
      local set = press.listed[child]
      if set then set(true) rows[#rows + 1] = child end
    end
    local content_nodes = {}
    if #rows > 0 then
      content_nodes[#content_nodes + 1] = draw.motion.hover { radius = 0,
        color = function() local p = P() return fade(p.window_fg, p.wash.hover) end,
        at = function()
          for i, row in ipairs(rows) do
            if row.contains_pointer and row.enabled ~= false then
              return { row.layout_x or 0, row.layout_y or 0, row.layout_width or 0, row.layout_height or 0 }, i
            end
          end
        end }
    end
    content_nodes[#content_nodes + 1] = inner
    -- A card's outline lies over its rows, whatever ground they paint.
    return grounded(props, size, content_nodes, is_card or props.clip == true, true)
  end

  --- GtkFrame: a hairline round its child, with `label` above it.
  function S.frame(spec)
    local props, children = {}, {}
    for k, v in pairs(spec) do
      if type(k) == "number" then children[k] = v
      elseif k ~= "variant" and k ~= "widget" and k ~= "label" then props[k] = v end
    end
    local top = spec.label and 22 or 0
    local node = ui.Item(props)
    if spec.label then
      ui.reparent(draw.text { x = 2, y = 0, height = 20, text = spec.label, font_size = theme.size.small,
        font_weight = 700, color = function() return P().dim_fg end }, node)
    end
    local well = ui.Item { anchors = { fill = true, top_margin = top },
      draw.surface { anchors = { fill = true }, size = "large",
        border = { width = function() return P().strong and 2 or 1 end } } }
    for _, child in ipairs(children) do ui.reparent(child, well) end
    ui.reparent(well, node)
    return draw.holds(node, children)
  end
end
