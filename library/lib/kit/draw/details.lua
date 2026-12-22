-- Shared drawing details (lib.kit.draw.details), a draw module `(S, theme,
-- draw)` a package names in its manifest's `draw`, as pixel, tsugumori
-- and material do, switched by `tokens.extra.halo`: `section`, a set's
-- head mark ("grip", pixel's dotted grip under a wash, or "caption",
-- tsugumori's hatch and Japanese caption); `numbered`, view switchers that count their views;
-- `decode`, headings that flicker in from the left as they are drawn and
-- as their words change; `bloom`, a check that swells past its size as
-- it is checked. A boxed list's row wears the skin's feedback as a press
-- does.
local morf = require("morf")
local ui = require("morf.ui")

local HEADINGS = { "title_1", "title_2", "title_3", "title_4", "heading", "caption_heading" }
local TS_EASE = { x1 = 0.33, y1 = 1, x2 = 0.68, y2 = 1 }

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local H = (theme.extra or {}).halo or {}
  local press = require("lib.kit.archetypes.press")

  -- Pixel's head: the ink's wash to the right edge, a grip of 4 px blocks on it.
  local function grip(spec)
    local h = get(spec.height) or 24
    local function wash() return math.min(72, math.floor((get(spec.width) or 360) * 0.2)) end
    local blocks = {}
    for y = 0, h - 4, 8 do blocks[#blocks + 1] = ("M0 %dh4v4H0z"):format(y) end
    return ui.Item { z = -1, anchors = { right = true, vertical_center = true }, width = wash, height = h,
      ui.Rect { anchors = { fill = true }, gradient = function()
        local ink = P().accent_text
        return { angle = 90, stops = { fade(ink, 0), fade(ink, 0.08) } }
      end },
      ui.Path { anchors = { right = true, top = true }, width = 4, height = h, view_box = { 0, 0, 4, h },
        d = table.concat(blocks, " "), fill_color = function() return fade(P().accent_text, 0.35) end } }
  end

  -- Tsugumori's head: a hatch mark and optional caption.
  local function caption(spec)
    local function mark() return fade(P().accent_fill, 0.5) end
    local text = get(spec.caption)
    local has_caption = type(text) == "string" and text ~= ""
    return ui.Row { anchors = { right = true, vertical_center = true, right_margin = 4 }, gap = 8, align = "center",
      ui.Item { width = 15, height = 7, clip = true,
        ui.Path { width = 15, height = 7, view_box = { 0, 0, 15, 7 }, d = morf.geometry.hatch(15, 7, 4),
          fill_color = "transparent", stroke_color = mark, stroke_width = 2, stroke_cap = "butt" } },
      has_caption and draw.text { text = spec.caption, font_family = theme.caption_font or theme.font, font_size = 11,
        font_weight = 500, letter_spacing = 2, accessible_hidden = true,
        color = function() return P().accent_text end } or nil }
  end

  if H.section == "grip" then S.section_mark = grip
  elseif H.section == "caption" then S.section_mark = caption end

  -- Each view's number, read upwards at its left edge.
  local function numbered(name)
    local parent = S[name]
    if type(parent) ~= "function" then return end
    S[name] = function(t, spec, ...)
      if spec and spec.tab_bar then return parent(t, spec, ...) end
      local slots = parent(t, spec, ...)
      local item = slots and slots.item
      if type(item) ~= "function" then return slots end
      slots.item = function(index, value, s)
        local look, moved = item(index, value, s)
        if look then
          ui.reparent(ui.Item { x = 7, anchors = { top = true, bottom = true }, width = 9,
            draw.text { anchors = { center_in = true }, text = ("%02d"):format(index), rotation = -90,
              font_family = theme.mono or theme.font, font_size = 8,
              opacity = function() return get(s and s.current) and 0.9 or 0.65 end,
              accessible_hidden = true,
              color = function()
                local p = P()
                if get(s and s.current) then return p.accent_soft_ink or p.accent_text or p.window_fg end
                return p.window_fg
              end } }, look)
        end
        return look, moved
      end
      return slots
    end
  end
  if H.numbered then
    numbered("view_switcher")
    numbered("inline_view_switcher")
  end

  -- A heading's decode: in from 8 px left, flickering as it lands.
  local function decode(node)
    node.opacity, node.translate_x = 0, -8
    morf.animation.play { { parallel = {
      { node = node, property = "opacity", duration = 240, keyframes = { { at = 0, value = 0 }, { at = 0.24, value = 0.8 },
        { at = 0.35, value = 0.32 }, { at = 0.6, value = 0.8 }, { at = 1, value = 1 } } },
      { node = node, property = "translate_x", to = 0, duration = 240, easing = TS_EASE } } } }
  end
  if H.decode and not theme.reduced then
    local label = S.label
    function S.label(spec)
      local node = label(spec)
      local heading = false
      for _, class in ipairs(HEADINGS) do if press.has(spec, class) then heading = true break end end
      if not heading or spec.opacity ~= nil or spec.translate_x ~= nil then return node end
      decode(node)
      if type(spec.text) == "function" then
        local text, seen = spec.text, nil
        morf.effect("halo.decode." .. tostring(node), function()
          local now = tostring(text() or "")
          if seen ~= nil and now ~= seen then decode(node) end
          seen = now
        end, { owner = node })
      end
      return node
    end
  end

  -- A check's bloom: from two thirds, past its size, back.
  if H.bloom and not theme.reduced then
    local parent = S.Press
    function S.Press(t, spec)
      local slots = parent(t, spec)
      local box = spec.widget == "check_button" and type(slots) == "table" and slots.background
      if box then
        local was = t.checked == true
        morf.effect("halo.bloom." .. tostring(box), function()
          local now = t.checked == true
          if now and not was then
            morf.animation.play { { node = box, property = "scale", duration = 360, keyframes = {
              { at = 0, value = 0.65 }, { at = 0.55, value = 1.16 }, { at = 1, value = 1 } } } }
          end
          was = now
        end, { owner = box })
      end
      return slots
    end
  end

  local row = S.action_row
  function S.action_row(t, spec, ...)
    return require("lib.kit.feedback").badge(t, row(t, spec, ...), draw.motion)
  end
end
