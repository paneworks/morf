-- The material skin's buttons, halo's Material You: pills with a tonal
-- ground the ink is laid over under the pointer (the state layer), the
-- pressed tone rippling out from the press, and the shape giving as it is
-- pressed: its corners closing to 6 px and the whole scaling to .97 on the
-- spatial spring. Every other press is the parent's, rippling (feedback).
local morf = require("morf")
local ui = require("morf.ui")

local SPATIAL = { 0.38, 1.21, 0.22, 1 }
local STANDARD = { 0.2, 0, 0, 1 }
local WHITE = morf.color("#ffffff")

local function sheen(base, amount)
  local c = type(base) == "string" and morf.color(base) or base
  if not c or (c.a or 1) < 0.05 then return {} end
  local top = amount and amount > 0 and c:mix(WHITE, amount) or c
  return { angle = 180, stops = { { top, 0 }, { c, 1 } } }
end

return function(S, theme, draw)
  local parent = S.Press
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local R = theme.radius
  local H = (theme.extra or {}).halo or {}
  local press = require("lib.kit.archetypes.press")
  local has, caption = press.has, press.caption

  local function height(t, spec)
    if t.height and t.height > 0 then return t.height end
    local sh = spec and get(spec.height)
    if type(sh) == "number" and sh > 0 then return sh end
    return theme.control_height
  end
  local function spring(ms) return { duration = ms, easing = SPATIAL } end
  local function standard(ms) return { duration = ms, easing = STANDARD } end

  local KEYS = { "tl", "tr", "br", "bl" }
  local function inset_lr(v)
    if type(v) == "table" then return v.left or v[1] or 0, v.right or v[3] or 0 end
    if type(v) == "number" then return v, v end
    return 0, 0
  end
  local function plain_of(runs)
    local out = {}
    for _, run in ipairs(runs) do out[#out + 1] = type(run) == "table" and run.text or run end
    return table.concat(out)
  end
  local function corner_at(corners, fallback, idx)
    return function()
      local c = get(corners)
      if type(c) ~= "table" then return fallback() end
      local v = c[KEYS[idx]]
      if v == nil then v = c[idx] end
      if v == nil then return fallback() end
      return get(v)
    end
  end
  local function focus_ring(t, full, corners)
    if not corners then return ring(t, full) end
    return function()
      return ui.Rect { anchors = { fill = true }, z = 50, color = "transparent",
        top_left_radius = corners[1], top_right_radius = corners[2],
        bottom_right_radius = corners[3], bottom_left_radius = corners[4],
        border_width = 2, border_color = function() local p = P() return p.strong and p.focus or fade(p.focus, 0.6) end,
        visible = function() return t.visual_focus end }
    end
  end

  -- What a button wears at rest: its ground, its edge and its ink.
  local function rest(p, spec, on)
    if has(spec, "toast") then
      local ink = (has(spec, "flat") or p.strong) and p.ink_inverse or (p.inverse_primary or p.accent_text)
      return fade(ink, 0), fade(ink, 0), ink
    end
    if has(spec, "opaque") then return get(spec.color) or p.accent_fill, on and p.ink or fade(p.ink, 0), p.accent_ink end
    if has(spec, "suggested") or (on and not has(spec, "flat")) then return p.accent_fill, p.accent_fill, p.accent_ink end
    if has(spec, "destructive") then return fade(p.bad, 0.12), fade(p.bad, 0), p.bad_text end
    if on then return p.accent_soft, p.line_strong, p.accent_soft_ink end
    if has(spec, "flat") then return fade(p.ink, 0), fade(p.ink, 0), p.accent_text end
    if has(spec, "raised") then return p.field or p.surface_side, fade(p.ink, 0), p.ink end
    return p.accent_soft, fade(p.ink, 0), p.accent_soft_ink
  end

  -- The same with the state layer: the ink over the ground, 8 % under the
  -- pointer and 18 % pressed.
  local function look(t, spec, pressed)
    local p = P()
    local hot, down = t.hovered or t.visual_focus, t.down
    if pressed ~= nil then down = pressed end
    local g, e, i = rest(p, spec, t.checked == true)
    if not (hot or down) then return g, e, i end
    return g:mix(i, down and 0.18 or 0.08), e, i
  end

  local function button(t, spec)
    local function full()
      local h = height(t, spec)
      if has(spec, "circular") then return h / 2 end
      if h > 64 then return R.large end
      return h / 2
    end
    local function down_now() return t.down and t.enabled ~= false and not theme.reduced end
    local function radius() return down_now() and 6 or full() end
    local rest_corners, live_corners
    if spec.corners ~= nil then
      rest_corners, live_corners = {}, {}
      for i = 1, 4 do
        local r = corner_at(spec.corners, full, i)
        rest_corners[i] = r
        live_corners[i] = function() local v = r() return down_now() and math.min(v, 6) or v end
      end
    end
    local function ground() local g = look(t, spec, false) return g end
    local function edge() local _, e = look(t, spec) return e end
    local function ink() local _, _, i = look(t, spec) return i end
    local function give() return down_now() and 0.97 or 1 end
    local weight = H.weight or 600
    local il, ir = inset_lr(spec.insets)
    local content
    if spec.child then
      local child = spec.child
      if draw.set_content_ink then draw.set_content_ink(child, ink) end
      content = ui.Item {
        width = spec.width or function() return (child.layout_width or 0) + 20 + il + ir end,
        height = function() return height(t, spec) end,
        (il ~= 0 or ir ~= 0) and ui.Item { anchors = { fill = true, left_margin = il, right_margin = ir }, child } or child,
      }
    elseif spec.icon and not spec.label then
      local glyph = draw.icon(spec.icon, 16, ink, { anchors = { center_in = true } })
      content = ui.Item {
        width = spec.width or function() return math.max(height(t, spec), 34) end,
        height = function() return height(t, spec) end,
        glyph,
      }
    else
      local shown, runs = spec.label, nil
      if spec.use_underline then
        if type(spec.label) == "function" or type(spec.use_underline) == "function" then
          runs = function()
            local s = tostring(get(spec.label) or "")
            return get(spec.use_underline) and press.mnemonic(s) or { s }
          end
          shown = function()
            local s = tostring(get(spec.label) or "")
            return get(spec.use_underline) and plain_of(press.mnemonic(s)) or s
          end
        elseif type(spec.label) == "string" then
          runs = press.mnemonic(spec.label)
          shown = plain_of(runs)
        end
      end
      local pad = has(spec, "toast") and 12 or 16
      content = caption { width = spec.width, height = function() return height(t, spec) end, gap = 6,
        left = pad + il, right = pad + ir,
        before = spec.icon and { draw.icon(spec.icon, 14, ink) } or {},
        measure = draw.text { text = shown or "", font_weight = weight, opacity = 0 },
        label_visible = function() local s = get(spec.label) return s ~= nil and s ~= "" end,
        label = function(w)
          if runs then return draw.text { spans = runs, width = w, font_weight = weight, color = ink, elide = "right" } end
          return draw.text { text = spec.label or "", width = w, font_weight = weight, color = ink, elide = "right" }
        end }
    end
    if spec.loading then
      local inner = content
      inner.opacity = function() return get(spec.loading) and 0 or 1 end
      content = ui.Item {
        width = spec.width or function() return inner.layout_width or 0 end,
        height = function() return height(t, spec) end,
        inner,
        draw.motion.busy(16, ink, { anchors = { center_in = true },
          active = function() return get(spec.loading) == true end,
          visible = function() return get(spec.loading) == true end }),
      }
    end
    content.transform_origin_x, content.transform_origin_y = 0.5, 0.5
    local scaling, was_down
    morf.effect("material.button.give." .. tostring(content), function()
      local down = down_now()
      if was_down == nil then
        was_down = down
        content.scale = down and 0.97 or 1
        return
      end
      if down == was_down then return end
      was_down = down
      if scaling then scaling:stop() scaling = nil end
      if theme.reduced then content.scale = down and 0.97 or 1 return end
      scaling = morf.animation.play { { node = content, property = "scale", to = down and 0.97 or 1,
        duration = 240, easing = SPATIAL }, on_finished = function() scaling = nil end }
    end, { owner = content })
    local filled = not has(spec, "flat") and not has(spec, "toast")
    local function is_primary()
      return has(spec, "suggested") or has(spec, "opaque") or (t.checked == true and not has(spec, "flat"))
    end
    local function outer_edge()
      if has(spec, "opaque") then return edge() end
      if not filled then return morf.color("#00000000") end
      local p = P()
      if p.strong then return p.border end
      return morf.color("#000000"):alpha(p.dark and 0.20 or 0.08)
    end
    local function inner_rim_color()
      local p = P()
      if p.strong or not filled then return morf.color("#00000000") end
      if is_primary() then return morf.color("#ffffff"):alpha(p.dark and 0.12 or 0.24) end
      return morf.color("#ffffff"):alpha(p.dark and 0.06 or 0.45)
    end
    local function plate_gradient()
      if P().strong or not filled then return {} end
      return sheen(ground(), is_primary() and 0.035 or 0)
    end
    local pour = draw.motion.press(t, live_corners and function() return 0 end or radius,
      function() local g = look(t, spec, true) return g end, ground)
    local plate, background
    if live_corners then
      local inner_rim = filled and ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 2,
        top_left_radius = function() return math.max(0, live_corners[1]() - 1) end,
        top_right_radius = function() return math.max(0, live_corners[2]() - 1) end,
        bottom_right_radius = function() return math.max(0, live_corners[3]() - 1) end,
        bottom_left_radius = function() return math.max(0, live_corners[4]() - 1) end,
        color = "transparent", border_width = 1, border_color = inner_rim_color,
        behavior = { top_left_radius = spring(320), top_right_radius = spring(320),
          bottom_right_radius = spring(320), bottom_left_radius = spring(320),
          border_color = standard(200) },
      } or nil
      plate = ui.Rect { anchors = { fill = true }, clip = true,
        top_left_radius = live_corners[1], top_right_radius = live_corners[2],
        bottom_right_radius = live_corners[3], bottom_left_radius = live_corners[4],
        color = ground, gradient = plate_gradient, border_width = filled and 1 or 0, border_color = outer_edge,
        behavior = { top_left_radius = spring(320), top_right_radius = spring(320),
          bottom_right_radius = spring(320), bottom_left_radius = spring(320),
          color = standard(200), gradient = standard(200), border_color = standard(200) },
        pour, inner_rim }
      background = ui.Item { anchors = { fill = true }, transform_origin_x = 0.5, transform_origin_y = 0.5,
        scale = give, behavior = { scale = spring(240) }, plate }
    else
      local inner_rim = filled and ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 2,
        radius = function() return math.max(0, radius() - 1) end,
        color = "transparent", border_width = 1, border_color = inner_rim_color,
        behavior = { radius = spring(320), border_color = standard(200) },
      } or nil
      plate = ui.Rect { anchors = { fill = true }, radius = radius, color = ground, gradient = plate_gradient,
        border_width = filled and 1 or 0, border_color = outer_edge,
        behavior = { radius = spring(320), color = standard(200), gradient = standard(200), border_color = standard(200) } }
      background = ui.Item { anchors = { fill = true }, transform_origin_x = 0.5, transform_origin_y = 0.5,
        scale = give, behavior = { scale = spring(240) }, plate, pour, inner_rim }
    end
    return { background = background, content = content, indicator = focus_ring(t, full, rest_corners) }
  end

  --- Material 3 switch: 52 x 32 pill track, outlined off with a 16 px thumb,
  --- accent-filled on with a 24 px thumb.
  local function switch(t)
    local TW, TH = 52, 32
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local move = theme.reduced and { duration = 0 } or spring(280)
    local tone = theme.reduced and { duration = 0 } or standard(200)
    local function on() return t.checked == true end
    local function right() return on() ~= (t.mirrored == true) end
    local function size() return on() and 24 or 16 end
    local function thumb_color()
      local p = P()
      if on() then return p.accent_ink end
      return t.hovered and p.ink or p.ink_dim
    end
    local thumb = ui.Rect {
      x = function()
        local s = size()
        local inset = (TH - s) / 2
        return ox() + (right() and (TW - s - inset) or inset)
      end,
      y = function() return oy() + (TH - size()) / 2 end,
      width = size, height = size, radius = function() return size() / 2 end,
      color = thumb_color,
      gradient = function()
        if P().strong then return {} end
        return sheen(thumb_color(), 0.06)
      end,
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        return morf.color("#000000"):alpha(p.dark and 0.18 or 0.10)
      end,
      shadow_color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.36 or 0.20)
      end,
      shadow_blur = 4,
      shadow_offset_y = 1.5,
      behavior = { x = move, y = move, width = move, height = move, radius = move, color = tone, gradient = tone },
      ui.Rect {
        anchors = { fill = true, margins = 1 },
        radius = function() return math.max(0, size() / 2 - 1) end,
        color = "transparent", border_width = 1,
        border_color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          if on() then return morf.color("#ffffff"):alpha(p.dark and 0.16 or 0.52) end
          return morf.color("#ffffff"):alpha(p.dark and 0.22 or 0.45)
        end,
        behavior = { radius = move, border_color = tone },
      },
    }
    local trough = ui.Rect { x = ox, y = oy, width = TW, height = TH, radius = TH / 2,
      color = function()
        local p = P()
        if on() then return t.hovered and p.accent_fill:mix(p.accent_ink, 0.08) or p.accent_fill end
        local base = p.highest or p.surface_side
        return t.hovered and base:mix(p.ink, 0.08) or base
      end,
      border_width = function() return on() and 1 or 2 end,
      border_color = function()
        local p = P()
        if on() then
          if p.strong then return p.accent_fill end
          return morf.color("#000000"):alpha(p.dark and 0.20 or 0.10)
        end
        return p.strong and p.ink or p.ink_dim
      end,
      behavior = { color = tone, border_color = tone },
      ui.Rect {
        anchors = { fill = true, margins = 2 }, radius = TH / 2 - 2,
        color = "transparent", clip = true,
        ui.Rect {
          anchors = { left = true, right = true, top = true }, height = 1,
          color = function()
            local p = P()
            if p.strong then return morf.color("#00000000") end
            return morf.color("#000000"):alpha(p.dark and 0.22 or 0.12)
          end,
        },
        ui.Rect {
          anchors = { left = true, right = true, bottom = true }, height = 1,
          color = function()
            local p = P()
            if p.strong then return morf.color("#00000000") end
            return morf.color("#ffffff"):alpha(p.dark and 0.07 or 0.40)
          end,
        },
      },
    }
    return {
      background = trough,
      indicator = ui.Item { anchors = { fill = true }, thumb },
      badge = ring(t, TH / 2),
    }
  end

  function S.Press(t, spec)
    if spec.widget == "switch" then return switch(t) end
    if spec.widget == nil or spec.widget == "button" or spec.widget == "toggle_button" then
      if not has(spec, "osd") and not has(spec, "titlebutton") then return button(t, spec) end
    end
    return require("lib.kit.feedback").badge(t, parent(t, spec), draw.motion)
  end
end
