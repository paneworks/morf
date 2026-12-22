-- The pixel skin's presses: a button is a key -- a face in the strong line,
-- standing on a foot one cell deep, that sinks onto it as it is pressed --
-- the accent's for a suggested action, the warning red's for a destructive
-- one; a flat button is only its label until the pointer is on it, and one
-- that stays checked fills with the accent. A switch is a block that jumps
-- across its trough, a check a box that fills with the accent under a tick,
-- a radio the same with a block. Link buttons, menu rows and the tab button
-- are the base skin's, cut by the same tokens.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get = theme.P, draw.fade, draw.get
  local px = require("skins.pixel.parts")(theme, draw)
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption
  local tone, GRID = px.held("tone"), px.GRID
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
    if kind == "filled" or kind == "bad" or state == "on" then
      local g = kind == "bad" and p.bad or (kind == "filled" and has(spec, "opaque") and get(spec.color)) or p.accent_fill
      if type(g) == "string" then g = morf.color(g) end
      if state == "down" then return g:mix(black, 0.2) end
      return state == "hot" and g:mix(white, p.dark and 0.2 or 0.14) or g
    end
    if kind == "osd" then return black:alpha(state == "down" and 0.95 or (state == "hot" and 0.85 or 0.7)) end
    if kind == "toast" then
      return fade(p.toast_fg or p.ink_inverse, state == "down" and 0.4 or (state == "hot" and 0.28 or 0.16))
    end
    if kind == "flat" or kind == "title" then
      return fade(p.ink, state == "down" and 0.2 or (state == "hot" and 0.1 or 0))
    end
    local face = p.surface_raised
    if state == "down" then return face:mix(p.ink, 0.16) end
    return state == "hot" and face:mix(p.ink, p.dark and 0.1 or 0.07) or face
  end

  -- The line round a button: the strong one, or on a dark ground round a
  -- coloured one a deep tone of its own colour.
  local function edge(kind, spec)
    local p = P()
    if kind == "osd" or kind == "toast" or kind == "title" or kind == "flat" then return fade(p.ink, 0) end
    if kind == "plain" or not p.dark or p.strong then return px.line() end
    return ground(kind, spec, "rest"):mix(black, 0.55)
  end

  -- Whether `corners` are those of the second of two halves: square where
  -- it meets the first.
  local function joined(corners)
    local c = get(corners)
    return type(c) == "table" and (c[1] or 0) == 0 and (c[4] or 0) == 0 and (c[2] or 0) > 0
  end

  local function ink_of(kind, spec, t)
    local p = P()
    if kind == "bad" then return p.bad_ink end
    if kind == "osd" then return white end
    if kind == "toast" then return p.toast_fg or p.ink_inverse end
    if kind == "filled" then return get(spec.ink) or p.accent_ink end
    if t.checked and (kind == "plain" or kind == "flat") then return p.accent_ink end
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
      return ui.Item { width = spec.width or function() return math.max(height(t), 36) end,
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
    return caption { width = spec.width, height = function() return height(t) end, gap = 6,
      left = (spec.icon and 10 or 14) + il, right = 14 + ir, before = spec.icon and { draw.icon(spec.icon, 20, ink) } or {},
      measure = draw.text { text = shown or "", opacity = 0 },
      label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
      label = function(w)
        if runs then return draw.text { spans = runs, width = w, color = ink, elide = "right" } end
        return draw.text { text = shown or "", width = w, color = ink, elide = "right" }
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
    local function down()
      local g = ground(kind, spec, (checks and t.checked) and "on" or "down")
      return checks and t.checked and g:mix(black, 0.2) or g
    end
    local filled = kind == "filled" or kind == "bad"
    local props = { anchors = { fill = true }, t = t, control = node, size = round and "medium" or "small",
      radius = corners, fill = function() return ground(kind, spec, "rest") end, fill_motion = tone, focus = true,
      focus_color = function() local p = P() return filled and p.ink or p.focus end,
      focus_width = filled and 2 * GRID or GRID,
      states = { hover = function() return ground(kind, spec, "hot") end,
        checked = checks and function() return ground(kind, spec, "on") end or nil, press = down },
      border = { width = raised and GRID or 0, color = function() return edge(kind, spec) end } }
    if kind == "title" then
      props.anchors, props.width, props.height, props.size = { center_in = true }, 28, 28, "small"
      return { background = draw.surface(props), content = content }
    end
    -- Two halves share the line between them.
    if raised and spec.corners ~= nil then
      props.anchors.left_margin = joined(spec.corners) and -GRID or 0
    end
    if not raised then return { background = draw.surface(props), content = content } end
    local function sunk() return t.down == true or t.checked == true end
    props.depth = px.foot(sunk, filled and 0.4 or nil)
    local inner = content
    return { background = draw.surface(props), content = ui.Item {
      width = function() return inner.layout_width or 0 end, height = function() return inner.layout_height or height(t) end,
      translate_y = function() return sunk() and GRID / 2 or -GRID / 2 end, inner } }
  end

  --- GtkSwitch: a block in the strong line that jumps across its trough,
  --- which fills with the accent while on.
  local function switch(t)
    local TW, TH, K = 46, 24, 22
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local function on() return t.checked ~= (t.mirrored == true) end
    return {
      background = draw.surface { x = ox, y = oy, width = TW, height = TH, size = "small", t = t, fill_motion = tone,
        fill = function() return P().track end,
        states = { hover = function() local p = P() return p.track:mix(p.ink, 0.1) end, checked = function()
          local p = P()
          return t.hovered and p.accent_fill:mix(white, 0.14) or p.accent_fill
        end },
        border = { color = px.line }, depth = px.foot(true, 0.2) },
      indicator = ui.Item { anchors = { fill = true },
        draw.surface { width = K, height = TH, size = "small", y = oy,
          x = function() return ox() + (on() and TW - K or 0) end, fill = function() return P().knob end,
          border = { color = px.line }, depth = px.foot(function() return t.down == true end),
          behavior = { x = px.held("travel") } } },
      badge = draw.ring(t, theme.radius.small, "small"),
    }
  end

  --- GtkCheckButton: a box in the strong line that fills with the accent
  --- and shows a tick (a dash when partial); in a `group`, a radio's block.
  local function check_button(t, spec)
    local radio = spec.group ~= nil
    local S0 = 20
    local function on() return t.checked or (not radio and t.partial) end
    local function ink() return P().accent_ink end
    local mark
    if radio then
      mark = draw.surface { anchors = { center_in = true }, width = 8, height = 8, size = "small", fill = ink,
        visible = function() return t.checked == true end }
    else
      mark = draw.icon(function() return t.partial and "remove" or "check" end, 20, ink,
        { anchors = { center_in = true }, visible = function() return on() == true end })
    end
    local size = radio and "full" or "small"
    local box = draw.surface { x = 2, width = S0, height = S0, size = size, t = t,
      y = function() return math.floor((((t.height and t.height > 0) and t.height or 24) - S0) / 2) end,
      fill = function() return P().field end, fill_motion = tone,
      states = { hover = function() local p = P() return p.field:mix(p.ink, 0.1) end,
        checked = function()
          local p = P()
          return t.hovered and p.accent_fill:mix(white, 0.14) or p.accent_fill
        end },
      on = { checked = on }, border = { color = px.line }, mark }
    local slots = { background = box, badge = draw.ring(t, draw.corner(size).radius, size) }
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
