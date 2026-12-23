-- The tsugumori skin's details, halo's Tsugumori: a set's head carries a
-- hatch mark and its Japanese caption; view switchers count their views;
-- headings read in from the left in held steps as they are drawn and as
-- their words change; a check locks in from two thirds of its size in
-- held steps. A boxed list's row wears the skin's feedback as a press
-- does. A collection's section heading and footer read in capitals after a
-- lit band of the primary.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

local HEADINGS = { "title_1", "title_2", "title_3", "title_4", "heading", "caption_heading" }

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local press = require("lib.kit.archetypes.press")
  local function ms(name) return (theme.motion or {})[name] or 0 end

  --- A set's head mark: a hatch and its caption, `spec.caption`.
  function S.section_mark(spec)
    local text = get(spec.caption)
    local has_caption = type(text) == "string" and text ~= ""
    return ui.Row { anchors = { right = true, vertical_center = true, right_margin = 4 }, gap = 8, align = "center",
      ui.Item { width = 15, height = 7, clip = true,
        ui.Path { width = 15, height = 7, view_box = { 0, 0, 15, 7 }, d = morf.geometry.hatch(15, 7, 4),
          fill_color = "transparent", stroke_color = function() return fade(P().accent_fill, 0.5) end, stroke_width = 2,
          stroke_cap = "butt" } },
      has_caption and ui.Text { text = spec.caption, font_family = theme.caption_font or theme.font, font_size = 11,
        font_weight = 500, letter_spacing = 2, accessible_hidden = true,
        color = function() return P().accent_text end } or nil }
  end

  -- Each view's number, read upwards at its left edge.
  local function numbered(name)
    local parent = S[name]
    S[name] = function(t, spec, ...)
      if spec and spec.tab_bar then return parent(t, spec, ...) end
      local slots = parent(t, spec, ...)
      local item = slots and slots.item
      if type(item) ~= "function" then return slots end
      slots.item = function(index, value, s)
        local look, moved = item(index, value, s)
        if look then
          ui.reparent(ui.Item { x = 7, anchors = { top = true, bottom = true }, width = 9,
            ui.Text { anchors = { center_in = true }, text = ("%02d"):format(index), rotation = -90,
              font_family = theme.mono or theme.font, font_size = 8, accessible_hidden = true,
              opacity = function() return get(s and s.current) and 0.9 or 0.65 end,
              color = function()
                local p = P()
                return get(s and s.current) and p.accent_soft_ink or p.ink
              end } }, look)
        end
        return look, moved
      end
      return slots
    end
  end
  numbered("view_switcher")
  numbered("inline_view_switcher")

  -- A heading reading in: from 8 px left in held steps, flickering on.
  local function decode(node)
    local d = ms("duration_normal")
    if d <= 0 then return end
    node.opacity, node.translate_x = 0, -8
    morf.animation.play { { parallel = {
      { node = node, property = "opacity", duration = d, keyframes = { { at = 0, value = 0 },
        { at = 0.25, value = 0.8, easing = fx.stepped(1) }, { at = 0.5, value = 0.32, easing = fx.stepped(1) },
        { at = 0.75, value = 0.8, easing = fx.stepped(1) }, { at = 1, value = 1, easing = fx.stepped(1) } } },
      { node = node, property = "translate_x", to = 0, duration = d, easing = fx.stepped(4) } } } }
  end
  local label = S.label
  function S.label(spec)
    local node = label(spec)
    local heading = false
    for _, class in ipairs(HEADINGS) do if press.has(spec, class) then heading = true break end end
    if not heading or spec.opacity ~= nil or spec.translate_x ~= nil then return node end
    decode(node)
    if type(spec.text) == "function" then
      local text, seen = spec.text, nil
      morf.effect("tsugumori.decode." .. tostring(node), function()
        local now = tostring(text() or "")
        if seen ~= nil and now ~= seen then decode(node) end
        seen = now
      end, { owner = node })
    end
    return node
  end

  -- A check locking in: from two thirds of its size in held steps.
  local parent = S.Press
  function S.Press(t, spec, node)
    local slots = parent(t, spec, node)
    local box = spec.widget == "check_button" and type(slots) == "table" and slots.background
    if box then
      local was = t.checked == true
      morf.effect("tsugumori.lock." .. tostring(box), function()
        local now = t.checked == true
        local d = ms("duration_normal")
        if now and not was and d > 0 then
          morf.animation.play { { node = box, property = "scale", from = 0.65, to = 1, duration = d,
            easing = fx.stepped(3) } }
        end
        was = now
      end, { owner = box })
    end
    return slots
  end

  local row = S.action_row
  function S.action_row(t, spec, ...)
    return require("lib.kit.feedback").badge(t, row(t, spec, ...), draw.motion)
  end

  local function band(h)
    return draw.surface { x = 4, y = 6, width = 2, height = h - 12, size = "none", fill = function() return P().accent_bg end,
      depth = { "glow", color = function() return fade(P().accent_bg, 0.6) end } }
  end
  for name, fill in pairs(require("skins.base.draw.collection_slots")(theme, draw, { upper = true, mark = band })) do
    S.Collection[name] = fill
  end
end
