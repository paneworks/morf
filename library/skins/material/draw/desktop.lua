-- The material skin's desktop shell (the shell archetypes), M3
-- Expressive's: a bar in the header tone; a dock floating on the container
-- with each app's state layer and a pill under a running one that widens
-- for the focused one; a launcher that is a search view, its query a pill
-- and its current row on the primary container riding the spatial spring;
-- a workspace bar whose primary pill runs and stretches as a liquid; round
-- tray buttons; notifications as raised cards; a level pop-up on the
-- container with a split track; quick tiles that square up when on; an
-- auth form with a pill field that shakes when refused; a greeter's chosen
-- face ringed in the primary; keys as rounded squares; a window switcher
-- whose frame rides the spatial spring; a screen frame in the surface
-- tone round a rounded opening, circular seams and a shadow cast inward.
-- The wallpaper's picture is laid out as the base skin's is.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.material.draw.parts")(theme, draw)
  local P, R, fade, get = theme.P, theme.radius, draw.fade, draw.get

  S.Panel.frame = function(_, spec, node)
    local seam = (theme.shape or {}).seam or {}
    return draw.frame(spec, { fill = function() return P().surface end,
      seam = { profile = "circular", blend = seam.blend or 18 }, shadow = { color = "#000000a0", blur = 6 } }, node)
  end
  S.Panel.background = function() return H.ground("bar") end
  S.Panel.separator = function(t, spec)
    local anchors = H.side(get(spec.edge) or "top", true)
    local across = anchors.left and anchors.right
    return draw.surface { anchors = anchors, width = across and nil or 1, height = across and 1 or nil, z = 1,
      size = "none", visible = function() return P().strong end, fill = function() return P().ink end }
  end
  S.Panel.handle = function(t, spec)
    local anchors, at = H.side(get(spec.edge) or "top", true)
    local across = anchors.left and anchors.right
    return draw.surface { anchors = { [at] = true, [across and "horizontal_center" or "vertical_center"] = true,
        [at .. "_margin"] = 4 }, width = across and 32 or 4, height = across and 4 or 32, size = "full", z = 2,
      fill = function() return fade(P().ink_dim, 0.5) end, visible = function() return not t.revealed end }
  end
  S.Panel.content = function(t, spec)
    local edge = get(spec.edge) or "top"
    local across = edge == "top" or edge == "bottom"
    return ui.Item { anchors = across and { fill = true, left_margin = 12, right_margin = 12 }
      or { fill = true, top_margin = 12, bottom_margin = 12 } }
  end

  S.AppDock.background = function(t, spec)
    local anchors = H.side(get(spec.edge) or "bottom", false)
    local thick = (spec.item_size or 48) + 2 * (spec.padding or 8)
    local props = { anchors = anchors, size = "large", radius = 28 }
    if anchors.left and anchors.right then props.height = thick else props.width = thick end
    return H.ground("float", props)
  end
  S.AppDock.item = function()
    return function(_, entry, s)
      local size = function() return s.area.layout_width or 0 end
      return draw.surface { anchors = { fill = true }, size = "large", radius = R.large, motion = H.effects,
        states = { hover = H.layer(0.08), press = H.layer(0.12) }, on = { hover = s.hovered, press = s.pressed },
        focus = s.cursor, focus_color = function() return P().focus end,
        draw.icon(entry.icon or "apps", 30, H.ink, { anchors = { center_in = true },
          scale = function() return size() / 48 end }) }
    end
  end
  S.AppDock.indicator = function(t, spec)
    local edge = get(spec.edge) or "bottom"
    return function(_, _, s)
      local across = edge == "top" or edge == "bottom"
      local long = function() return s.focused() and 20 or 6 end
      return draw.surface { anchors = { [edge] = true, [across and "horizontal_center" or "vertical_center"] = true,
          [edge .. "_margin"] = -6 }, size = "full", visible = s.running,
        width = across and long or 4, height = across and 4 or long,
        fill = function() local p = P() return s.attention() and p.warn or (s.focused() and p.accent_fill or p.ink_dim) end,
        behavior = { width = H.spatial, height = H.spatial } }
    end
  end
  S.AppDock.content = function() return ui.Item { anchors = { fill = true } } end

  S.Launcher.background = function() return H.ground("top") end
  S.Launcher.field = function(t, spec)
    local pad = spec.padding or 12
    return draw.surface { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
      y = function() return t.field_y end, height = spec.field_height or 44, size = "full",
      fill = function() return P().highest end,
      draw.icon("search", 20, H.dim, { anchors = { left = true, vertical_center = true, left_margin = 16 } }) }
  end
  S.Launcher.highlight = function(t, spec)
    local pad = spec.padding or 12
    return draw.surface { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
      y = function() return t.current_y end, height = function() return t.current_height end, size = "full",
      visible = function() return t.current > 0 end, stretch = draw.motion.stretch("body"),
      fill = function() return P().accent_soft end, behavior = { y = H.spatial } }
  end
  S.Launcher.result = function()
    return function(_, entry, s)
      return ui.Item { anchors = { fill = true },
        draw.surface { anchors = { fill = true }, size = "full", states = { hover = H.layer(0.08) },
          on = { hover = s.hovered }, motion = H.effects },
        draw.icon(entry.icon or "apps", 24, H.ink, { anchors = { left = true, vertical_center = true, left_margin = 14 } }),
        ui.Column { x = 52, anchors = { vertical_center = true }, gap = 0,
          draw.text { text = function() local e = s.entry() return tostring(e.title or e.name or "") end,
            font_weight = 500, elide = "right" },
          draw.text { text = function() local e = s.entry() return tostring(e.subtitle or e.description or "") end,
            visible = function() local e = s.entry() return (e.subtitle or e.description) ~= nil end,
            font_size = theme.size.small, color = H.dim, elide = "right" } } }
    end
  end
  S.Launcher.empty = function(t, spec)
    return draw.text { text = spec.empty_text or "No results", color = H.dim, y = function() return t.list_y + 24 end,
      anchors = { horizontal_center = true }, visible = function() return t.empty and t.query ~= "" end }
  end
  S.Launcher.content = function() return ui.Item { anchors = { fill = true } } end

  S.Workspaces.background = function()
    return draw.surface { anchors = { fill = true }, size = "full", fill = function() return P().surface_side end }
  end
  S.Workspaces.indicator = function(t)
    return draw.surface { x = function() return t.current_x end, y = function() return t.current_y end,
      width = function() return t.current_width end, height = function() return t.current_height end,
      size = "full", visible = function() return t.current > 0 end, stretch = draw.motion.stretch("body"),
      fill = function() return P().accent_fill end, behavior = { x = H.spatial, y = H.spatial } }
  end
  S.Workspaces.item = function()
    return function(_, s)
      return draw.surface { anchors = { center_in = true }, width = 8, height = 8, size = "full", z = 1,
        fill_motion = H.effects, fill = function()
          local p = P()
          if s.current() then return p.accent_ink end
          if s.target() then return p.accent_fill end
          if s.urgent() then return p.bad end
          return fade(p.ink, s.occupied() and 0.8 or (s.hovered() and 0.5 or 0.28))
        end }
    end
  end
  S.Workspaces.content = function() return ui.Item { anchors = { fill = true } } end

  S.TrayItem.background = function(t)
    return draw.surface { anchors = { fill = true }, size = "full", t = t, focus = true, motion = H.effects,
      states = { hover = H.layer(0.08), press = H.layer(0.12) },
      on = { hover = function() return t.hovered end, press = function() return t.down or t.menu_open end } }
  end
  S.TrayItem.icon = function(t, spec)
    return draw.icon(spec.icon or "apps", math.floor((spec.size or 28) * 0.64), H.ink, { anchors = { center_in = true } })
  end
  S.TrayItem.badge = function(t)
    return draw.surface { anchors = { top = true, right = true, top_margin = 2, right_margin = 2 }, width = 6,
      height = 6, size = "full", z = 2, visible = function() return t.attention end, fill = function() return P().bad end }
  end
  S.TrayItem.content = function() return ui.Item { anchors = { fill = true } } end

  S.Notification.background = function(t)
    return H.ground("card", { draw.ring(t, R.large, "large")() })
  end
  S.Notification.urgency = function(t)
    return draw.surface { anchors = { left = true, top = true, bottom = true, top_margin = 14, bottom_margin = 14,
        left_margin = 4 }, width = 4, size = "full", z = 1, visible = function() return t.urgency == "critical" end,
      fill = function() return P().bad end }
  end
  S.Notification.icon = function(t, spec)
    local size, pad = spec.icon_size or 32, spec.padding or 12
    local function critical() return t.urgency == "critical" end
    return draw.surface { x = pad, y = pad, width = size, height = size, size = "full", z = 1,
      fill = function() local p = P() return critical() and fade(p.bad, 0.16) or p.accent_soft end,
      draw.icon(spec.icon or "notifications", math.floor(size * 0.58), function()
        local p = P()
        return critical() and (p.bad_text or p.bad) or p.accent_soft_ink
      end, { anchors = { center_in = true }, fill = true }) }
  end
  S.Notification.close = function(t, spec)
    local size, pad = spec.close_size or 24, spec.padding or 12
    return draw.surface { anchors = { top = true, right = true, top_margin = pad - 4, right_margin = pad - 4 },
      width = size, height = size, size = "full", z = 1, motion = H.effects,
      states = { hover = H.layer(0.1) }, on = { hover = function() return t.close_hovered end },
      draw.icon("close", 18, H.dim, { anchors = { center_in = true } }) }
  end
  S.Notification.progress = function(t, spec, node)
    local bar = draw.surface { anchors = { left = true, bottom = true, left_margin = R.large, bottom_margin = 2 },
      height = 3, width = 0, size = "full", z = 1, fill = function() return P().accent_fill end }
    local running
    morf.effect("material.notification.progress." .. tostring(bar), function()
      local ms, total = t.remaining, t.timeout
      local _ = t.serial
      local whole = math.max(0, (node.layout_width or 0) - 2 * R.large)
      if running then running:stop() running = nil end
      if ms < 0 or total <= 0 then bar.width = 0 return end
      local from = whole * math.min(1, ms / total)
      bar.width = from
      running = morf.animation.play { { node = bar, property = "width", from = from, to = 0, duration = ms,
        easing = theme.ease.linear } }
    end, { owner = bar })
    return bar
  end
  S.Notification.content = function() return ui.Item { anchors = { fill = true } } end

  S.NotificationList.background = function() return H.ground("float") end
  S.NotificationList.header = function(t, spec)
    local pad = spec.padding or 12
    return draw.text { x = pad + 4, y = pad / 2, height = spec.header_height or 40, vertical_alignment = "center",
      text = spec.title or "Notifications", font_weight = 500, font_size = theme.size.large }
  end
  S.NotificationList.empty = function(t, spec)
    local top = (spec.header_height or 40) + (spec.padding or 12)
    return ui.Column { anchors = { horizontal_center = true }, y = top + 8, gap = 8, align = "center",
      visible = function() return t.count == 0 end,
      draw.surface { width = 56, height = 56, size = "full", fill = function() return P().secondary_soft end,
        draw.icon("notifications_off", 28, function() return P().secondary_soft_ink end,
          { anchors = { center_in = true } }) },
      draw.text { text = spec.empty_text or "No Notifications", color = H.dim } }
  end
  S.NotificationList.content = function() return ui.Item { anchors = { fill = true } } end
  local rows = require("skins.base.draw.desktop.center_rows")(draw, { dim = H.dim, title = function(text)
    return draw.text { text = text, font_weight = 500, font_size = theme.size.large }
  end })
  for _, part in ipairs { "section", "group", "undo", "more" } do S.NotificationList[part] = rows[part] end

  local ICONS = { volume = { "volume_up", "volume_off" }, brightness = { "brightness_medium", "brightness_low" },
    microphone = { "mic", "mic_off" }, keyboard_brightness = { "keyboard", "keyboard" } }
  local function icon_of(spec, t)
    return function()
      if type(spec.icon) == "function" then return spec.icon(t.kind, t.muted) end
      if spec.icon then return spec.icon end
      local pair = ICONS[t.kind] or { t.kind, t.kind }
      return pair[t.muted and 2 or 1]
    end
  end
  local LEFT, RIGHT, TRACK = 52, 56, 12
  S.Osd.background = function(t, spec) return H.ground("float", { size = "full", radius = (spec.height or 56) / 2 }) end
  S.Osd.icon = function(t, spec)
    return draw.icon(icon_of(spec, t), 22, H.ink, { anchors = { left = true, vertical_center = true, left_margin = 18 },
      fill = true })
  end
  S.Osd.track = function()
    return draw.surface { anchors = { left = true, right = true, vertical_center = true, left_margin = LEFT,
      right_margin = RIGHT }, height = TRACK, size = "full", fill = function() return P().accent_soft end }
  end
  S.Osd.fill = function(t, spec, node)
    return draw.surface { anchors = { left = true, vertical_center = true, left_margin = LEFT }, height = TRACK,
      size = "full", z = 1,
      width = function() return math.max(0, (node.layout_width or 0) - LEFT - RIGHT) * t.fraction end,
      fill = function() local p = P() return t.over and p.warn or (t.muted and fade(p.ink, 0.38) or p.accent_fill) end,
      behavior = { width = H.spatial } }
  end
  S.Osd.value_label = function(t)
    return draw.text { anchors = { right = true, vertical_center = true, right_margin = 18 }, width = 36,
      horizontal_alignment = "right", font_size = theme.size.small, font_weight = 500, color = H.ink,
      text = function() return ("%d%%"):format(math.floor(t.level * 100 + 0.5)) end }
  end
  S.Osd.content = function() return ui.Item { anchors = { fill = true } } end

  local function tile_ink(t) return function() local p = P() return t.active and p.accent_ink or p.ink end end
  S.QuickTile.background = function(t)
    local tile = draw.surface { anchors = { fill = true }, size = "full", radius = 28, t = t, focus = true,
      fill_motion = H.effects, motion = H.effects,
      fill = function() local p = P() return t.active and p.accent_fill or p.highest end,
      states = { hover = H.layer(0.08, tile_ink(t)), press = H.layer(0.12, tile_ink(t)) } }
    return H.morph(tile, function()
      local h = tile.layout_height or 56
      if t.down then return math.min(h / 2, 12), 0.3, "down" end
      if t.active then return math.min(h / 2, 18), 0, "on" end
      return h / 2, 0, "off"
    end)
  end
  S.QuickTile.indicator = function(t, spec)
    return draw.surface { anchors = { right = true, top = true, bottom = true, right_margin = spec.detail_width or 40,
        top_margin = 14, bottom_margin = 14 }, width = 1, size = "none", visible = function() return t.has_detail end,
      fill = function() return fade(tile_ink(t)(), 0.3) end }
  end
  S.QuickTile.icon = function(t, spec)
    return draw.icon(spec.icon or "toggle_on", 22, tile_ink(t), { anchors = { left = true, vertical_center = true,
      left_margin = 16 }, fill = function() return t.active == true end })
  end
  S.QuickTile.label = function(t, spec)
    local right = 12 + (spec.has_detail and (spec.detail_width or 40) or 0)
    return ui.Column { anchors = { left = true, right = true, vertical_center = true, left_margin = 50,
        right_margin = right }, gap = 0,
      draw.text { text = spec.title or "", font_weight = 500, font_size = theme.size.normal, color = tile_ink(t),
        elide = "right" },
      spec.subtitle and draw.text { text = spec.subtitle, font_size = theme.size.small, elide = "right",
        color = function() return fade(tile_ink(t)(), 0.78) end } or ui.Item {} }
  end
  S.QuickTile.detail = function(t, spec)
    local w = spec.detail_width or 40
    return ui.Item { anchors = { right = true, top = true, bottom = true }, width = w,
      visible = function() return t.has_detail end,
      draw.surface { anchors = { fill = true, margins = 6 }, size = "full", motion = H.effects,
        states = { hover = H.layer(0.12, tile_ink(t)) }, on = { hover = function() return t.detail_hovered end } },
      draw.icon("chevron_right", 20, tile_ink(t), { anchors = { center_in = true },
        rotation = function() return t.detail_open and 90 or 0 end, behavior = { rotation = H.spatial } }) }
  end
  S.QuickTile.content = function() return ui.Item { anchors = { fill = true } } end

  local function inside(spec, size)
    local pad, high = spec.padding or 12, spec.field_height or 40
    return { right = true, top = true, right_margin = pad + 12, top_margin = pad + (high - size) / 2 }
  end
  S.AuthForm.background = function(t, spec)
    if spec.widget == "auth_dialog" then return H.ground("top") end
    return ui.Item { anchors = { fill = true } }
  end
  S.AuthForm.field = function(t, spec)
    local pad = spec.padding or 12
    local box = draw.surface { anchors = { left = true, right = true, top = true, left_margin = pad,
        right_margin = pad, top_margin = pad }, height = spec.field_height or 40, size = "full",
      fill = function() local p = P() return t.phase == "failed" and fade(p.bad, 0.12) or p.highest end,
      fill_motion = H.effects,
      border = { width = function() return t.phase == "failed" and 2 or 0 end, color = function() return P().bad end } }
    return H.shake(box, function() return t.shake end)
  end
  S.AuthForm.dot = function()
    return function(_, s)
      return draw.surface { anchors = { fill = true }, size = "full", fill = function() return P().accent_fill end,
        scale = function() return s.on() and 1 or 0 end, behavior = { scale = H.spatial } }
    end
  end
  S.AuthForm.spinner = function(t, spec)
    local node = draw.motion.busy(18, nil, { active = function() return t.phase == "pending" end })
    node.visible = function() return t.phase == "pending" end
    return ui.Item { anchors = inside(spec, 18), width = 18, height = 18, z = 2, node }
  end
  S.AuthForm.error = function(t, spec)
    local pad = spec.padding or 12
    return draw.text { anchors = { left = true, right = true, bottom = true, left_margin = pad + 4, right_margin = pad },
      height = 20, font_size = theme.size.small, elide = "right", color = function() local p = P() return p.bad_text or p.bad end,
      text = function()
        if t.phase == "locked" then return t.error ~= "" and t.error or "Too many attempts" end
        return t.error
      end }
  end
  S.AuthForm.fingerprint = function(t, spec)
    return draw.icon("fingerprint", 22, function()
      local p = P()
      if t.finger == "matched" then return p.good end
      if t.finger == "no_match" then return p.bad end
      if t.finger == "scanning" then return p.accent_fill end
      return p.ink_dim
    end, { anchors = inside(spec, 22), z = 2, visible = function() return t.fingerprint and t.phase ~= "pending" end })
  end
  S.AuthForm.content = function() return ui.Item { anchors = { fill = true } } end

  S.Greeter.background = function() return ui.Item { anchors = { fill = true } } end
  S.Greeter.user = function(t, spec)
    local size = spec.user_size or 96
    local face = math.floor(size * 0.66)
    return function(_, entry, s)
      local name = tostring(entry.name or entry.real_name or "")
      return ui.Column { anchors = { horizontal_center = true }, gap = 8, align = "center",
        draw.surface { width = face + 10, height = face + 10, size = "full",
          border = { width = function() return s.current() and 3 or 0 end, color = function() return P().accent_fill end },
          (draw.skins or S).avatar { text = name, size = face, custom_image = entry.avatar,
            anchors = { center_in = true } } },
        draw.text { text = name, font_weight = function() return s.current() and 600 or 400 end, elide = "right" } }
    end
  end
  S.Greeter.session = function(t)
    return draw.surface { anchors = { center_in = true }, width = 220, height = 36, size = "full",
      fill = function() return P().secondary_soft end,
      ui.Row { anchors = { center_in = true }, gap = 6, align = "center",
        draw.icon("desktop_windows", 18, function() return P().secondary_soft_ink end),
        draw.text { text = function() return t.session_name end, font_size = theme.size.small, font_weight = 500,
          color = function() return P().secondary_soft_ink end },
        draw.icon("expand_more", 18, function() return P().secondary_soft_ink end) } }
  end
  S.Greeter.content = function() return ui.Item { anchors = { fill = true } } end

  S.Keyboard.background = function()
    return draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().surface_side end }
  end
  S.Keyboard.key = function()
    return function(key)
      local function on() return key.accent or (key.lit and key.lit()) end
      local function ink() return on() and P().accent_ink or P().ink end
      local label = key.icon and draw.icon(key.icon, math.floor(key.height * 0.45), ink,
          { anchors = { center_in = true }, scale_x = key.mirror and -1 or 1 })
        or draw.text { anchors = { center_in = true }, text = key.label, color = ink,
          font_size = math.floor(key.height * (key.kind == "char" and 0.42 or 0.3)) }
      return draw.surface { anchors = { fill = true }, size = "medium", radius = R.medium, fill_motion = H.effects,
        fill = function()
          local p = P()
          if on() then return p.accent_fill end
          return key.dim and p.secondary_soft or p.surface_raised
        end,
        states = { press = H.layer(0.16, ink) }, on = { press = key.down }, motion = H.effects,
        label,
        key.hint and draw.text { anchors = { top = true, right = true, top_margin = 3, right_margin = 5 },
          text = key.hint, color = H.dim, font_size = math.floor(key.height * 0.24) } or ui.Item {} }
    end
  end
  S.Keyboard.preview = function() return function() return H.ground("float", { radius = R.large }) end end
  S.Keyboard.alternates = function() return function() return H.ground("float", { radius = R.large }) end end
  S.Keyboard.content = function() return ui.Item { anchors = { fill = true } } end

  S.WindowSwitcher.background = function() return H.ground("float") end
  S.WindowSwitcher.highlight = function(t, spec)
    return draw.surface { x = function() return t.current_x - 4 end, y = function() return t.current_y - 4 end,
      width = function() return t.current_width + 8 end, height = function() return t.current_height + 8 end,
      size = "large", radius = R.large + 4,
      visible = function() return t.current > 0 end, fill = function() return P().accent_soft end,
      border = { width = 3, color = function() return P().accent_fill end },
      behavior = { x = H.spatial, y = H.spatial, width = H.spatial, height = H.spatial } }
  end
  S.WindowSwitcher.item = function(t, spec)
    local w = spec.item_width or 120
    return function(_, entry, s)
      return ui.Item { anchors = { fill = true },
        draw.surface { anchors = { fill = true }, size = "large", radius = R.large, motion = H.effects,
          states = { hover = H.layer(0.08) }, on = { hover = function() return s.hovered() and not s.current() end } },
        ui.Column { anchors = { center_in = true }, gap = 8, align = "center",
          draw.icon(entry.icon or "web_asset", 48, H.ink),
          draw.text { text = tostring(entry.app or entry.title or ""), width = w - 16, elide = "right",
            horizontal_alignment = "center", font_size = theme.size.small, color = H.dim } } }
    end
  end
  S.WindowSwitcher.title = function(t, spec)
    local pad = spec.padding or 16
    return draw.text { anchors = { left = true, right = true, bottom = true, left_margin = pad, right_margin = pad },
      height = spec.title_height or 32, horizontal_alignment = "center", vertical_alignment = "center",
      elide = "right", font_weight = 500, text = function() return t.title end }
  end
  S.WindowSwitcher.content = function() return ui.Item { anchors = { fill = true } } end

  S.Backdrop.background = function(t, spec)
    return draw.surface { anchors = { fill = true }, size = "none",
      fill = function() return get(spec.color) or P().surface end }
  end
  S.Backdrop.scrim = function(t)
    return draw.surface { anchors = { fill = true }, z = 1, size = "none", fill_motion = H.effects,
      fill = function() return morf.color("#000000"):alpha(t.dim) end }
  end
  S.Backdrop.content = function() return ui.Item { anchors = { fill = true }, z = 2 } end
end
