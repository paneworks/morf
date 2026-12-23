-- The material skin's text fields, M3's filled ones after halo's: a well in
-- the surface's top tone, round at the top, with a hairline along its
-- foot and a state layer under the pointer; focused, a 2 px bar of the
-- primary (the error tone while what is typed would not be accepted)
-- grows out of the caret along the foot, an error mark at its end. Its title
-- floats to the top of the well once focused or holding text (a search
-- entry's fades instead). A search entry is a pill
-- that rings on focus, a text view an outlined page with its title at the
-- top, an editable label only its words until it is reached, an entry
-- row only the bar under the row. Each is a slot of the TextField
-- drawing, chosen by the widget.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local R = theme.radius
  local spatial, effects = theme.motion.spring, theme.motion.effects or theme.motion.spring
  local FOOT, RISE = 22, 6
  for _, widget in ipairs { "entry", "password_entry", "search_entry", "text_view", "editable_label", "entry_row" } do
    S[widget] = nil
  end
  local T = S.TextField
  local real
  -- The base skin's own TextField slots, read when first asked for.
  local function base(slot)
    if not real then
      real = {}
      require("skins.base.draw.text_field")(real, theme, draw)
    end
    return real.TextField[slot]
  end

  local function sides(v)
    if type(v) == "table" then return v[1] or 0, v[2] or 0, v[3] or 0, v[4] or 0 end
    v = v or 0
    return v, v, v, v
  end
  local function foot(spec) return spec.supporting and FOOT or 0 end
  local function bad(t) return not t.acceptable and not t.empty end
  local function well_h(t, spec) return function() return math.max(0, (t.height or 0) - foot(spec)) end end
  local function lit(t) local p = P() if bad(t) then return p.bad_text or p.bad end return p.accent_text end
  local function caret_x(spec)
    local input = spec.input
    if not input then return 12 end
    local text = input.text or ""
    local share = #text > 0 and math.min(1, (input.cursor_position or #text) / #text) or 0
    return (input.layout_x or 0) + (input.content_width or 0) * share - (input.scroll_x or 0)
  end
  local function kind(spec) return spec.widget or "entry" end

  -- ------------------------------------------------------------ wells --

  local function hover(t) return function() return fade(P().ink, 0.08) end end
  local function hovering(t) return function() return t.hovered == true and not t.focused end end

  --- The filled well: round at the top, a hairline along its foot;
  --- `opacity`, a binding, fades it.
  local function filled(t, spec, opacity)
    return draw.surface { anchors = { left = true, right = true, top = true }, height = well_h(t, spec),
      size = "small", radius = { R.small, R.small, 3, 3 }, t = t, motion = effects, fill_motion = effects,
      fill = function() local p = P() return bad(t) and fade(p.bad, 0.12) or p.field end,
      states = { hover = hover(t) }, on = { hover = hovering(t) },
      border = { width = function() return P().strong and 1 or 0 end },
      opacity = opacity, behavior = opacity and { opacity = effects } or nil,
      draw.surface { anchors = { left = true, right = true, bottom = true }, height = 1, size = "none",
        fill = function() return P().ink_dim end } }
  end

  local WELL = {}
  WELL.entry, WELL.password_entry = filled, filled
  function WELL.search_entry(t, spec)
    return draw.surface { anchors = { left = true, right = true, top = true }, height = well_h(t, spec), size = "full",
      t = t, motion = effects, fill = function() return P().field end,
      states = { hover = hover(t) }, on = { hover = hovering(t) } }
  end
  function WELL.text_view(t, spec)
    if spec.input and (spec.inset == nil or spec.inset == 0) then
      spec.inset = { 12, spec.label and 28 or 10, 12, 10 }
      spec.input.anchors = { fill = true, left_margin = 12, top_margin = spec.inset[2], right_margin = 12,
        bottom_margin = 10 }
    end
    return draw.surface { anchors = { left = true, right = true, top = true }, height = well_h(t, spec),
      size = "small", radius = R.medium, fill = function() return P().surface_content end,
      border = { width = 1, color = function() local p = P() return p.strong and p.ink or p.line_strong end } }
  end
  function WELL.editable_label(t, spec)
    return filled(t, spec, function() return (t.focused or t.hovered) and 1 or 0 end)
  end
  function WELL.entry_row() return ui.Item { anchors = { fill = true } } end

  -- ------------------------------------------------------------ focus --

  --- The bar along the foot, grown from the caret while focused (or not
  --- accepted) and drawn back to it after.
  local function bar(t, spec)
    local function on() return t.focused or bad(t) end
    local holder = ui.Item { anchors = { left = true, right = true, top = true }, height = well_h(t, spec), z = 6 }
    local at = caret_x(spec)
    ui.reparent(draw.surface { anchors = { bottom = true }, height = 2, size = "full",
      x = function() if on() then return 0 end at = caret_x(spec) return at end,
      width = function() return on() and (t.width or 0) or 1 end,
      opacity = function() return on() and 1 or 0 end,
      behavior = { x = spatial, width = spatial, opacity = effects },
      fill = function() return lit(t) end }, holder)
    return holder
  end

  --- A 2 px ring of the primary round the well while focused.
  local function ring(t, spec, size, radius)
    return draw.surface { anchors = { left = true, right = true, top = true }, height = well_h(t, spec), z = 6,
      size = size, radius = radius,
      border = { width = 2, color = function() return lit(t) end },
      opacity = function() return (t.focused or bad(t)) and 1 or 0 end, behavior = { opacity = effects } }
  end

  local FOCUS = { entry = bar, password_entry = bar, editable_label = bar, entry_row = bar }
  function FOCUS.search_entry(t, spec) return ring(t, spec, "full") end
  function FOCUS.text_view(t, spec) return ring(t, spec, "small", R.medium) end

  -- ------------------------------------------------------------ words --

  --- The title: in the middle of the well while the field is empty and
  --- idle, floated to its top and shrunk to three quarters once focused or
  --- holding text, the input moved under it; a search entry's fades once
  --- there is text, a text view's stands small at the top of its page.
  local function title(t, spec)
    if not spec.label then return nil end
    local l, top, r, b = sides(spec.inset)
    local k = kind(spec)
    local fixed, fading = k == "text_view", k == "search_entry"
    local size = fixed and theme.size.small or theme.size.normal
    local lh = math.ceil(size * 1.3)
    local function rest() return fixed and 6 or math.floor((well_h(t, spec)() - lh) / 2) end
    local function up() return not (fixed or fading) and (t.focused or not t.empty or spec.tags ~= nil) end
    local node = draw.text { text = spec.label, x = l, height = lh, font_size = size, vertical_alignment = "center",
      width = function() return math.max(1e-3, (t.width or 0) - l - r) end, elide = "right", z = 4,
      transform_origin_x = 0, transform_origin_y = 0, y = rest,
      translate_y = function() return up() and (RISE - rest()) or 0 end,
      scale = function() return up() and 0.75 or 1 end,
      opacity = function() return (not fading or t.empty) and 1 or 0 end,
      color = function()
        local p = P()
        if t.focused or bad(t) then return lit(t) end
        return p.ink_dim
      end,
      behavior = { opacity = effects, translate_y = spatial, scale = spatial } }
    local input = spec.input
    if input and not (fixed or fading) then
      local under = RISE + math.ceil(lh * 0.75) + 1
      morf.effect("kit.material.text_field.clear." .. tostring(node), function()
        local below = math.max(top, under)
        input.anchors = { fill = true, left_margin = l, top_margin = below, right_margin = r, bottom_margin = b }
        local fits = (input.content_height or 0) <= (t.height or 0) - below - b
        input.vertical_alignment = fits and "center" or "top"
      end, { owner = node })
    end
    return node
  end

  local function tone(t) local p = P() return bad(t) and (p.bad_text or p.bad) or p.ink_dim end

  --- The count against `max_length`, under the well at its end (in it
  --- when there is no supporting line).
  local function count(t, spec)
    if not spec.max_length then return nil end
    return draw.text { anchors = { right = true, bottom = true, right_margin = spec.supporting and 6 or 22,
      bottom_margin = spec.supporting and 0 or 2 }, height = 18, font_size = theme.size.small,
      color = function() return tone(t) end,
      text = function() return ("%d / %d"):format(t.length or 0, tonumber(get(spec.max_length)) or 0) end }
  end

  --- The supporting line under the well, short of the count at its end,
  --- which an unseen copy of the count measures.
  local function supporting(t, spec)
    if not spec.supporting then return nil end
    local l = sides(spec.inset)
    local room = count(t, spec)
    local line = draw.text { text = spec.supporting, x = l, anchors = { bottom = true }, height = 18,
      width = function()
        local r = room and (room.layout_width or 0) + 8 or 0
        return math.max(1e-3, (t.width or 0) - l - 6 - r)
      end,
      elide = "right", font_size = theme.size.small, color = function() return tone(t) end }
    if not room then return line end
    room.opacity = 0
    return ui.Item { anchors = { left = true, right = true, bottom = true }, height = FOOT, line, room }
  end

  --- M3's error mark at the well's end while what is typed would not be
  --- accepted, short of a clear or reveal button.
  local function error_mark(t, spec)
    local k = kind(spec)
    if k == "editable_label" or k == "entry_row" then return nil end
    local right = (spec.clear or spec.reveal) and 36 or 12
    return draw.icon("error", 20, function() local p = P() return p.bad_text or p.bad end,
      { z = 5, x = function() return (t.width or 0) - right - 20 end,
        y = function() return k == "text_view" and 8 or math.floor((well_h(t, spec)() - 20) / 2) end,
        opacity = function() return bad(t) and 1 or 0 end, behavior = { opacity = effects } })
  end

  -- ------------------------------------------------------------ slots --

  function T.background(t, spec)
    if spec.widget == nil and not spec.well then return nil end
    return (WELL[kind(spec)] or filled)(t, spec)
  end
  function T.field(t, spec) return (FOCUS[kind(spec)] or bar)(t, spec) end
  function T.error(t, spec) return error_mark(t, spec) end
  function T.content(t, spec) return supporting(t, spec) end
  function T.placeholder(t, spec)
    if kind(spec) == "editable_label" then return ui.Item {} end
    return title(t, spec)
  end
  function T.leading(t, spec)
    if not spec.icon or kind(spec) == "editable_label" or kind(spec) == "entry_row" then return nil end
    return draw.icon(spec.icon, 20, function() return t.focused and lit(t) or P().ink_dim end,
      { x = 14, y = function() return math.floor((well_h(t, spec)() - 20) / 2) end })
  end
  function T.counter(t, spec) return count(t, spec) end
  function T.trailing(t, spec, node, send)
    local k = kind(spec)
    if k == "editable_label" then
      return spec.icon and draw.icon(spec.icon, 18, function() return P().ink_dim end,
        { anchors = { right = true, right_margin = 10, vertical_center = true },
          opacity = function() return t.focused and 0 or (t.hovered and 1 or 0.6) end,
          behavior = { opacity = effects } }) or nil
    end
    if k == "entry_row" and spec.icon then
      return ui.Item { anchors = { right = true, right_margin = 12, vertical_center = true }, width = 32, height = 32,
        draw.surface { anchors = { fill = true }, size = "full", t = t, motion = effects,
          states = { selected = function() return P().accent_fill end },
          on = { selected = function() return t.focused == true end } },
        draw.icon(spec.icon, 18, function() local p = P() return t.focused and p.accent_ink or p.ink_dim end,
          { anchors = { center_in = true } }) }
    end
    return base("trailing")(t, spec, node, send)
  end
end
