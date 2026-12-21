-- The default kit's TextField skin, in the Adwaita manner: soft grey wells
-- with 6 px corners, a 2 px accent ring that settles in on focus (the error
-- tone while what is typed would not be accepted), and a title that floats
-- up and shrinks once there is something to show -- as an entry row's
-- does. A password entry adds its lock, a search entry a round well and a
-- magnifier, a text view the page-white well, an editable label only its
-- words until it is reached. The input itself is the configuration's;
-- what it accepts, the archetype's.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local X = theme.extra or {}
  local get, quick = draw.get, draw.quick

  local function sides(v)
    if type(v) == "table" then return v[1] or 0, v[2] or 0, v[3] or 0, v[4] or 0 end
    v = v or 0
    return v, v, v, v
  end
  -- The line under a field that says what it wants (`supporting`).
  local FOOT = 22
  local function foot(spec) return spec.supporting and FOOT or 0 end
  local function bad(t) return not t.acceptable and not t.empty end

  -- --------------------------------------------------------- pieces --

  --- The well: `size` (a size class, small by default), `radius` (a number
  --- or a binding), `color`, `edge` (a border binding, none by default).
  --- Without a `color` it lightens under the pointer unless focused.
  local function well(t, spec, o)
    o = o or {}
    local function tone(hovered)
      local p = P()
      if bad(t) then return fade(p.error_bg, 0.1) end
      return fade(p.window_fg, hovered and (p.dark and 0.11 or 0.1) or (p.dark and 0.08 or 0.07))
    end
    return draw.surface { anchors = { left = true, right = true, top = true }, size = o.size, radius = o.radius,
      height = function() return math.max(0, (t.height or 0) - foot(spec)) end,
      fill = o.color or function() return tone(false) end, fill_motion = quick(), t = t,
      states = not o.color and { hover = function() return tone(true) end } or nil,
      on = { hover = function() return t.hovered == true and not t.focused end },
      border = { width = o.edge and function() return P().strong and 2 or 1 end or function() return P().strong and 1 or 0 end,
        color = o.edge } }
  end

  --- Where the caret is across the field, near enough: its share of the
  --- text along what the text spans.
  local function caret_x(spec)
    local input = spec.input
    if not input then return 12 end
    local text = input.text or ""
    local share = #text > 0 and math.min(1, (input.cursor_position or #text) / #text) or 0
    return (input.layout_x or 0) + (input.content_width or 0) * share - (input.scroll_x or 0)
  end

  --- The focus ring: 2 px of the accent (the error tone while it would not
  --- be accepted), one field of the well's outline cut by a disc that
  --- swells from the caret as focus arrives, so the accent runs round the
  --- edge both ways from where the click landed, and drains back to it.
  local function ring(t, spec, radius, size)
    radius = radius or draw.corner(size).radius
    local function H() return math.max(0, (t.height or 0) - foot(spec)) end
    local holder = ui.Item { anchors = { left = true, right = true, top = true }, z = 6, height = H, visible = false }
    local built = false
    morf.effect("kit.default.text_field.ring." .. tostring(holder), function()
      if built or not (t.focused or bad(t)) then return end
      built = true
      holder.visible = true
      require("lib.kit.props").untracked(function()
        local disc = ui.SdfShape { shape = "circle", operation = "smooth_intersect", width = 0, height = 0 }
        local node = ui.Sdf(draw.edged { anchors = { fill = true }, blend = 6,
          fill_color = function()
            local p = P()
            if bad(t) then return p.error_bg end
            return p.strong and p.accent_bg or p.focus
          end,
          opacity = function() return (t.focused or bad(t)) and 1 or 0 end,
          behavior = { opacity = draw.timing("fade"), fill_color = quick() },
          draw.box({ anchors = { fill = true } }, size, radius),
          draw.box({ operation = "subtract", anchors = { fill = true, margins = 2 } }, size,
            function() return math.max(0, get(radius) - 2) end),
          disc })
        draw.motion.focus(node, disc, { on = function() return t.focused or bad(t) end,
          x = function() return caret_x(spec) end, size = function() return t.width or 0, H() end })
        ui.reparent(node, holder)
      end)
    end, { owner = holder })
    return holder
  end

  --- The title (`spec.label`): at the middle of the well while the field
  --- is empty and idle, floated to its top and shrunk once it is focused or
  --- holds text -- a move and a scale of one drawing.
  local function title(t, spec, always_up)
    if not spec.label then return nil end
    local l, top, r, b = sides(spec.inset)
    local size = theme.size.normal
    local node
    -- The title's height as its face sets it.
    local function th() local h = node and node.layout_height or 0 return h > 0 and h or math.ceil(size * 1.3) end
    local function box() return math.max(0, (t.height or 0) - foot(spec)) end
    local function rest() return math.floor((box() - th()) / 2) end
    local function up() return always_up or t.focused or not t.empty or (spec.tags ~= nil) end
    node = draw.text { text = spec.label, x = l, font_size = size,
      width = function() return math.max(1e-3, t.width - l - r) end, elide = "right",
      transform_origin_x = 0, transform_origin_y = 0, z = 4,
      y = rest,
      color = function()
        local p = P()
        if bad(t) then return p.error end
        if t.focused then return p.accent end
        return p.dim_fg
      end,
      behavior = { color = quick() } }
    local was_up, running
    morf.effect("kit.default.text_field.title." .. tostring(node), function()
      local h = box()
      local floated = up()
      local ty = floated and (5 - rest()) or 0
      local sc = floated and 0.78 or 1
      if h <= 0 or was_up == nil or was_up == floated or theme.reduced then
        if running then running:stop() running = nil end
        node.translate_y, node.scale = ty, sc
      else
        if running then running:stop() end
        local ms = theme.duration.small or 150
        running = morf.animation.play {
          { parallel = {
            { node = node, property = "translate_y", to = ty, duration = ms, easing = theme.ease.standard },
            { node = node, property = "scale", to = sc, duration = ms, easing = theme.ease.standard },
          } },
          on_finished = function() running = nil end,
        }
      end
      if h > 0 then was_up = floated end
    end, { owner = node })
    -- The input's text under the floated title: centred in what is left
    -- below it, or at its top where a line does not fit there.
    local input = spec.input
    if input and not always_up then
      morf.effect("kit.default.text_field.clear." .. tostring(node), function()
        local under = math.ceil(5 + th() * 0.78) + 1
        input.anchors = { fill = true, left_margin = l, top_margin = math.max(top, under), right_margin = r,
          bottom_margin = b + foot(spec) }
        local fits = (input.content_height or 0) <= box() - under - b
        input.vertical_alignment = fits and "center" or "top"
      end, { owner = node })
    end
    return node
  end

  --- The least width a field takes: its insets round its placeholder (or
  --- its title), the words counted up to 160 px; measured under `ground`,
  --- a slot, so a new look measures again.
  local given_layout = setmetatable({}, { __mode = "k" })
  local function room(spec, node, ground)
    local input = spec.input
    if not (node and input and ground) then return ground end
    local words = input.placeholder
    if words == nil or words == "" then words = spec.label end
    if words == nil or words == "" then return ground end
    local l, _, r = sides(spec.inset)
    local probe = draw.text { text = words, font_size = input.font_size, font_family = input.font_family,
      visible = false, accessible_hidden = true }
    ui.reparent(probe, ground)
    if given_layout[node] == nil then given_layout[node] = type(node.layout) == "table" and node.layout or {} end
    local given = given_layout[node]
    morf.effect("kit.default.text_field.room." .. tostring(probe), function()
      local layout = {}
      for k, v in pairs(given) do layout[k] = v end
      local words_w = math.min(160, math.ceil(probe.layout_width or 0))
      layout.minimum_width = math.max(given.minimum_width or 0, l + r + words_w + 6)
      node.layout = layout
    end, { owner = probe })
    return ground
  end

  --- A glyph at the start, centred on the well (or on its text line).
  local function leading(t, spec, color, y)
    if not spec.icon then return nil end
    return draw.icon(spec.icon, 18, color or function()
        local p = P()
        if bad(t) then return p.error end
        return t.focused and p.accent or p.dim_fg
      end,
      { x = 15, y = y or function() return math.floor(((t.height or 0) - foot(spec) - 18) / 2) end,
        behavior = { color = quick() } })
  end

  --- The supporting line under the well, the error tone while it would not
  --- be accepted; the count against `max_length` at its end.
  local function supporting(t, spec)
    if not spec.supporting and not spec.max_length then return nil end
    local l = sides(spec.inset)
    local function tone() local p = P() return bad(t) and p.error or p.dim_fg end
    local node = ui.Item { anchors = { left = true, right = true, bottom = true }, height = FOOT }
    local counter
    if spec.max_length then
      -- (Clear of a corner grip when there is no line of its own.)
      counter=draw.text { anchors = { right = true, bottom = true, right_margin = spec.supporting and 6 or 22,
        bottom_margin = spec.supporting and 0 or 2 }, height = 18,
        font_size = theme.size.small, color = tone,
        text = function() return ("%d / %d"):format(t.length or 0, tonumber(get(spec.max_length)) or 0) end }
      ui.reparent(counter,node)
    end
    if spec.supporting then
      ui.reparent(draw.text {text=spec.supporting,x=l,anchors={bottom=true},height=18,
        width=function() return math.max(1e-3,t.width-l-6-(counter and (counter.layout_width or 0)+8 or 0)) end,
        elide="right",font_size=theme.size.small,color=tone,behavior={color=quick()}},node)
    end
    return node
  end

  -- -------------------------------------------------------------- looks --


  local LOOK = {}

  --- GtkEntry: the well, its title, the ring.
  function LOOK.entry(t, spec, node)
    return { background = room(spec, node, well(t, spec)), placeholder = title(t, spec), error = ring(t, spec),
      counter = supporting(t, spec) }
  end

  --- GtkPasswordEntry: a lock before it (the reveal is the archetype skin's).
  function LOOK.password_entry(t, spec, node)
    local s = LOOK.entry(t, spec, node)
    s.leading = leading(t, spec)
    return s
  end

  --- GtkSearchEntry: a round-ended well and a magnifier.
  function LOOK.search_entry(t, spec, node)
    local pill = X.halo and X.halo.round
    local r = pill and function() return math.max(0, (t.height or 0) - foot(spec)) / 2 end or nil
    local size = pill and "full" or "small"
    return { background = room(spec, node, well(t, spec, { radius = r, size = size })), placeholder = title(t, spec),
      error = ring(t, spec, r, size), leading = leading(t, spec) }
  end

  --- GtkTextView: the view's white page in a hairline, the
  --- title fixed above the text, a count and a grip in the corner.
  function LOOK.text_view(t, spec)
    local s = { error = ring(t, spec, nil, "medium"), placeholder = title(t, spec, true), counter = supporting(t, spec) }
    s.background = well(t, spec, { size = "medium", color = function() return P().view_bg end,
      edge = function() local p = P() return p.strong and p.border or fade(p.shade, p.dark and 1 or 0.9) end })
    s.content = ui.Path { anchors = { right = true, bottom = true, right_margin = 4, bottom_margin = FOOT + 4 },
      width = 10, height = 10, view_box = { 0, 0, 10, 10 }, d = "M9 2 L2 9 M9 6 L6 9", fill_color = "transparent",
      stroke_width = 1.2, stroke_cap = "round", stroke_color = function() return P().dim_fg end }
    if not spec.supporting then
      -- (A count needs the line under it.)
      s.content.anchors = { right = true, bottom = true, right_margin = 4, bottom_margin = 4 }
    end
    return s
  end

  --- GtkEditableLabel: only the words until it is hovered or focused, then
  --- the page-white well and the ring; a pencil after it while idle.
  function LOOK.editable_label(t, spec)
    return {
      background = well(t, spec, { color = function()
        local p = P()
        if t.focused then return p.view_bg end
        return fade(p.window_fg, t.hovered and p.wash.hover or 0)
      end }),
      error = ring(t, spec),
      trailing = spec.icon and draw.icon(spec.icon, 16, function() return P().dim_fg end,
        { anchors = { right = true, right_margin = 10, vertical_center = true },
          opacity = function() return t.focused and 0 or (t.hovered and 1 or 0.6) end,
          behavior = { opacity = quick() } }) or nil,
      placeholder = ui.Item {},
    }
  end

  --- AdwEntryRow's field: a row of the boxed list it sits in (the list's
  --- card and hairlines are its ground), its title floating, the apply mark
  --- after it that lights once focused.
  function LOOK.entry_row(t, spec)
    return {
      background = ui.Rect { anchors = { fill = true }, color = "transparent" },
      placeholder = title(t, spec), error = ring(t, spec),
      trailing = spec.icon and ui.Item { anchors = { right = true, right_margin = 12, vertical_center = true },
        width = 30, height = 30,
        draw.surface { anchors = { fill = true }, size = "full", t = t,
          states = { selected = function() return P().accent_bg end },
          on = { selected = function() return t.focused == true end } },
        draw.icon(spec.icon, 18, function() local p = P() return t.focused and p.accent_fg or p.dim_fg end,
          { anchors = { center_in = true } }) } or nil,
      counter = supporting(t, spec),
    }
  end


  for widget, look in pairs(LOOK) do S[widget] = look end

  --- Any text field: the grey well when `well` is asked, a 2 px accent ring
  --- on focus (the error tone while what is typed would not be accepted), a
  --- clear or reveal button, and a counter.
  S.TextField = {
    error = function(t)
      return draw.surface { anchors = { fill = true }, size = "small",
        border = { width = 2, color = function()
          local p = P()
          if bad(t) then return p.error_bg end
          return p.strong and p.accent_bg or p.focus
        end },
        opacity = function() return (t.focused or bad(t)) and 1 or 0 end,
        behavior = { opacity = quick() } }
    end,
    background = function(t, spec)
      if not spec.well then return nil end
      return draw.surface { anchors = { fill = true }, size = "small",
        fill = function()
          local p = P()
          return bad(t) and fade(p.error_bg, 0.12) or fade(p.window_fg, p.dark and 0.08 or 0.07)
        end,
        border = { width = function() return P().strong and 1 or 0 end } }
    end,
    trailing = function(t, spec, _, send)
      if not (spec.clear or spec.reveal) then return nil end
      local reveal = spec.reveal and spec.echo == "password"
      return require("lib.kit.archetypes.press").make("button", { width = 26, height = 26,
        variant = "flat circular", anchors = { right = true, right_margin = 5, vertical_center = true },
        icon = function()
          if not reveal then return "close" end
          return t.revealed and "visibility_off" or "visibility"
        end,
        accessible_name = reveal and "Show the password" or "Clear",
        visible = function() return reveal or not t.empty end,
        on_clicked = function() send(reveal and "reveal" or "clear") end })
    end,
    counter = function(t, spec)
      if not spec.max_length then return nil end
      return draw.text { anchors = { right = true, bottom = true, right_margin = 6, bottom_margin = 3 },
        font_size = theme.size.small - 2,
        color = function() local p = P() return bad(t) and p.error or p.dim_fg end,
        text = function() return ("%d/%d"):format(t.length or 0, tonumber(get(spec.max_length)) or 0) end }
    end,
  }
end
