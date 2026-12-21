-- The pixel skin's desktop shell, part two: an on-screen display on a card
-- with its icon in the ink, its level in lit blocks and a three-digit reading,
-- quick-settings tiles that sink into their hard shadow, the password
-- form's sunk field that shakes in grid steps when refused, avatars cut to
-- a disc in grid steps with their colours in held bands, the greeter's
-- users framed in stepped squares, a backdrop whose scrim steps in, and an
-- on-screen keyboard of keys that sink into their shadow as they are hit.
-- Every ground and mark is a field.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local px = require("skins.pixel.parts")(theme, draw)
  local X = theme.extra or {}
  local MT = X.meter or {}
  local tone, sink, GRID = px.held("tone"), px.held("sink"), px.GRID

  local function ink() return P().ink end
  local function dim() local p = P() return p.ink_dim or fade(p.ink, 0.65) end
  local function accent() return P().accent_fill end
  local function empty() return ui.Item { anchors = { fill = true } } end

  -- A node that shakes sideways a grid step at a time each time `count()`
  -- goes up, in the tap motion's held steps.
  local function shake(node, count)
    local last = count()
    morf.effect("pixel.shake." .. tostring(node), function()
      local now = count()
      if now == last then return end
      last = now
      local tap = px.held("tap")
      if tap.duration <= 0 or now == 0 then return end
      local keys = {}
      for i, v in ipairs { -2 * GRID, 2 * GRID, -GRID, GRID, 0 } do keys[i] = { at = (i - 1) / 4, value = v } end
      morf.animation.play { { node = node, property = "translate_x", duration = tap.duration, easing = tap.easing,
        keyframes = keys } }
    end, { owner = node })
    return node
  end

  -- The icon for a kind of level.
  local ICONS = { volume = { "volume_up", "volume_off" }, brightness = { "brightness_medium", "brightness_low" },
    microphone = { "mic", "mic_off" }, keyboard_brightness = { "keyboard", "keyboard" } }
  local LEFT, RIGHT = 52, 56
  local block, gap = MT.block or 6, MT.gap or 2
  local function rail(node) return math.max(0, (node.layout_width or 0) - LEFT - RIGHT) end
  local function span(w) local n = math.floor((w + gap) / (block + gap)) return n > 0 and n * (block + gap) - gap or 0 end

  S.Osd = {
    background = function() return px.ground("card", { z = 0 }) end,
    icon = function(t, spec)
      local function name()
        if type(spec.icon) == "function" then return spec.icon(t.kind, t.muted) end
        if spec.icon then return spec.icon end
        local pair = ICONS[t.kind] or { t.kind, t.kind }
        return pair[t.muted and 2 or 1]
      end
      return draw.icon(name, 16, ink, { anchors = { left = true, vertical_center = true, left_margin = 20 } })
    end,
    track = function(t, spec, node)
      return px.row { anchors = { left = true, vertical_center = true, left_margin = LEFT },
        width = function() return span(rail(node)) end, block = block, gap = gap,
        color = function() return fade(P().ink, 0.16) end }
    end,
    fill = function(t, spec, node)
      return px.row { anchors = { left = true, vertical_center = true, left_margin = LEFT }, z = 1, block = block,
        gap = gap, width = function() return span(rail(node) * t.fraction + gap) end,
        color = function()
          local p = P()
          if t.over then return p.warn end
          return t.muted and fade(p.ink, 0.4) or p.accent_fill
        end }
    end,
    value_label = function(t)
      return draw.text { anchors = { right = true, vertical_center = true, right_margin = 14 }, width = 40,
        horizontal_alignment = "right", font_size = theme.size.small, color = dim,
        text = function() return ("%03d"):format(math.floor(t.level * 100 + 0.5)) end }
    end,
    content = empty,
  }

  local function tile_ink(t) return function() local p = P() return t.active and p.accent_text or p.ink end end
  S.QuickTile = {
    background = function(t)
      local area = setmetatable({}, { __index = function(_, k)
        if k == "hovered" then return t.hovered end
        if k == "pressed" then return t.down end
      end })
      return S.shell_tile { on = function() return t.active end, area = area, z = 0 }
    end,
    indicator = function(t, spec)
      return draw.surface { anchors = { right = true, top = true, bottom = true, right_margin = spec.detail_width or 40,
        top_margin = 14, bottom_margin = 14 }, width = 1, size = "none", visible = function() return t.has_detail end,
        fill = function() return fade(tile_ink(t)(), 0.3) end }
    end,
    icon = function(t, spec)
      return draw.icon(spec.icon or "toggle_on", 16, tile_ink(t), { anchors = { left = true, vertical_center = true,
        left_margin = 16 } })
    end,
    label = function(t, spec)
      local right = 12 + (spec.has_detail and (spec.detail_width or 40) or 0)
      return ui.Column { anchors = { left = true, right = true, vertical_center = true, left_margin = 44,
          right_margin = right }, gap = 0,
        draw.text { text = spec.title or "", font_weight = 700, font_size = theme.size.small, color = tile_ink(t),
          elide = "right" },
        spec.subtitle and draw.text { text = spec.subtitle, font_size = theme.size.small, elide = "right",
          color = function() return fade(tile_ink(t)(), 0.75) end } or ui.Item {} }
    end,
    detail = function(t, spec)
      local w = spec.detail_width or 40
      return ui.Item { anchors = { right = true, top = true, bottom = true }, width = w,
        visible = function() return t.has_detail end,
        draw.surface { anchors = { fill = true, margins = 6 }, size = "small", fill_motion = tone,
          fill = function() return fade(tile_ink(t)(), t.detail_hovered and 0.12 or 0) end },
        draw.icon(function() return t.detail_open and "expand_more" or "chevron_right" end, 12, tile_ink(t),
          { anchors = { center_in = true } }) }
    end,
    content = empty,
  }

  local function inside(spec, size)
    local pad, high = spec.padding or 12, spec.field_height or 40
    return { right = true, top = true, right_margin = pad + 10, top_margin = pad + (high - size) / 2 }
  end
  S.AuthForm = {
    background = function(t, spec)
      if spec.widget == "auth_dialog" then return px.ground("float") end
      return empty()
    end,
    field = function(t, spec)
      local pad = spec.padding or 12
      return shake(px.ground("sunk", { anchors = { left = true, right = true, top = true, left_margin = pad,
          right_margin = pad, top_margin = pad }, height = spec.field_height or 40,
        border = { width = function() return t.phase == "failed" and GRID or 1 end, color = function()
          local p = P()
          return t.phase == "failed" and p.bad or p.line_strong
        end } }), function() return t.shake end)
    end,
    dot = function()
      return function()
        return draw.surface { anchors = { fill = true }, size = "none", fill = ink }
      end
    end,
    spinner = function(t, spec)
      local node = (draw.skins or S).spinner { size = 16 }
      node.visible = function() return t.phase == "pending" end
      return ui.Item { anchors = inside(spec, 16), width = 16, height = 16, z = 2, node }
    end,
    error = function(t, spec)
      local pad = spec.padding or 12
      return draw.text { anchors = { left = true, right = true, bottom = true, left_margin = pad, right_margin = pad },
        height = 20, font_size = theme.size.small, elide = "right", color = function() return P().bad_text end,
        text = function()
          if t.phase == "locked" then return t.error ~= "" and t.error or "Too many attempts" end
          return t.error
        end }
    end,
    fingerprint = function(t, spec)
      return draw.icon("fingerprint", 16, function()
        local p = P()
        if t.finger == "matched" then return p.good end
        if t.finger == "no_match" then return p.bad end
        if t.finger == "scanning" then return accent() end
        return fade(p.ink, 0.5)
      end, { anchors = inside(spec, 20), z = 2, visible = function() return t.fingerprint and t.phase ~= "pending" end })
    end,
    content = empty,
  }

  local avatar = S.avatar
  --- An avatar as base's, cut to a disc in grid steps (its picture too) and
  --- its two colours in three held bands.
  function S.avatar(spec)
    local function tones()
      local c = draw.avatar_colors[draw.avatar_color(tostring(get(spec.text) or ""))]
      local a, b = morf.color(c[1]), morf.color(c[2])
      return a, a:mix(b, 0.5), b
    end
    return avatar(spec, {
      gradient = function()
        local a, m, b = tones()
        return { angle = 180, stops = { a, { a, 0.34 }, { m, 0.34 }, { m, 0.67 }, { b, 0.67 }, b } }
      end,
      mask = ui.Sdf { fill_color = "#ffffff", edge = "grid", edge_grid = GRID,
        ui.SdfShape { shape = "circle", anchors = { fill = true } } } })
  end

  S.Greeter = {
    background = empty,
    user = function(t, spec)
      local size = spec.user_size or 96
      local face = math.floor(size * 0.66)
      return function(_, entry, s)
        local name = tostring(entry.name or entry.real_name or "")
        return ui.Column { anchors = { horizontal_center = true }, gap = 6, align = "center",
          draw.surface { width = face + 8, height = face + 8, size = "medium", fill_motion = tone,
            border = { width = GRID, color = function() return s.current() and accent() or fade(P().ink, 0) end },
            depth = px.shadow(s.current),
            (draw.skins or S).avatar { text = name, size = face, custom_image = entry.avatar,
              anchors = { center_in = true } } },
          draw.text { text = name, font_weight = function() return s.current() and 700 or 400 end, elide = "right" } }
      end
    end,
    session = function(t)
      return ui.Row { anchors = { center_in = true }, gap = 6, align = "center",
        draw.icon("desktop_windows", 16, dim),
        draw.text { text = function() return t.session_name end, color = dim, font_size = theme.size.small },
        draw.icon("expand_more", 16, dim) }
    end,
    content = empty,
  }

  local backdrop = S.Backdrop
  S.Backdrop = {
    background = function(t, spec)
      return draw.surface { anchors = { fill = true }, size = "none",
        fill = function() return get(spec.color) or P().window_bg end }
    end,
    image = backdrop.image,
    scrim = function(t)
      return draw.surface { anchors = { fill = true }, z = 1, size = "none", fill_motion = tone,
        fill = function() return morf.color("#000000"):alpha(math.floor(t.dim * 8 + 0.5) / 8) end }
    end,
    content = function() return ui.Item { anchors = { fill = true }, z = 2 } end,
  }

  S.Keyboard = {
    background = function() return px.ground("bar") end,
    key = function()
      return function(key)
        local function on() return key.accent or (key.lit and key.lit()) end
        local function face_ink() return on() and P().accent_ink or ink() end
        local label = key.icon and draw.icon(key.icon, 16, face_ink, { anchors = { center_in = true },
            scale_x = key.mirror and -1 or 1 })
          or draw.text { anchors = { center_in = true }, text = key.label, color = face_ink,
            font_size = math.floor(key.height * (key.kind == "char" and 0.4 or 0.28)) }
        return ui.Item { anchors = { fill = true, bottom_margin = GRID, right_margin = GRID },
          translate_x = function() return key.down() and GRID or 0 end,
          translate_y = function() return key.down() and GRID or 0 end,
          behavior = { translate_x = sink, translate_y = sink },
          draw.surface(px.light { anchors = { fill = true }, size = "small", fill_motion = tone,
            fill = function()
              local p = P()
              if on() then return accent() end
              return p.surface_side:mix(p.ink, key.dim and 0 or 0.06)
            end,
            border = { color = function() return P().line_strong end },
            depth = { px.shadow(function() return not key.down() end), px.foot() },
            behavior = { shadow_color = sink } }),
          label,
          key.hint and draw.text { anchors = { top = true, right = true, top_margin = 3, right_margin = 4 },
            text = key.hint, color = dim, font_size = math.floor(key.height * 0.24) } or ui.Item {} }
      end
    end,
    preview = function() return function() return px.ground("float") end end,
    alternates = function() return function() return px.ground("float") end end,
    content = empty,
  }
end
