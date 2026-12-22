-- The pixel skin's text fields: a white box in the strong line, shaded
-- under its top, whose line turns to the accent with the keyboard and to
-- red while what is typed would not be accepted. A title stands in an
-- empty box as its placeholder; a box tall enough keeps it as a caption
-- over the text. An editable label is only its words until it is reached.
local morf = require("morf")
local ui = require("morf.ui")
local room = require("lib.kit.draw.room")

return function(S, theme, draw)
  local P, fade = theme.P, draw.fade
  local px = require("skins.pixel.parts")(theme, draw)
  local rest = S.TextField
  -- The line under a field that says what it wants, a caption's own line, and
  -- the least height a box keeps its title above the text at.
  local FOOT, CAPTION, TALL = 22, 18, 50

  local function sides(v)
    if type(v) == "table" then return v[1] or 0, v[2] or 0, v[3] or 0, v[4] or 0 end
    v = v or 0
    return v, v, v, v
  end
  local function foot(spec) return spec.supporting and FOOT or 0 end
  local function bad(t) return not t.acceptable and not t.empty end
  local function nothing() return ui.Item { visible = false } end

  local function line(t)
    local p = P()
    if bad(t) then return p.bad end
    return t.focused and p.focus or px.line()
  end

  -- The box; `shown()` hides it while false.
  local function box(t, spec, size, shown)
    return draw.surface { anchors = { left = true, right = true, top = true }, size = size or "small",
      height = function() return math.max(0, (t.height or 0) - foot(spec)) end, visible = shown,
      fill = function() return P().field end, border = { color = function() return line(t) end },
      depth = px.foot(true, 0.12) }
  end

  -- `spec.label`: over an empty box's middle as a placeholder, or its
  -- caption at the top once there is text (or always, with `fixed`). Moves
  -- the input under the caption.
  local function title(t, spec, fixed)
    if not spec.label then return nothing() end
    local l, top, r, b = sides(spec.inset)
    local function high() return math.max(0, (t.height or 0) - foot(spec)) end
    local function tall() return fixed or high() >= TALL end
    local function up() return fixed or ((not t.empty or t.focused or spec.tags ~= nil) and tall()) end
    local function dim() local p = P() return bad(t) and p.bad_text or (t.focused and p.accent_text or p.dim_fg) end
    local function width() return math.max(1, (t.width or 0) - l - r) end
    local node = ui.Item { anchors = { left = true, right = true, top = true, left_margin = l, right_margin = r },
      height = high, z = 4,
      draw.text { text = spec.label, width = width, elide = "right", color = dim,
        anchors = { left = true, vertical_center = true }, visible = function() return not up() and t.empty end },
      draw.text { text = spec.label, width = width, elide = "right", color = dim, y = 6, font_size = theme.size.small,
        visible = up } }
    local input = spec.input
    if input then
      morf.effect("pixel.text_field.title." .. tostring(node), function()
        input.anchors = { fill = true, left_margin = l, right_margin = r, bottom_margin = b + foot(spec),
          top_margin = up() and math.max(top, CAPTION + 4) or top }
      end, { owner = node })
    end
    return node
  end

  local function leading(t, spec)
    if not spec.icon then return nothing() end
    return draw.icon(spec.icon, 20, function() return t.focused and P().accent_text or P().dim_fg end,
      { x = 10, y = function() return math.floor(((t.height or 0) - foot(spec) - 20) / 2) end })
  end

  local function supporting(t, spec)
    if not spec.supporting and not spec.max_length then return nothing() end
    local l = sides(spec.inset)
    local function tone() local p = P() return bad(t) and p.bad_text or p.dim_fg end
    local count = spec.max_length and draw.text { font_size = theme.size.small, color = tone,
      anchors = { right = true, bottom = true, right_margin = spec.supporting and 2 or 8, bottom_margin = 2 },
      text = function() return ("%d/%d"):format(t.length or 0, tonumber(draw.get(spec.max_length)) or 0) end }
    return ui.Item { anchors = { left = true, right = true, bottom = true }, height = FOOT, count or ui.Item {},
      spec.supporting and draw.text { text = spec.supporting, x = math.max(2, l - 8), y = 4, elide = "right",
        width = function() return math.max(1, (t.width or 0) - l - 8 - (count and (count.layout_width or 0) + 8 or 0)) end,
        font_size = theme.size.small, color = tone } or ui.Item {} }
  end

  -- The grip at a text view's corner: three blocks on the diagonal.
  local function grip(spec)
    local G = px.GRID
    return ui.Sdf(draw.edged { anchors = { right = true, bottom = true, right_margin = 3 * G,
        bottom_margin = 3 * G + foot(spec) }, width = 5 * G, height = 5 * G, fill_color = function() return P().dim_fg end,
      ui.SdfShape { shape = "box", x = 4 * G, y = 0, width = G, height = G },
      ui.SdfShape { shape = "box", x = 2 * G, y = 2 * G, width = G, height = G },
      ui.SdfShape { shape = "box", x = 4 * G, y = 2 * G, width = G, height = G },
      ui.SdfShape { shape = "box", x = 0, y = 4 * G, width = G, height = G },
      ui.SdfShape { shape = "box", x = 2 * G, y = 4 * G, width = G, height = G },
      ui.SdfShape { shape = "box", x = 4 * G, y = 4 * G, width = G, height = G } })
  end

  local LOOK = {}
  function LOOK.entry(t, spec, node)
    return { background = room(draw, spec, node, box(t, spec), sides(spec.inset)), placeholder = title(t, spec),
      counter = supporting(t, spec), leading = leading(t, spec) }
  end
  LOOK.password_entry, LOOK.search_entry = LOOK.entry, LOOK.entry
  function LOOK.text_view(t, spec)
    local input, inset = spec.input, spec.inset
    if inset == nil or inset == 0 then spec.inset = { 10, 8, 10, 8 } end
    local head = title(t, spec, true)
    if input and not spec.label then
      local l, top, r, b = sides(spec.inset)
      input.anchors = { fill = true, left_margin = l, top_margin = top, right_margin = r, bottom_margin = b + foot(spec) }
    end
    return { background = box(t, spec, "medium"), placeholder = head, counter = supporting(t, spec),
      content = grip(spec) }
  end
  function LOOK.editable_label(t, spec)
    return { background = box(t, spec, "small", function() return t.focused or t.hovered end), placeholder = nothing(),
      trailing = spec.icon and draw.icon(spec.icon, 16, function() return P().dim_fg end,
        { anchors = { right = true, right_margin = 10, vertical_center = true },
          visible = function() return not t.focused end }) or nothing() }
  end
  -- A row of the boxed list it sits in: the list's card is its box, and the
  -- line shows only with the keyboard.
  function LOOK.entry_row(t, spec)
    return {
      background = draw.surface { anchors = { fill = true }, size = "large", plate = false, z = 5,
        border = { color = function()
          return (t.focused or bad(t)) and line(t) or fade(P().ink, 0)
        end } },
      placeholder = title(t, spec), counter = supporting(t, spec),
      trailing = spec.icon and draw.surface { anchors = { right = true, right_margin = 12, vertical_center = true },
        width = 28, height = 28, size = "small", t = t, states = { selected = function() return P().accent_bg end },
        on = { selected = function() return t.focused == true end },
        draw.icon(spec.icon, 16, function() local p = P() return t.focused and p.accent_fg or p.dim_fg end,
          { anchors = { center_in = true } }) } or nothing(),
    }
  end

  --- Every text field, by its widget; what a look leaves is the
  --- archetype's own (a clear or reveal button).
  function S.TextField(t, spec, node, send)
    local look = LOOK[spec.widget]
    local out = look and look(t, spec, node, send) or {}
    out.error = out.error or nothing()
    for _, slot in ipairs { "background", "trailing", "counter" } do
      if out[slot] == nil and rest[slot] then out[slot] = rest[slot](t, spec, node, send) end
    end
    return out
  end
end
