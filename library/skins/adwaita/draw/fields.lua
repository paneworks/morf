-- The adwaita skin's TextField, Selection and Range drawings. A text field is
-- base's well, title and marks (aliases: entry, password entry, search
-- entry, text view, editable label, entry row) with libadwaita's focus
-- ring in place of base's: 2 px of the focus colour on the well's inner
-- edge, drawn in from outside as focus arrives (the focus verb), the
-- error tone while what is typed would not be accepted. A selection is
-- base's (aliases), its plate and wash the body and hover verbs', but for
-- AdwCarouselIndicatorDots: 6 px dots at 30 %, the current one 8 px at 90 %.
-- A range is base's (aliases) with a scale's handle kept its size as it
-- moves, as GtkScale's slider does.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade = theme.P, draw.fade
  local function eased() return theme.motion.transition or draw.quick() end

  -- ------------------------------------------------------------ fields --

  local LOOKS = { "entry", "password_entry", "search_entry", "text_view", "editable_label", "entry_row" }
  local looks, rest = {}, S.TextField
  for _, name in ipairs(LOOKS) do looks[name] = S[name] end
  local FOOT = 22
  local function bad(t) return not t.acceptable and not t.empty end

  --- The focus ring over the well (`size` its corners' class), made the
  --- first time it is wanted.
  local function ring(t, spec, size)
    local function H() return math.max(0, (t.height or 0) - (spec.supporting and FOOT or 0)) end
    local holder = ui.Item { anchors = { left = true, right = true, top = true }, z = 6, height = H }
    local built = false
    morf.effect("adwaita.text_field.ring." .. tostring(holder), function()
      if built or not (t.focused or bad(t)) then return end
      built = true
      require("lib.kit.props").untracked(function()
        local node = draw.surface { anchors = { fill = true }, size = size,
          border = { width = 2, color = function()
            local p = P()
            if bad(t) then return p.error_bg end
            return p.strong and p.accent_bg or p.focus
          end },
          opacity = function() return (t.focused or bad(t)) and 1 or 0 end,
          behavior = { opacity = eased(), stroke_color = eased() } }
        local disc = ui.SdfShape { shape = "circle", operation = "intersect" }
        ui.reparent(disc, node)
        draw.motion.focus(node, disc, { on = function() return t.focused or bad(t) end,
          x = function() return (t.width or 0) / 2 end, size = function() return t.width or 0, H() end })
        ui.reparent(node, holder)
      end)
    end, { owner = holder })
    return holder
  end

  --- Every text field: a look's slots with the ring, the archetype's own
  --- slots (a clear or reveal button, a counter) for what it leaves.
  function S.TextField(t, spec, node, send)
    local look = looks[spec.widget]
    local out = look and look(t, spec, node, send) or {}
    if out.error then ui.destroy(out.error, true) end
    out.error = ring(t, spec, spec.widget == "text_view" and "medium" or "small")
    for _, slot in ipairs { "background", "trailing", "counter" } do
      if out[slot] == nil and rest[slot] then out[slot] = rest[slot](t, spec, node, send) end
    end
    return out
  end

  -- --------------------------------------------------------- selection --

  local NAMES = { "toggle_group", "view_switcher", "inline_view_switcher", "sidebar_list", "day_grid", "swatch_grid",
    "emoji_grid", "stack_switcher", "view_switcher_sidebar", "view_switcher_bar", "carousel_indicator_lines" }
  local chosen, other = {}, S.Selection
  for _, name in ipairs(NAMES) do chosen[name] = S[name] end

  --- AdwCarouselIndicatorDots: each dot a disc easing between 6 px at 30 %
  --- and 8 px at 90 % as it stops or becomes the current one.
  local function dots(_, spec)
    local slots = { background = ui.Item {}, indicator = ui.Item {},
      item = function(_, _, s)
        local function size() return s.current() and 8 or 6 end
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { center_in = true }, width = size, height = size, size = "full",
            behavior = { width = eased(), height = eased() }, fill_motion = eased(),
            fill = function()
              local p = P()
              if s.current() then return fade(p.window_fg, 0.9) end
              return fade(p.window_fg, s.hovered() and 0.5 or (p.strong and 0.6 or 0.3))
            end } }
      end }
    if spec.delegate and not spec.plate then slots.indicator = ui.Item {} end
    return slots
  end

  --- Every selection, by its widget.
  function S.Selection(t, spec, node, send)
    if spec.widget == "carousel_indicator_dots" then return dots(t, spec) end
    local look = chosen[spec.widget] or other
    return look(t, spec, node, send)
  end

  -- ------------------------------------------------------------- range --

  local ranged = S.Range
  --- Every range as base's, a scale's handle neither stretched nor scaled.
  function S.Range(t, spec, node, send)
    local slots = ranged(t, spec, node, send)
    if slots and slots.handle and spec.widget == "scale" then
      slots.handle.stretch = nil
      slots.handle.scale = 1
    end
    return slots
  end
end
