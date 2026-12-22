-- The default kit's Selection skin, in the Adwaita manner: a toggle
-- group's raised plate on its trough, view switchers with a sliding plate,
-- carousel dots and lines, a sidebar's washed rows, accent discs on a
-- calendar, swatch rings. Every one keeps the archetype's layout (an
-- entry per item, laid out by the glue) and moves one thing between
-- entries: a plate, a disc, a dot or a bar, drawn as a distance-field
-- layer riding an invisible track whose two edges travel one after the
-- other -- the front edge leaves first, the back follows -- so it
-- stretches out towards the new entry and draws itself in there. A
-- configuration's own `delegate` keeps its entries; only the ground is
-- drawn round them then.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local R = theme.radius
  local X = theme.extra or {}
  local PILL = theme.shape and theme.shape.pill or "round"
  local get, quick, wash = draw.get, draw.quick, draw.wash
  local has = require("lib.kit.archetypes.press").has
  local function label_of(v)
    if type(v) == "table" then return tostring(v.label or v.name or v.text or v.caption or v.title or "") end
    return tostring(v)
  end
  local function icon_of(v) return type(v) == "table" and (v.icon or v.icon_name) or nil end
  local function nothing() return ui.Item {} end
  local function focus_color() return P().focus end
  local seq = 0
  local function key(name) seq = seq + 1 return "kit.default.selection." .. name .. "." .. seq end

  -- --------------------------------------------------------- travel --

  --- What drives each track: the liquid body a plate made of it.
  local bodies = setmetatable({}, { __mode = "k" })

  --- An invisible track that follows the current entry's box, given
  --- through `fit(x, y, w, h)` (the box a look wants in it: a disc, an
  --- inset plate): it travels to a newly chosen entry and is put where the
  --- same entry's box moves to. `on_move(duration)` hears each journey.
  local function glide(t, fit, on_move)
    local track = ui.Item { visible = function() return t.current > 0 end }
    local last, chosen, running, journey
    morf.effect(key("glide"), function()
      local x, y, w, h = t.current_x, t.current_y, t.current_width, t.current_height
      if t.current < 1 or w <= 0 or h <= 0 then return end
      local box = { fit(x, y, w, h) }
      local body = bodies[track]
      if last and box[1] == last[1] and box[2] == last[2] and box[3] == last[3] and box[4] == last[4] then return end
      if not last or theme.reduced or t.following or (t.current == chosen and not journey) then
        if running then running:stop() running = nil end
        if body then body.place(box) else track.x, track.y, track.width, track.height = box[1], box[2], box[3], box[4] end
      elseif box[1] ~= last[1] or box[2] ~= last[2] or box[3] ~= last[3] or box[4] ~= last[4] then
        local duration
        if body then
          duration = body.go(box)
        else
          if running then running:stop() end
          local from = { track.x or last[1], track.y or last[2], track.width or last[3], track.height or last[4] }
          duration = math.floor(math.min(520, 280 + (math.abs(box[1] - last[1]) + math.abs(box[2] - last[2])) * 0.5))
          running = draw.motion.travel(track, from, box, duration)
        end
        if on_move and duration then on_move(duration) end
        if journey then journey:cancel() end
        journey = morf.time.timer(math.max(1, duration or 0), function() journey = nil end, false)
      end
      last, chosen = box, t.current
    end, { owner = track })
    return track
  end

  local function inset(d) return function(x, y, w, h) return x + d, y + d, math.max(0, w - 2 * d), math.max(0, h - 2 * d) end end
  --- A disc of `size` centred in the entry (at `dx` from its left, when given).
  local function disc(size, dx)
    return function(x, y, w, h)
      local cx = dx and (x + dx) or (x + w / 2)
      return cx - size / 2, y + h / 2 - size / 2, size, size
    end
  end

  --- The moving layer: a liquid body (draw.motion.body) riding `track`, boxes
  --- of `radius` in `color`; `look` may give a `stroke`, a `depth` and the
  --- `size` class that cuts it; `extra` nodes (a check) ride the track.
  local function plate(track, radius, color, extra, look)
    look = look or {}
    local body = draw.motion.body { track = track, radius = radius, color = color, extra = extra,
      stroke = look.stroke, depth = look.depth, rail = look.rail, size = look.size }
    bodies[track] = body
    return body.node
  end

  --- One wash for all the entries, a liquid plate (draw.motion.hover) that runs
  --- from the entry under the pointer to the next; `fit` (the box a look
  --- wants in an entry), `radius` and `size` as `plate`'s; none on the
  --- current one.
  local function flowing_hover(t, fit, radius, size)
    return draw.motion.hover {
      radius = radius, size = size,
      color = function() local p = P() return fade(p.window_fg, p.wash.hover) end,
      at = function()
        local i = t.hover
        if i < 1 or i == t.current or t.hover_width <= 0 then return nil end
        return { fit(t.hover_x, t.hover_y, t.hover_width, t.hover_height) }, i
      end,
    }
  end

  --- `top` (the chosen entry's plate) over `flowing_hover`'s.
  local function beneath(t, fit, radius, top, size)
    return ui.Item { anchors = { fill = true }, flowing_hover(t, fit, radius, size), top }
  end

  --- The pointer's wash and the keyboard's ring on one entry, a surface of
  --- size class `size` (at `radius` when given); `props.flowing`, with the
  --- wash drawn by `flowing_hover`, only a press's.
  local function hover(t, s, size, radius, props)
    props = props or {}
    local flowing = props.flowing
    props.flowing = nil
    props.anchors = props.anchors or { fill = true, margins = props.margins or 0 }
    props.margins = nil
    props.size, props.radius = size, radius
    props.states = {
      hover = not flowing and function() local p = P() return fade(p.window_fg, p.wash.hover) end or nil,
      press = function()
        local p = P()
        return fade(p.window_fg, flowing and math.max(0, p.wash.active - p.wash.hover) or p.wash.active)
      end,
    }
    props.on = { hover = function() return s.hovered() and not s.current() end,
      press = function() return s.down() and not s.current() end }
    props.focus = function() return t.visual_focus and s.current() end
    props.border = { width = 0 }
    return draw.surface(props)
  end

  local function trough(size, radius)
    return draw.surface { anchors = { fill = true }, size = size, radius = radius,
      fill = function()
        local p = P()
        if p.dark and X.recessed_trough then return morf.color("#000000"):alpha(0.28) end
        return fade(p.window_fg, p.dark and math.min(p.wash.hover, 0.025) or 0.06)
      end,
      border = { width = function() return P().strong and 1 or 0 end } }
  end

  -- A skin's own linked choices (`tokens.extra.group`): `inset` of the plate,
  -- `trough` "lines" or "soft", `plate` and `ink` (the chosen one's) roles,
  -- `radius`, `round`, `bar` (an accent edge on the plate), `weight`,
  -- `size` (a `theme.size` name, "small" unless given), `hairlines` "always",
  -- `solid` (the `plate` and `ink` also where a softer tone would show).
  local G = X.group or {}

  local function caption(text, s, props)
    props = props or {}
    props.text = text
    props.font_size = props.font_size or theme.size[G.size or "small"] or theme.size.small
    props.font_weight = props.font_weight or G.weight or 700
    props.color = props.color or function()
      local p = P()
      if G.ink and s and s.current and s.current() then return p[G.ink] end
      return p.window_fg
    end
    props.behavior = { color = quick() }
    return draw.text(props)
  end

  --- A raised plate: the view's tone with a hairline shade (light), a
  --- lighter wash (dark), the ink's outline (high contrast).
  local function raised()
    local p = P()
    return p.active_toggle_bg or (p.dark and fade(p.window_fg, 0.16) or p.view_bg)
  end
  local function raised_edge()
    local p = P()
    return p.strong and p.window_fg or fade(p.shade, p.dark and 0 or 0.7)
  end

  local function delegated(spec, slots)
    if spec.delegate and not spec.plate then slots.indicator = nothing() end
    return slots
  end

  local function strong_stroke()
    local p = P()
    return p.strong and p.border or fade(p.border, 0)
  end
  local function linked_ink(s, flat)
    return function()
      local p = P()
      if s and s.current and s.current() then
        if flat and G.plate then return (not G.solid and p.accent_soft_ink) or (G.ink and p[G.ink]) or p.window_fg end
        if not flat and G.ink then return p[G.ink] end
      end
      return p.window_fg
    end
  end

  -- --------------------------------------------------- linked choices --
  --- Linked toggles' trough, plate, hover radius and hairlines: a rounded
  --- trough under a raised plate; pills with the `round` class; with
  --- `flat` no trough, a grey plate and no hairlines.
  local function linked(t, spec)
    local square = PILL == "square"
    local round = not square and (has(spec, "round") or G.round)
    local pill_round = round and PILL == "round"
    local flat = has(spec, "flat")
    local d = G.inset or 3
    local track = glide(t, inset(d))
    local edge = pill_round and function(h) return h / 2 end or (round and R.large or (G.radius or R.toggle or R.small))
    local ground = pill_round and function() return (t.height or 0) / 2 end or (round and R.large or (R.group or (R.medium + 2)))
    local ground_size = pill_round and "full" or (round and "large" or "medium")
    local hover_size = pill_round and "full" or (round and "large" or "small")
    local chosen
    if flat then
      local flat_plate = G.plate and function()
          local p = P()
          return (not G.solid or spec.delegate) and p.accent_soft or p[G.plate]
        end or wash("selected")
      chosen = plate(track, edge, flat_plate, nil, { stroke = strong_stroke, size = hover_size })
    elseif G.plate then
      chosen = plate(track, edge, function() return P()[G.plate] end, G.bar and {
        ui.Rect { width = 3, anchors = { top = true, bottom = true, left = true }, color = function() return P().accent_fill end },
      } or nil, { size = hover_size })
    else
      chosen = plate(track, edge, raised, nil, { stroke = raised_edge, depth = 1, size = hover_size })
    end
    local background
    local lines_r = round and ground or R.small
    if flat then
      background = nothing()
    elseif G.trough == "lines" then
      background = draw.surface { anchors = { fill = true }, size = round and ground_size or "small",
        radius = round and ground or nil, fill = function() return P().surface_raised end,
        border = { width = 1, color = function() return P().line_strong end } }
    elseif G.trough == "soft" then
      background = draw.surface { anchors = { fill = true }, size = ground_size, radius = ground,
        fill = function()
          local p = P()
          return p.highest or p.surface_side or fade(p.ink or p.window_fg, 0.08)
        end,
        border = { width = function() return P().strong and 1 or 0 end } }
    else
      background = trough(ground_size, ground)
    end
    local indicator = beneath(t, inset(d), edge, chosen, hover_size)
    if not flat and G.trough == "lines" then
      indicator = draw.clip({ anchors = { fill = true }, indicator }, round and ground_size or "small", lines_r)
    end
    local look = {
      background = background,
      indicator = indicator,
      hover_size = hover_size,
      hover = pill_round and function() return math.max(0, ((t.current_height or 0) - 2 * d) / 2) end
        or (not round and (G.radius or R.toggle) or nil),
    }
    -- The hairline between two toggles neither of which is chosen.
    function look.hairline(s, parent)
      if flat or (X.toggle_hairlines == false and G.hairlines ~= "always") then return end
      local always = G.hairlines == "always" and not round
      ui.reparent(ui.Rect { anchors = { left = true, vertical_center = true }, x = -0.5, width = 1,
        height = always and function() return t.height or 16 end or 16,
        color = function() local p = P() return always and p.line_strong or fade(p.window_fg, 0.15) end,
        opacity = function()
          local now, at = t.current, s.index and s.index()
          if not at or at <= 1 then return 0 end
          if always then return 1 end
          if now == at or now == at - 1 then return 0 end
          return 1
        end,
        behavior = { opacity = { duration = theme.reduced and 0 or 180 } } }, parent)
    end
    return look
  end

  --- AdwToggleGroup (and GtkStackSwitcher): a trough, and a raised plate
  --- that runs to the chosen toggle and stretches on the way (`round` and
  --- `flat` as `linked` draws them). Each toggle shows its icon, its
  --- label, or both; a disabled one is dimmed. Not `homogeneous`
  --- (`spec.homogeneous == false`), each is as wide as what it shows;
  --- `can_shrink = false` keeps labels whole.
  function S.toggle_group(t, spec)
    local linking = linked(t, spec)
    local flat = has(spec, "flat")
    local bar_pad = (not flat and G.bar) and 4 or 0
    return delegated(spec, {
      background = linking.background,
      indicator = linking.indicator,
      item = function(_, value, s)
        local glyph = icon_of(value)
        local label = label_of(value)
        local ink = linked_ink(s, flat)
        local own = get(spec.homogeneous) == false
        local look = ui.Item { anchors = { fill = true },
          hover(t, s, linking.hover_size, linking.hover, { margins = G.inset or 3, flowing = true }),
          opacity = (type(value) == "table" and value.enabled == false) and 0.5 or 1 }
        linking.hairline(s, look)
        local content
        if type(value) == "table" and value.child then
          content = ui.Item { anchors = { center_in = true }, width = function() return value.child.layout_width or 0 end,
            height = function() return value.child.layout_height or 0 end }
          ui.reparent(value.child, content)
        elseif glyph and label == "" then
          content = draw.icon(glyph, 16, ink, { anchors = { center_in = true } })
        elseif glyph then
          local shrink = not own and get(spec.can_shrink) ~= false
          local probe = shrink and caption(label, s, { opacity = 0 }) or nil
          local text_node = caption(label, s, { color = flat and ink or nil,
            elide = shrink and "right" or nil,
            width = shrink and function()
              local avail = math.max(1, (s.area.layout_width or 0) - 34 - bar_pad)
              local nat = probe.layout_width or 0
              return nat > 0 and math.min(nat, avail) or avail
            end or nil })
          content = ui.Row { anchors = { center_in = true, horizontal_center_offset = bar_pad / 2 },
            gap = 6, align = "center", draw.icon(glyph, 16, ink), text_node }
          if probe then ui.reparent(ui.Item { width = 1, height = 1, clip = true, probe }, look) end
        elseif own then
          content = caption(label, s, { anchors = { center_in = true, horizontal_center_offset = bar_pad / 2 },
            color = flat and ink or nil })
        else
          content = caption(label, s, { anchors = { fill = true, left_margin = 6 + bar_pad, right_margin = 6 },
            color = flat and ink or nil,
            horizontal_alignment = "center", vertical_alignment = "center",
            elide = get(spec.can_shrink) ~= false and "right" or nil })
        end
        ui.reparent(content, look)
        if own then
          local pad = (G.round and 26 or 24) + (glyph and label ~= "" and 6 or 0) + bar_pad
          s.area.width = function()
            if glyph and label == "" then return 34 end
            return math.max(24, (content.layout_width or 0) + pad)
          end
        end
        return look
      end,
    })
  end

  --- A view's badge with its top left at (`x`, `y`), bindings: a count in
  --- an accent pill whose digits morph as it changes, or a dot when the page
  --- needs attention.
  local function badge_of(value, x, y)
    local count = function() local n = type(value) == "table" and get(value.badge) or nil return tonumber(n) or 0 end
    local attention = function() return type(value) == "table" and get(value.needs_attention) == true end
    local probe = draw.text { text = function() return tostring(count()) end, font_size = 9, font_weight = 700, opacity = 0 }
    local function pill() return math.max(14, math.ceil((probe.layout_width or 0) + 8)) end
    local function on_pill() return P().accent_fg or P().window_bg end
    local digits, drawn
    if type(value) == "table" and value.badge ~= nil then
      digits, drawn = draw.motion.morph { text = function() return tostring(count()) end, font_size = 9,
        font_weight = 700, align = "center", width = pill, height = 14, max = 3, color = on_pill }
    end
    local badge = ui.Item { x = x, y = y, height = 14, width = pill, behavior = { width = draw.quick() },
      visible = function() return count() > 0 end,
      draw.surface { anchors = { fill = true }, size = "full", fill = function() return P().accent_bg end },
      draw.text { anchors = { center_in = true }, text = function() return tostring(count()) end,
        visible = function() return not drawn or not drawn() end,
        font_size = 9, font_weight = 700, color = on_pill } }
    if digits then ui.reparent(digits, badge) end
    return ui.Item { ui.Item { width = 1, height = 1, clip = true, probe }, badge,
      draw.surface { x = function() return get(x) + 4 end, y = function() return get(y) + 2 end, width = 6, height = 6,
        size = "full", fill = function() return P().accent_bg end,
        visible = function() return count() == 0 and attention() end } }
  end

  --- An inline badge sized to its pill or dot, collapsed when inactive.
  local function inline_badge_of(value)
    if type(value) ~= "table" or (value.badge == nil and value.needs_attention == nil) then return nil end
    local count = function() local n = get(value.badge) return tonumber(n) or 0 end
    local attention = function() return get(value.needs_attention) == true end
    local probe = draw.text { text = function() return tostring(count()) end, font_size = 9, font_weight = 700, opacity = 0 }
    local function pill() return math.max(14, math.ceil((probe.layout_width or 0) + 8)) end
    local function on_pill() return P().accent_fg or P().window_bg end
    local digits, drawn
    if value.badge ~= nil then
      digits, drawn = draw.motion.morph { text = function() return tostring(count()) end, font_size = 9,
        font_weight = 700, align = "center", width = pill, height = 14, max = 3, color = on_pill }
    end
    local badge = ui.Item { anchors = { center_in = true }, height = 14, width = pill, behavior = { width = draw.quick() },
      visible = function() return count() > 0 end,
      draw.surface { anchors = { fill = true }, size = "full", fill = function() return P().accent_bg end },
      draw.text { anchors = { center_in = true }, text = function() return tostring(count()) end,
        visible = function() return not drawn or not drawn() end,
        font_size = 9, font_weight = 700, color = on_pill } }
    if digits then ui.reparent(digits, badge) end
    return ui.Item { height = 14,
      width = function() return count() > 0 and pill() or (attention() and 6 or 0) end,
      visible = function() return count() > 0 or attention() end,
      ui.Item { width = 1, height = 1, clip = true, probe }, badge,
      draw.surface { anchors = { center_in = true }, width = 6, height = 6, size = "full",
        fill = function() return P().accent_bg end,
        visible = function() return count() == 0 and attention() end } }
  end

  --- A view's icon with its badge on its shoulder.
  local function badged(value, size, ink, s)
    return ui.Item { width = size, height = size,
      draw.icon(icon_of(value) or "circle", size, ink, { fill = s.current }), badge_of(value, size - 3, -5) }
  end

  --- AdwViewSwitcher: no trough; each view an icon over its name (the
  --- narrow policy) or beside it (wide, on a plate a button high), the
  --- chosen one under the selected wash, which slides between them.
  function S.view_switcher(t, spec)
    local function wide() return get(spec.policy) == "wide" end
    local solid = G.solid and (spec.delegate == nil or spec.chosen_ink == true)
    local cap = X.switcher_plate == nil and 34 or X.switcher_plate
    local function tall(h) return math.max(0, (wide() and cap) and math.min(cap, h - 8) or h - 8) end
    local function fit(x, y, w, h) return x + 4, y + (h - tall(h)) / 2, math.max(0, w - 8), tall(h) end
    local track = glide(t, fit)
    return delegated(spec, {
      background = nothing(),
      indicator = beneath(t, fit, R.medium, plate(track, R.medium,
        solid and function() return P()[G.plate] end or wash("selected"), nil,
        { stroke = strong_stroke, size = "medium" }), "medium"),
      item = function(_, value, s)
        local function ink()
          local p = P()
          return solid and s.current() and p[G.ink] or p.window_fg
        end
        local cell = ui.Item { anchors = { fill = true } }
        return ui.Item { anchors = { fill = true }, cell,
          hover(t, s, "medium", nil, { flowing = true,
            anchors = { left = true, right = true, vertical_center = true, left_margin = 4, right_margin = 4 },
            height = function() return tall(cell.layout_height or 0) end }),
          ui.Column { anchors = { center_in = true }, gap = 2, align = "center",
            visible = function() return not wide() end,
            badged(value, 20, ink, s), caption(label_of(value), s, { color = ink, font_size = solid and theme.size.small or nil }) },
          ui.Row { anchors = { center_in = true }, gap = 6, align = "center", visible = wide,
            draw.icon(icon_of(value) or "circle", 18, ink, { fill = s.current }),
            caption(label_of(value), s, { color = ink }),
            inline_badge_of(value) } }
      end,
    })
  end

  --- AdwInlineViewSwitcher: a toggle group's trough and plate (`round`
  --- and `flat` as `linked` draws them), the icon beside the name.
  function S.inline_view_switcher(t, spec)
    local linking = linked(t, spec)
    local flat = has(spec, "flat")
    local bar_pad = (not flat and G.bar) and 4 or 0
    return delegated(spec, {
      background = linking.background,
      indicator = linking.indicator,
      item = function(_, value, s)
        local glyph = icon_of(value)
        local ink = linked_ink(s, flat)
        local look = ui.Item { anchors = { fill = true },
          hover(t, s, linking.hover_size, linking.hover, { margins = G.inset or 3, flowing = true }),
          ui.Row { anchors = { center_in = true, horizontal_center_offset = bar_pad / 2 }, gap = 6, align = "center",
            glyph and draw.icon(glyph, 16, ink, { visible = function() return get(spec.display_mode) ~= "labels" end })
              or nil,
            caption(label_of(value), s, { color = flat and ink or nil,
              visible = function() return not (glyph and get(spec.display_mode) == "icons") end }),
            inline_badge_of(value) } }
        linking.hairline(s, look)
        return look
      end,
    })
  end

  --- A sidebar: an icon and a name per row, the chosen row's icon filled
  --- under a plate of the selected wash.
  function S.sidebar_list(t, spec)
    local track = glide(t, inset(0))
    local pill = G.round and R.small > 0
    local edge = pill and function(h) return h / 2 end or R.small
    local hover_r = pill and function() return (t.current_height or 0) / 2 end or nil
    local toned = G.plate ~= nil
    -- A delegate's entries take the solid plate when they ink themselves
    -- for it (`spec.chosen_ink`, tokens.chosen_ink).
    local solid = G.solid and (spec.delegate == nil or spec.chosen_ink == true)
    local plate_color = toned and function() local p = P() return not solid and p.accent_soft or p[G.plate] end
      or wash("selected")
    local function item_ink(s)
      return function()
        local p = P()
        if toned and s.current() then return (not solid and p.accent_soft_ink) or (G.ink and p[G.ink]) or p.window_fg end
        return p.window_fg
      end
    end
    return delegated(spec, {
      background = nothing(),
      indicator = beneath(t, inset(0), edge, plate(track, edge, plate_color, nil,
        { stroke = strong_stroke, rail = not solid, size = pill and "full" or "small" }), pill and "full" or "small"),
      item = function(_, value, s)
        local glyph = icon_of(value)
        local ink = item_ink(s)
        return ui.Item { anchors = { fill = true },
          hover(t, s, pill and "full" or "small", hover_r, { flowing = true }),
          glyph and draw.icon(glyph, 18, ink,
            { x = 12, anchors = { vertical_center = true }, fill = s.current }) or nil,
          draw.text { anchors = { fill = true, left_margin = glyph and 42 or 12, right_margin = 8 }, text = label_of(value),
            font_size = theme.size.normal, elide = "right", vertical_alignment = "center",
            color = ink, behavior = { color = quick() } } }
      end,
    })
  end

  --- A month: the day numbers, today's choice an accent disc that runs
  --- across the weeks; the blanks before the first draw nothing.
  function S.day_grid(t, spec)
    local sq = PILL == "square"
    local function size() return math.max(0, math.min(get(spec.item_width) or 40, get(spec.item_height) or 36) - 4) end
    local track = glide(t, function(x, y, w, h) local d = math.max(0, math.min(w, h) - 4) return x + (w - d) / 2, y + (h - d) / 2, d, d end)
    return delegated(spec, {
      background = nothing(),
      indicator = plate(track, sq and 0 or function(h) return h / 2 end, function() return P().accent_bg end, nil,
        { size = sq and "none" or "full" }),
      item = function(index, value, s)
        if label_of(value) == "" or (type(value) == "table" and value.blank) then return ui.Item {} end
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { center_in = true }, width = size, height = size, size = "full",
            states = { hover = wash("hover") }, on = { hover = function() return s.hovered() and not s.current() end },
            focus = function() return t.visual_focus and s.current() end, border = { width = 0 },
            focus_color = function() local p = P() return p.strong and p.window_fg or p.focus end },
          draw.text { anchors = { center_in = true }, text = label_of(value), font_size = theme.size.small,
            font_weight = function() return s.current() and 700 or 400 end,
            color = function() local p = P() return s.current() and p.accent_fg or p.window_fg end,
            behavior = { color = quick() } } }
      end,
    })
  end

  --- Colour swatches: rounded squares of their colours; a ring in the
  --- ink runs round the chosen one, which shows a check.
  function S.swatch_grid(t, spec)
    local track = glide(t, inset(-1))
    local ring_r = R.medium == 0 and 0 or R.medium + 1
    return delegated(spec, {
      background = nothing(),
      indicator = plate(track, ring_r, function() return fade(P().window_fg, 0) end, {
        draw.surface { anchors = { fill = true }, size = "medium", radius = ring_r,
          border = { width = 2, color = function() return P().window_fg end } } }, { size = "medium" }),
      item = function(_, value, s)
        local color = type(value) == "table" and value.color or nil
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true, margins = 4 }, size = "small",
            fill = function() return get(color) or P().accent_bg end,
            scale = function() return s.hovered() and 1.06 or 1 end, behavior = { scale = draw.timing("glide") } },
          draw.icon("check", 18, function() return P().accent_fg end, { anchors = { center_in = true },
            opacity = function() return s.current() and 1 or 0 end, behavior = { opacity = quick() } }) }
      end,
    })
  end

  --- Emoji: each glyph large, a wash under the pointer, the chosen one on
  --- a rounded plate that slides.
  function S.emoji_grid(t, spec)
    local track = glide(t, inset(2))
    return delegated(spec, {
      background = nothing(),
      indicator = beneath(t, inset(2), R.medium, plate(track, R.medium, wash("checked"), nil, { size = "medium" }),
        "medium"),
      item = function(_, value, s)
        return ui.Item { anchors = { fill = true },
          hover(t, s, "medium", nil, { margins = 2, flowing = true }),
          draw.text { anchors = { center_in = true }, text = type(value) == "table" and (value.emoji or value.label) or tostring(value),
            font_size = math.floor((spec.item_height or 40) * 0.55), color = function() return P().window_fg end } }
      end,
    })
  end

  --- AdwCarouselIndicatorDots: small grey dots, and one larger dark dot that
  --- runs to the current slide as a liquid drop (draw.motion.body). Under it the
  --- dots are one grey field with a shape that follows the drop, so while it
  --- moves the dots it passes reach out and melt into it.
  function S.carousel_indicator_dots(t, spec)
    local sq = PILL == "square"
    local dr = sq and 0 or 4
    local field
    local track = glide(t, function(x, y, w, h) return x + w / 2 - 4, y + h / 2 - 4, 8, 8 end, function(duration)
      if not field then return end
      field.blend = 6
      morf.time.timer(duration, function() if field then field.blend = 0 end end, false)
    end)
    local grey = function() local p = P() return fade(p.window_fg, p.strong and 0.6 or 0.25) end
    field = ui.Sdf(draw.edged { anchors = { fill = true }, blend = 0, behavior = { blend = draw.timing("merge") },
      draw.box({ track = track, operation = "smooth_union", fill_color = grey }, sq and "none" or "full", dr) })
    local dot = X.dot_ink or "window_fg"
    local pill = plate(track, dr, function()
      local p = P()
      if dot ~= "window_fg" then return p[dot] end
      return fade(p.window_fg, p.strong and 1 or 0.85)
    end, nil, { size = sq and "none" or "full" })
    local dots = {}
    return delegated(spec, {
      background = nothing(),
      indicator = ui.Item { anchors = { fill = true }, field, pill },
      item = function(index, _, s)
        if index == 1 then
          for _, shape in ipairs(dots) do ui.destroy(shape, true) end
          dots = {}
        end
        local dot = ui.Item { anchors = { center_in = true }, width = 6, height = 6 }
        if field then
          dots[#dots + 1] = draw.box({ track = dot, operation = "smooth_union",
            fill_color = function() local p = P() return fade(p.window_fg, s.hovered() and 0.5 or (p.strong and 0.6 or 0.25)) end },
            sq and "none" or "full", sq and 0 or 3)
          ui.reparent(dots[#dots], field)
        end
        return ui.Item { anchors = { fill = true }, dot }
      end,
    })
  end

  S.stack_switcher = S.toggle_group
  --- AdwViewSwitcherSidebar: the views as a sidebar's rows.
  S.view_switcher_sidebar = S.sidebar_list

  --- AdwViewSwitcherBar: the view switcher along the bottom of a narrow
  --- window, on the header bar's ground with a hairline over it.
  function S.view_switcher_bar(t, spec)
    local slots = S.view_switcher(t, spec)
    ui.destroy(slots.background, true)
    slots.background = ui.Item { anchors = { fill = true },
      ui.Rect { anchors = { fill = true }, color = function() return P().headerbar_bg end },
      ui.Rect { anchors = { left = true, right = true, top = true }, height = 1,
        color = function() return P().headerbar_shade end } }
    return slots
  end

  --- AdwCarouselIndicatorLines: a short bar per page, the current one dark,
  --- the bar running to it.
  function S.carousel_indicator_lines(t, spec)
    local lr = PILL == "square" and 0 or 2
    local track = glide(t, function(x, y, w, h) return x + 2, y + h / 2 - 2, math.max(0, w - 4), 4 end)
    return delegated(spec, {
      background = nothing(),
      indicator = plate(track, lr, function() local p = P() return fade(p.window_fg, p.strong and 1 or 0.85) end, nil,
        { size = "small" }),
      item = function(_, _, s)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { left = true, right = true, vertical_center = true, left_margin = 2, right_margin = 2 },
            height = 4, size = "small", radius = lr,
            fill = function() local p = P() return fade(p.window_fg, p.strong and 0.6 or 0.25) end,
            states = { hover = function() return fade(P().window_fg, 0.5) end }, on = { hover = s.hovered },
            motion = { duration = 0 } } }
      end,
    })
  end

  --- Any other selection: each entry its label centred, the chosen one an
  --- accent disc with white ink.
  function S.Selection(t, spec)
    return {
      item = function(_, value, s)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true, margins = 2 }, size = "small",
            states = { hover = wash("hover"), selected = function() return P().accent_bg end },
            on = { hover = s.hovered, selected = s.current },
            focus = function() return t.visual_focus and s.current() end, border = { width = 0 },
            focus_color = focus_color },
          draw.text { anchors = { center_in = true }, text = label_of(value), font_size = theme.size.small,
            color = function() local p = P() return s.current() and p.accent_fg or p.window_fg end } }
      end,
    }
  end
end
