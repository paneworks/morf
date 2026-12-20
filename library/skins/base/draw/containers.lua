-- The default kit's containers: `box` and `frame`, and the state helpers
-- every control's skin is built with -- `draw.quick` and `draw.spring` (its
-- motion), `draw.wash` (the ink at a state layer's alpha), `draw.ring` (the
-- keyboard's focus ring), `draw.get` (a value or a binding's).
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
  local R = theme.radius
  local X = theme.extra or {}
  local press = require("lib.kit.archetypes.press")

  function draw.get(v) if type(v) == "function" then return v() end return v end
  function draw.quick() return { duration = theme.duration.small, easing = theme.ease.standard } end

  --- A spring for a `behavior`; with motion reduced, an instant step.
  --- Critically damped, as libadwaita's are: no overshoot.
  function draw.spring(stiffness, damping)
    if theme.reduced then return { duration = 0 } end
    local k = stiffness or 320
    return ui.spring { stiffness = k, damping = math.max(damping or 26, 2 * math.sqrt(k) * 0.95) }
  end

  --- The ink at the alpha the palette gives a state layer.
  function draw.wash(kind) return function() local p = P() return fade(p.window_fg, p.wash[kind]) end end

  --- The keyboard's ring: 2 px of the focus tone just inside the edge,
  --- built the first time the control is reached (most never are).
  function draw.ring(t, radius)
    return function()
      local props = { anchors = { fill = true }, z = 50, color = "transparent",
        border_width = 2, border_color = function() return P().focus end,
        visible = function() return t.visual_focus end }
      if type(radius) == "table" then
        props.top_left_radius, props.top_right_radius = radius[1], radius[2]
        props.bottom_right_radius, props.bottom_left_radius = radius[3], radius[4]
      else
        props.radius = radius
      end
      return ui.Rect(props)
    end
  end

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
    local rim = ui.Rect {
      anchors = { fill = true, margins = 1 }, z = z,
      radius = inner_radius(r, 1),
      color = "transparent",
      border_width = 1,
      border_color = o.light or function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#ffffff"):alpha(p.dark and (o.dark_alpha or 0.065) or (o.light_alpha or 0.55))
      end,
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
      props.radius = props.radius or R.large
      props.color = props.color or function() return draw.card_fill(P()) end
      props.border_width = function()
        local p = P()
        if p.strong then return 2 end
        if X.halo and X.halo.lines then return 1 end
        return p.dark and 0 or 1
      end
      props.border_color = function()
        local p = P()
        if p.strong then return p.border end
        if X.halo and X.halo.lines then return p.line or p.border end
        return (p.shade or morf.color("#000006")):alpha(0.10)
      end
      -- Lifted off the page by a soft shade, as libadwaita's card is.
      props.shadow_color = props.shadow_color or function()
        local p = P()
        if p.strong or (X.halo and X.halo.lines) then return (p.shade or morf.color("#000006")):alpha(0) end
        return (p.shade or morf.color("#000006")):alpha(p.dark and 0.28 or 0.14)
      end
      props.shadow_blur, props.shadow_offset_y = props.shadow_blur or 6, props.shadow_offset_y or 1
    end,
    view = function(props)
      props.color = props.color or function() return P().view_bg end
      if props.radius == nil then props.radius = R.medium end
      if props.border_width == nil then
        props.border_width = function() return P().strong and 2 or 1 end
        props.border_color = props.border_color or function() return P().border end
      end
      if props.clip == nil then props.clip = true end
    end,
    osd = function(props, children)
      props.radius = props.radius or R.large
      props.color = props.color or function()
        return morf.color("#000000"):alpha(P().strong and 0.9 or 0.7)
      end
      draw.reink(children, function() return morf.color("#ffffff"):alpha(0.9) end)
    end,
  }
  GROUND.boxed_list = GROUND.card

  --- GtkBox.
  function S.box(spec)
    local props, children = {}, {}
    for k, v in pairs(spec) do
      if type(k) == "number" then children[k] = v
      elseif k ~= "variant" and k ~= "widget" and k ~= "orientation" and k ~= "spacing" then props[k] = v end
    end
    local grounded
    for class, ground in pairs(GROUND) do
      if press.has(spec, class) then ground(props, children) grounded = true end
    end
    local toolbar, linked, boxed = press.has(spec, "toolbar"), press.has(spec, "linked"), press.has(spec, "boxed_list")
    local orientation = spec.orientation or ((toolbar and "horizontal") or (boxed and "vertical") or nil)
    if not orientation then
      if not grounded then
        for i, child in ipairs(children) do props[i] = child end
        return draw.holds(ui.Item(props), children)
      end
      -- A card separates its outer shadow/border from an inner clipped rect.
      if press.has(spec, "card") then
        local should_clip = props.clip ~= false
        props.clip = nil
        local bw, bc = props.border_width, props.border_color
        props.border_width, props.border_color = nil, nil
        if should_clip then
          local body = { anchors = { fill = true }, radius = props.radius, color = "transparent", clip = true }
          for i, child in ipairs(children) do body[i] = child end
          props[#props + 1] = ui.Rect(body)
        else
          for i, child in ipairs(children) do props[#props + 1] = child end
        end
        if bw ~= nil then
          props[#props + 1] = ui.Rect { anchors = { fill = true }, z = 40, radius = props.radius, color = "transparent",
            border_width = bw, border_color = bc }
        end
        return ui.Rect(props)
      end
      for i, child in ipairs(children) do props[i] = child end
      return ui.Rect(props)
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
    if not grounded then
      for k, v in pairs(props) do flex[k] = v end
      return draw.holds(ui.Flex(flex), children)
    end
    local inner = ui.Flex(flex)
    -- The box takes what the flex lays out on each axis it was not given.
    if props.anchors ~= nil then inner.anchors = { fill = true }
    else
      if props.width ~= nil then inner.width = props.width
      else props.width = function() return inner.layout_width or 0 end end
      if props.height ~= nil then inner.height = props.height
      else props.height = function() return inner.layout_height or 0 end end
    end
    local is_card = boxed or press.has(spec, "card")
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
    if is_card then
      local should_clip = props.clip ~= false
      props.clip = nil
      if should_clip then
        local body = { anchors = { fill = true }, radius = props.radius, color = "transparent", clip = true }
        for i, n in ipairs(content_nodes) do body[i] = n end
        props[#props + 1] = ui.Rect(body)
      else
        for _, n in ipairs(content_nodes) do props[#props + 1] = n end
      end
    else
      for _, n in ipairs(content_nodes) do props[#props + 1] = n end
    end
    -- A card's outline lies over its rows, whatever ground they paint.
    if props.border_width ~= nil then
      props[#props + 1] = ui.Rect { anchors = { fill = true }, z = 40, radius = props.radius, color = "transparent",
        border_width = props.border_width, border_color = props.border_color }
      props.border_width, props.border_color = nil, nil
    end
    return ui.Rect(props)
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
    local well = ui.Rect { anchors = { fill = true, top_margin = top }, radius = R.large, color = "transparent",
      border_width = function() return P().strong and 2 or 1 end, border_color = function() return P().border end }
    for _, child in ipairs(children) do ui.reparent(child, well) end
    ui.reparent(well, node)
    return draw.holds(node, children)
  end
end
