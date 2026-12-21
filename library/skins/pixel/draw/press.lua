-- The pixel skin's presses, halo's Pixel: buttons cut in grid steps on the
-- panel ground, edged in the strong line and raised on a hard shadow with
-- a bevel; the select tone and the ink's edge under the pointer, the ink
-- itself for a suggested action, every tone changing in held steps. A
-- press sinks a button a grid step into its shadow while its pressed tone
-- dithers in (draw.motion.press), and specks light round the pointer
-- (draw.motion.feedback). A switch is a block that steps across a sunk
-- trough, a check a stepped square that fills with a pixel tick, a radio a
-- pixel disc. Link buttons, menu rows and the tab button are the base
-- skin's, cut by the same tokens.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get = theme.P, draw.fade, draw.get
  local px = require("skins.pixel.parts")(theme, draw)
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption
  local tone, sink, GRID = px.held("tone"), px.held("sink"), px.GRID
  local black, white = morf.color("#000000"), morf.color("#ffffff")
  local function height(t) return (t.height and t.height > 0) and t.height or theme.control_height end

  local function kind_of(spec)
    if has(spec, "titlebutton") then return "title" end
    if has(spec, "osd") then return "osd" end
    if has(spec, "toast") then return "toast" end
    if has(spec, "suggested") or has(spec, "opaque") then return "filled" end
    if has(spec, "destructive") then return "bad" end
    if has(spec, "flat") then return "flat" end
    return "plain"
  end

  -- A button's ground by its kind, at rest, under the pointer ("hot"),
  -- pressed ("down") or checked ("on").
  local function ground(kind, spec, state)
    local p = P()
    if kind == "filled" then
      local g = has(spec, "opaque") and get(spec.color) or p.accent_fill
      if type(g) == "string" then g = morf.color(g) end
      if state == "down" then return g:mix(p.ink, 0.22) end
      return state == "hot" and g:mix(p.ink, 0.1) or g
    end
    if kind == "bad" then return fade(p.bad, state == "down" and 0.24 or (state == "hot" and 0.16 or 0.08)) end
    if kind == "osd" then return black:alpha(state == "down" and 0.9 or (state == "hot" and 0.78 or 0.65)) end
    if kind == "title" then return fade(p.ink, state == "down" and 0.24 or (state == "hot" and 0.14 or 0.06)) end
    if kind == "toast" then
      return fade(p.toast_fg or p.ink_inverse, state == "down" and 0.3 or (state == "hot" and 0.2 or 0.12))
    end
    if state == "on" then return p.accent_soft end
    if state == "down" then return (kind == "flat" and p.hover or p.accent_soft):mix(p.accent_fill, 0.12) end
    if state == "hot" then return kind == "flat" and p.hover or p.accent_soft end
    return kind == "flat" and fade(p.ink, 0) or p.surface_side
  end

  local function edge(kind, t)
    local p = P()
    if kind == "filled" then return p.strong and p.border or black:alpha(p.dark and 0.36 or 0.18) end
    if kind == "bad" then return fade(p.bad, 0.5) end
    if kind == "osd" or kind == "toast" or kind == "title" then return fade(p.ink, 0) end
    local hot = t.hovered or t.visual_focus or t.down
    if kind == "flat" then return hot and p.line_strong or fade(p.ink, 0) end
    return hot and p.accent_fill or p.line_strong
  end

  local function ink_of(kind, spec, t)
    local p = P()
    if kind == "filled" then return get(spec.ink) or p.accent_ink end
    if kind == "bad" then return p.bad_text end
    if kind == "osd" then return white end
    if kind == "toast" then return p.toast_fg or p.ink_inverse end
    if kind == "flat" or t.hovered or t.down then return p.accent_text end
    return get(spec.ink) or p.ink
  end

  local function plain_of(runs)
    local out = {}
    for _, run in ipairs(runs) do out[#out + 1] = type(run) == "table" and run.text or run end
    return table.concat(out)
  end

  -- The icon and label, or the child, a button shows.
  local function content_of(t, spec, ink)
    local ins = type(spec.insets) == "table" and spec.insets or {}
    local il, ir = ins.left or ins[1] or 0, ins.right or ins[3] or 0
    if spec.child then
      local child = spec.child
      if draw.set_content_ink then draw.set_content_ink(child, ink) end
      return ui.Item { width = spec.width or function() return (child.layout_width or 0) + 20 + il + ir end,
        height = function() return height(t) end,
        (il ~= 0 or ir ~= 0) and ui.Item { anchors = { fill = true, left_margin = il, right_margin = ir }, child }
          or child }
    end
    if spec.icon and not spec.label then
      return ui.Item { width = spec.width or function() return math.max(height(t), 34) end,
        height = function() return height(t) end,
        draw.icon(spec.icon, 16, ink, { anchors = { center_in = true } }) }
    end
    local shown, runs = spec.label, nil
    if spec.use_underline and type(spec.label) == "string" then
      runs = press.mnemonic(spec.label)
      shown = plain_of(runs)
    elseif spec.use_underline and spec.label ~= nil then
      runs = function()
        local s = tostring(get(spec.label) or "")
        return get(spec.use_underline) and press.mnemonic(s) or { s }
      end
      shown = function() return plain_of(runs()) end
    end
    return caption { width = spec.width, height = function() return height(t) end, gap = 6, left = 12 + il,
      right = 12 + ir, before = spec.icon and { draw.icon(spec.icon, 16, ink) } or {},
      measure = draw.text { text = shown or "", font_weight = 500, opacity = 0 },
      label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
      label = function(w)
        if runs then return draw.text { spans = runs, width = w, font_weight = 500, color = ink, elide = "right" } end
        return draw.text { text = shown or "", width = w, font_weight = 500, color = ink, elide = "right" }
      end }
  end

  --- GtkButton by its classes: a toggle button is one that stays checked;
  --- `corners` gives each corner's radius; `child` is drawn in place of
  --- the icon and label.
  local function button(t, spec, node)
    local kind = kind_of(spec)
    local raised = kind == "plain" or kind == "filled" or kind == "bad"
    local round = has(spec, "pill") or has(spec, "circular")
    local function ink() return ink_of(kind, spec, t) end
    local content = content_of(t, spec, ink)
    if spec.loading then
      local inner = content
      inner.opacity = function() return get(spec.loading) and 0 or 1 end
      content = ui.Item { width = spec.width or function() return inner.layout_width or 0 end,
        height = function() return height(t) end, inner,
        draw.motion.busy(16, ink, { anchors = { center_in = true },
          active = function() return get(spec.loading) == true end,
          visible = function() return get(spec.loading) == true end }) }
    end
    local corners
    if spec.corners ~= nil then
      corners = {}
      for i = 1, 4 do
        corners[i] = function()
          local c = get(spec.corners)
          return type(c) == "table" and (c[i] or 0) or theme.radius.small
        end
      end
    end
    local checks = kind == "plain" or kind == "flat"
    local props = { anchors = { fill = true }, t = t, control = node, size = round and "full" or "small",
      radius = corners, fill = function() return ground(kind, spec, "rest") end, fill_motion = tone, focus = true,
      states = { hover = function() return ground(kind, spec, "hot") end,
        checked = checks and function() return ground(kind, spec, "on") end or nil },
      border = { width = (kind == "osd" or kind == "toast") and 0 or 1, color = function() return edge(kind, t) end },
      behavior = { stroke_color = tone } }
    if kind == "title" then
      props.anchors, props.width, props.height, props.size = { center_in = true }, 24, 24, "small"
      props.states.press = function() return ground(kind, spec, "down") end
      return { background = draw.surface(props), content = content }
    end
    if raised then
      props.depth = { px.shadow(function() return not t.down end), px.foot() }
      props.behavior.shadow_color = sink
      px.light(props)
    end
    local function radius()
      if corners then return 0 end
      return round and math.min(height(t) / 2, draw.corner("full").radius) or draw.corner("small").radius
    end
    local function down() return ground(kind, spec, "down") end
    local function up() return ground(kind, spec, "rest") end
    local background = ui.Item { anchors = { fill = true },
      translate_y = raised and function() return t.down and GRID or 0 end or 0,
      behavior = raised and { translate_y = sink } or nil,
      draw.surface(props), draw.motion.press(t, radius, down, up) }
    if raised then
      local inner = content
      content = ui.Item { width = function() return inner.layout_width or 0 end,
        height = function() return inner.layout_height or height(t) end,
        translate_y = function() return t.down and GRID or 0 end, behavior = { translate_y = sink }, inner }
    end
    local feedback = function()
      local p = P()
      if kind == "filled" then return p.accent_ink end
      if kind == "bad" then return p.bad end
      if kind == "osd" or kind == "toast" then return white end
      return p.accent_fill
    end
    return { background = background, content = content,
      badge = function() return draw.motion.feedback(t, { ink = feedback, press = false }) end }
  end

  --- GtkSwitch: a block that steps across a sunk trough edged in the
  --- strong line, the ink's while on.
  local function switch(t)
    local TW, TH, K = 44, 24, 16
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local function on() return t.checked ~= (t.mirrored == true) end
    local knob = { size = "small", width = K, height = K, fill_motion = tone,
      x = function() return ox() + (on() and (TW - K - 4) or 4) end, y = function() return oy() + (TH - K) / 2 end,
      fill = function() local p = P() return t.checked and p.accent_ink or p.line_strong end,
      depth = { px.shadow(nil), px.foot() }, behavior = { x = px.held("travel") } }
    return {
      background = draw.surface { x = ox, y = oy, width = TW, height = TH, size = "small", t = t, fill_motion = tone,
        fill = function() local p = P() return p.field or p.surface_side end,
        states = { hover = function() return P().accent_soft end, checked = function()
          local p = P()
          return t.hovered and p.accent_fill:mix(p.ink, 0.1) or p.accent_fill
        end },
        border = { color = function() local p = P() return t.checked and p.accent_fill or p.line_strong end },
        depth = px.foot(true) },
      indicator = ui.Item { anchors = { fill = true }, draw.surface(px.light(knob)) },
      badge = draw.ring(t, theme.radius.small, "small"),
    }
  end

  --- GtkCheckButton: a stepped square edged in the strong line that fills
  --- with the ink in held steps and shows a pixel tick (a dash when
  --- partial); in a `group`, a radio's pixel disc and block.
  local function check_button(t, spec)
    local radio = spec.group ~= nil
    local S0 = 18
    local function on() return t.checked or (not radio and t.partial) end
    local mark
    if radio then
      mark = draw.surface { anchors = { center_in = true }, width = 6, height = 6, size = "none",
        fill = function() return P().accent_ink end,
        opacity = function() return t.checked and 1 or 0 end, behavior = { opacity = tone } }
    else
      mark = draw.icon(function() return t.partial and "remove" or "check" end, 12, function() return P().accent_ink end,
        { anchors = { center_in = true }, opacity = function() return on() and 1 or 0 end,
          behavior = { opacity = tone } })
    end
    local box = draw.surface { x = 3, width = S0, height = S0, size = radio and "full" or "small", t = t,
      y = function() return math.floor((((t.height and t.height > 0) and t.height or 24) - S0) / 2) end,
      fill = function() return fade(P().ink, 0) end, fill_motion = tone,
      states = { hover = function() return P().accent_soft end, checked = function() return P().accent_fill end },
      on = { checked = on },
      border = { width = GRID, color = function() local p = P() return (on() or t.hovered) and p.accent_fill or p.line_strong end },
      depth = px.foot(true), mark }
    local slots = { background = box, badge = draw.ring(t, draw.corner(radio and "full" or "small").radius, radio and "full" or "small") }
    if spec.label then
      slots.content = ui.Row { gap = 6, align = "center", ui.Item { width = 24, height = 24 },
        draw.text { text = spec.label, elide = "right" } }
    end
    return slots
  end

  local DRAW = { switch = switch, check_button = check_button, button = button, toggle_button = button }

  function S.Press(t, spec, node)
    local look = DRAW[spec.widget or "button"]
    if look then return look(t, spec, node) end
    return parent(t, spec, node)
  end
end
