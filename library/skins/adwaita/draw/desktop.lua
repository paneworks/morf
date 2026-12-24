-- The adwaita skin's shell archetypes, GNOME Shell's: the top bar (black
-- on a dark desktop, carried round the screen in 12 px fillets as a frame)
-- and its pill buttons, workspace dots whose current
-- one stretches into a pill, the dash, an overview-like launcher (a pill
-- search entry over a card of results), notification banners and the
-- message list on 16 and 18 px cards, the OSD pill with its 6 px level,
-- quick-settings toggles, the lock and login prompt (12 px entry, 32 px
-- buttons), the user list, the on-screen keyboard, the window switcher's
-- panel and the wallpaper's ground. Each slot set here is its own; what
-- is left (a slot's content, a backdrop's image) is base's.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local A = require("skins.adwaita.parts")(theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local BLACK = morf.color("#000000")
  local function eased() return theme.motion.transition or A.quick() end
  local function ink() return P().window_fg end

  --- GNOME Shell's panel ground: black on a dark desktop, the window's tone on a light one.
  local function panel_bg() local p = P() return p.dark and BLACK or p.window_bg end
  --- An OSD panel's ground (%osd_panel): the popover's tone, a hairline, a pill.
  local function osd(props)
    props = props or {}
    props.size = props.size or "full"
    props.shadow = props.shadow or { offset_y = 2, blur = 8, spread = 1, color = A.shade(0.12) }
    return A.ground("popover", props)
  end
  --- A pill washed under the pointer as a panel button is: currentColor 17 %,
  --- 28 % held or open.
  local function pill_wash(down, hovered)
    return function()
      local p = P()
      return fade(p.window_fg, down() and 0.28 or (hovered() and 0.17 or 0))
    end
  end
  --- A selection that fades from one box to the next (the body verb):
  --- `box()` gives it, or nil while there is none.
  local function marker(color, radius, box)
    local body = draw.motion.body { color = color, radius = radius }
    local was
    morf.effect("adwaita.desktop.marker." .. tostring(body.track), function()
      local b = box()
      if not b then body.node.visible = false return end
      body.node.visible = true
      if was then body.go(b) else body.place(b) end
      was = b
    end, { owner = body.track })
    return body.node
  end

  -- -------------------------------------------------------------- panel --

  S.Panel.frame = function(_, spec, node)
    return draw.frame(spec, { fill = panel_bg, seam = { profile = "circular", blend = 12 } }, node)
  end
  S.Panel.background = function() return draw.surface { anchors = { fill = true }, size = "none", fill = panel_bg } end
  S.Panel.separator = function() return ui.Item {} end
  S.Panel.handle = function(t, spec)
    local edge = get(spec.edge) or "top"
    local across = edge == "top" or edge == "bottom"
    local opposite = { top = "bottom", bottom = "top", left = "right", right = "left" }
    return draw.surface { anchors = { [opposite[edge] or "bottom"] = true, [across and "horizontal_center" or "vertical_center"] = true },
      width = across and 32 or 4, height = across and 4 or 32, size = "full", z = 2, fill = A.ink(0.35),
      visible = function() return not t.revealed end }
  end

  -- --------------------------------------------------------- workspaces --

  S.Workspaces.background = function() return draw.surface { anchors = { fill = true }, size = "full" } end
  -- The current one's pill lies along the row, or down it where the items
  -- are taller than wide; it stretches as it springs to the next.
  S.Workspaces.indicator = function(t)
    local dot = 8
    local function upright() return t.current_height > t.current_width end
    local function long() return math.max(dot, math.min(6 * dot, (upright() and t.current_height or t.current_width) - 8)) end
    local spring = theme.reduced and { duration = 0 } or ui.spring { stiffness = 260, damping = 24 }
    local track = ui.Item { visible = function() return t.current > 0 end,
      stretch = not theme.reduced and { stiffness = 300, damping = 20, scale = 0.12, max = 0.3 } or nil,
      x = function() return t.current_x + (t.current_width - (upright() and dot or long())) / 2 end,
      y = function() return t.current_y + (t.current_height - (upright() and long() or dot)) / 2 end,
      width = function() return upright() and dot or long() end, height = function() return upright() and long() or dot end,
      behavior = { x = spring, y = spring } }
    return ui.Item { anchors = { fill = true }, z = 1, track,
      ui.Sdf { anchors = { fill = true }, fill_color = ink, ui.SdfShape { shape = "box", radius = dot / 2, track = track } } }
  end
  S.Workspaces.item = function()
    return function(_, s)
      return draw.surface { anchors = { center_in = true }, width = 8, height = 8, size = "full", fill_motion = eased(),
        scale = function() return s.current() and 0 or 1 end, behavior = { scale = eased() },
        fill = function()
          local p = P()
          if s.target() then return p.accent_bg end
          if s.urgent() then return p.destructive_bg end
          return fade(p.window_fg, s.hovered() and 0.75 or (s.occupied() and 0.6 or 0.45))
        end }
    end
  end

  -- ----------------------------------------------------------- tray item --

  S.TrayItem.background = function(t)
    return draw.surface { anchors = { fill = true }, size = "full", t = t, focus = true, fill_motion = eased(),
      fill = pill_wash(function() return t.down or t.menu_open end, function() return t.hovered end) }
  end
  S.TrayItem.icon = function(_, spec)
    return draw.icon(spec.icon or "apps", 16, ink, { anchors = { center_in = true } })
  end
  S.TrayItem.badge = function(t)
    return draw.surface { anchors = { top = true, right = true, top_margin = 3, right_margin = 3 }, width = 6, height = 6,
      size = "full", z = 2, visible = function() return t.attention end, fill = function() return P().accent_bg end }
  end

  -- --------------------------------------------------------------- dash --

  S.AppDock.background = function(_, spec)
    local edge = get(spec.edge) or "bottom"
    local across = edge == "top" or edge == "bottom"
    local thick = (spec.item_size or 48) + 2 * (spec.padding or 8)
    local anchors = across and { left = true, right = true, [edge] = true } or { top = true, bottom = true, [edge] = true }
    return A.ground("popover", { anchors = anchors, radius = 24, height = across and thick or nil,
      width = across and nil or thick, shadow = { offset_y = 1, blur = 4, color = A.shade(0.07) } })
  end
  S.AppDock.item = function()
    return function(_, entry, s)
      local size = function() return s.area.layout_width or 0 end
      return draw.surface { anchors = { fill = true }, size = "large", radius = 16, motion = eased(),
        states = { hover = A.ink(0.1), press = A.ink(0.16) }, on = { hover = s.hovered, press = s.pressed },
        focus = s.cursor,
        draw.app_icon(entry, "apps", 32, ink, { anchors = { center_in = true },
          scale = function() return size() / 48 end }) }
    end
  end
  S.AppDock.indicator = function(_, spec)
    local edge = get(spec.edge) or "bottom"
    return function(_, _, s)
      local across = edge == "top" or edge == "bottom"
      local anchors = { [edge] = true, [across and "horizontal_center" or "vertical_center"] = true, [edge .. "_margin"] = -4 }
      return draw.surface { anchors = anchors, size = "full", width = 5, height = 5, visible = s.running, fill_motion = eased(),
        fill = function()
          local p = P()
          if s.attention() then return p.warning_bg end
          return s.focused() and p.accent_bg or fade(p.window_fg, 0.75)
        end }
    end
  end

  -- ----------------------------------------------------------- launcher --

  S.Launcher.background = function()
    return A.ground("popover", { radius = 24, shadow = { offset_y = 2, blur = 10, spread = 1, color = A.shade(0.12) } })
  end
  S.Launcher.field = function(t, spec)
    local pad = spec.padding or 12
    return draw.surface { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
      y = function() return t.field_y end, height = spec.field_height or 44, size = "full", fill = A.ink(0.1),
      draw.icon("search", 16, A.dim, { anchors = { left = true, vertical_center = true, left_margin = 14 } }) }
  end
  S.Launcher.highlight = function(t, spec, node)
    local pad = spec.padding or 12
    return ui.Item { anchors = { fill = true }, marker(A.ink(0.1), 12, function()
      if t.current < 1 then return nil end
      return { pad, t.current_y, math.max(0, (node.layout_width or 0) - 2 * pad), t.current_height }
    end) }
  end
  S.Launcher.result = function()
    return function(_, entry, s)
      return ui.Item { anchors = { fill = true },
        draw.surface { anchors = { fill = true }, size = "large", fill_motion = eased(),
          fill = function() return fade(P().window_fg, s.hovered() and 0.07 or 0) end },
        draw.app_icon(entry, "apps", 32, ink, { anchors = { left = true, vertical_center = true, left_margin = 10 } }),
        draw.lines({ gap = 0,
            anchors = { left = true, right = true, vertical_center = true, left_margin = 52, right_margin = 12 } }, {
          { text = function() local e = s.entry() return tostring(e.title or e.name or "") end, font_weight = 700 },
          { text = function() local e = s.entry() return tostring(e.subtitle or e.description or "") end,
            visible = function() local e = s.entry() return (e.subtitle or e.description) ~= nil end,
            font_size = theme.size.small, color = A.dim } }) }
    end
  end
  S.Launcher.empty = function(t, spec)
    return draw.text { text = spec.empty_text or "No results.", color = A.dim, y = function() return t.list_y + 24 end,
      font_size = theme.size.larger,
      font_weight = 700, anchors = { horizontal_center = true }, visible = function() return t.empty and t.query ~= "" end }
  end

  -- ------------------------------------------------------- notifications --

  S.Notification.background = function(t, _, node)
    return A.ground("card", { control = node, radius = 16, shadow = { offset_y = 2, blur = 8, spread = 2, color = A.shade(0.12) },
      focus = function() return t.visual_focus end })
  end
  S.Notification.urgency = function(t)
    return draw.surface { anchors = { fill = true }, size = "large", radius = 16, z = 1,
      border = { width = function() return t.urgency == "critical" and 2 or 0 end, color = function() return P().destructive_bg end } }
  end
  S.Notification.icon = function(t, spec)
    local size, pad = spec.icon_size or 32, spec.padding or 12
    return draw.icon(spec.icon or "notifications", size, function()
      return t.urgency == "critical" and P().destructive or P().window_fg
    end, { x = pad, y = pad, z = 1 })
  end
  S.Notification.close = function(t, spec)
    local size, pad = spec.close_size or 24, spec.padding or 12
    return draw.surface { anchors = { top = true, right = true, top_margin = pad - 4, right_margin = pad - 4 },
      width = size, height = size, size = "full", z = 1, fill_motion = eased(),
      fill = function() return fade(P().window_fg, t.close_hovered and 0.15 or 0.1) end,
      draw.icon("close", 12, ink, { anchors = { center_in = true } }) }
  end
  S.NotificationList.background = function()
    return A.ground("popover", { radius = 24, shadow = { offset_y = 2, blur = 10, spread = 1, color = A.shade(0.12) } })
  end
  S.NotificationList.header = function(_, spec)
    local pad = spec.padding or 12
    return draw.text { x = pad + 6, y = pad / 2, height = spec.header_height or 40, vertical_alignment = "center",
      text = spec.title or "Notifications", font_weight = 700 }
  end
  S.NotificationList.empty = function(t, spec)
    local top = (spec.header_height or 40) + (spec.padding or 12)
    return ui.Item { anchors = { fill = true, top_margin = top }, visible = function() return t.count == 0 end,
      ui.Column { anchors = { center_in = true }, gap = 8, align = "center",
        draw.icon("notifications_off", 48, function() return fade(P().window_fg, 0.3) end),
        draw.text { text = spec.empty_text or "No Notifications", color = A.dim, font_weight = 700 } } }
  end
  local rows = require("skins.base.draw.desktop.center_rows")(draw, { dim = A.dim, title = function(text)
    return draw.text { text = text, font_weight = 700 }
  end })
  for _, part in ipairs { "section", "group", "undo", "more" } do S.NotificationList[part] = rows[part] end

  -- ---------------------------------------------------------------- osd --

  S.Osd.background = function() return osd() end
  local LEVELS = { volume = { "volume_up", "volume_off" }, brightness = { "brightness_medium", "brightness_low" },
    microphone = { "mic", "mic_off" }, keyboard_brightness = { "keyboard", "keyboard" } }
  S.Osd.icon = function(t, spec)
    return draw.icon(function()
      if type(spec.icon) == "function" then return spec.icon(t.kind, t.muted) end
      if spec.icon then return spec.icon end
      local pair = LEVELS[t.kind] or { t.kind, t.kind }
      return pair[t.muted and 2 or 1]
    end, 20, ink, { anchors = { left = true, vertical_center = true, left_margin = 20 } })
  end
  S.Osd.value_label = function(t)
    return draw.text { anchors = { right = true, vertical_center = true, right_margin = 18 }, width = 36,
      horizontal_alignment = "right", font_size = theme.size.small, font_weight = 700, color = ink,
      text = function() return ("%d%%"):format(math.floor(t.level * 100 + 0.5)) end }
  end
  S.Osd.track = function()
    return draw.surface { anchors = { left = true, right = true, vertical_center = true, left_margin = 52,
      right_margin = 56 }, height = 6, size = "full", fill = function() return fade(P().window_fg, P().dark and 0.1 or 0.3) end }
  end
  S.Osd.fill = function(t, _, node)
    return draw.surface { anchors = { left = true, vertical_center = true, left_margin = 52 }, height = 6, size = "full", z = 1,
      width = function() return math.max(0, (node.layout_width or 0) - 52 - 56) * t.fraction end,
      fill = function()
        local p = P()
        if t.over then return p.destructive_bg end
        return t.muted and fade(p.window_fg, 0.4) or p.window_fg
      end, behavior = { width = theme.motion.transition } }
  end

  -- --------------------------------------------------------- quick tile --

  S.QuickTile.background = function(t)
    return draw.surface { anchors = { fill = true }, size = "full", t = t, focus = true, fill_motion = eased(),
      fill = function()
        local p = P()
        if t.active then
          if t.down then return p.accent_bg:mix(BLACK, 0.2) end
          return t.hovered and p.accent_bg:mix(p.accent_fg, 0.1) or p.accent_bg
        end
        return fade(p.window_fg, t.down and 0.2 or (t.hovered and 0.15 or 0.1))
      end }
  end
  S.QuickTile.indicator = function(t, spec)
    return draw.surface { anchors = { right = true, top = true, bottom = true, right_margin = spec.detail_width or 40 },
      width = 1, size = "none", visible = function() return t.has_detail end,
      fill = function() return fade(t.active and P().accent_fg or P().window_fg, 0.25) end }
  end

  -- -------------------------------------------------- lock and login prompt --

  S.AuthForm.background = function(_, spec)
    if spec.widget == "auth_dialog" then return A.ground("dialog", { radius = 24 }) end
    return ui.Item { anchors = { fill = true } }
  end
  S.AuthForm.field = function(t, spec)
    local pad, high = spec.padding or 12, spec.field_height or 40
    local button = high - 2 * math.floor(high * 0.16)
    local function typed() return (t.length or 0) > 0 end
    -- The way on at its end: a round button in the accent once there is a password.
    local go = draw.surface { anchors = { right = true, vertical_center = true, right_margin = math.floor(high * 0.16) },
      width = button, height = button, size = "full", fill_motion = eased(),
      fill = function() return typed() and P().accent_bg or fade(P().window_fg, 0.1) end,
      draw.icon("arrow_forward", math.floor(button * 0.5), function() return typed() and P().accent_fg or A.dim() end,
        { anchors = { center_in = true } }) }
    local box = draw.surface { anchors = { left = true, right = true, top = true, left_margin = pad, right_margin = pad,
        top_margin = pad }, height = high, size = "full", fill = A.ink(0.1), go,
      border = { width = function() return t.phase == "failed" and 2 or 0 end, color = function() return P().destructive_bg end },
      behavior = { stroke_width = eased() } }
    local shaking = (require("skins.base.draw.desktop.parts")(theme, draw)).shake
    return shaking(box, function() return t.shake end)
  end
  S.AuthForm.dot = function()
    return function() return draw.surface { anchors = { fill = true }, size = "full", fill = ink } end
  end

  -- ------------------------------------------------------------ greeter --

  S.Greeter.user = function(_, spec)
    local size = spec.user_size or 96
    local face = math.floor(size * 0.66)
    return function(_, entry, s)
      local name = tostring(entry.name or entry.real_name or "")
      return draw.surface { anchors = { fill = true }, size = "large", radius = 16, fill_motion = eased(),
        fill = function() return fade(P().window_fg, s.current() and 0.1 or 0) end,
        ui.Column { anchors = { horizontal_center = true }, y = 6, gap = 6, align = "center",
          (draw.skins or S).avatar { text = name, size = face, custom_image = entry.avatar },
          draw.text { text = name, font_weight = 700, elide = "right" } } }
    end
  end
  S.Greeter.session = function(t)
    return draw.surface { anchors = { center_in = true }, width = 200, height = 34, size = "full", fill = A.ink(0.1),
      ui.Row { anchors = { center_in = true }, gap = 6, align = "center",
        draw.icon("settings", 16, ink),
        draw.text { text = function() return t.session_name end, font_size = theme.size.small, font_weight = 700 } } }
  end

  -- ----------------------------------------------------------- keyboard --

  S.Keyboard.background = function()
    return draw.surface { anchors = { fill = true }, size = "none", fill = function() return P().sidebar_bg end }
  end
  S.Keyboard.key = function()
    return function(key)
      local function on() return key.accent or (key.lit and key.lit()) end
      local function tone() return on() and P().accent_fg or P().window_fg end
      local label = key.icon and draw.icon(key.icon, math.floor(key.height * 0.4), tone,
          { anchors = { center_in = true }, scale_x = key.mirror and -1 or 1 })
        or draw.text { anchors = { center_in = true }, text = key.label, color = tone, font_weight = 700,
          font_size = math.floor(key.height * (key.kind == "char" and 0.4 or 0.28)) }
      return draw.surface { anchors = { fill = true }, size = "medium", radius = 10, fill_motion = theme.motion.tab,
        fill = function()
          local p = P()
          if key.down() then return p.dark and fade(p.window_fg, 0.3) or p.window_bg:mix(BLACK, 0.12) end
          if on() then return p.accent_bg end
          if key.dim then return p.dark and fade(p.window_fg, 0.06) or fade(p.window_fg, 0.08) end
          return p.dark and fade(p.window_fg, 0.12) or p.view_bg
        end,
        label,
        key.hint and draw.text { anchors = { top = true, right = true, top_margin = 3, right_margin = 4 },
          text = key.hint, color = A.dim, font_size = math.floor(key.height * 0.22) } or ui.Item {} }
    end
  end
  S.Keyboard.preview = function() return function() return osd { size = "medium", radius = 12 } end end
  S.Keyboard.alternates = function() return function() return osd { size = "medium", radius = 12 } end end

  -- ----------------------------------------------------- window switcher --

  S.WindowSwitcher.background = function() return osd { size = "large", radius = 24 } end
  S.WindowSwitcher.highlight = function(t)
    return ui.Item { anchors = { fill = true }, marker(A.ink(0.2), 16, function()
      if t.current < 1 then return nil end
      return { t.current_x - 4, t.current_y - 4, t.current_width + 8, t.current_height + 8 }
    end) }
  end
  S.WindowSwitcher.item = function(_, spec)
    local w = spec.item_width or 120
    return function(_, entry, s)
      return ui.Item { anchors = { fill = true },
        draw.surface { anchors = { fill = true }, size = "large", radius = 16, fill_motion = eased(),
          fill = function() return fade(P().window_fg, (s.hovered() and not s.current()) and 0.1 or 0) end },
        ui.Column { anchors = { center_in = true }, gap = 8, align = "center",
          draw.app_icon(entry, "web_asset", 64, ink),
          draw.text { text = tostring(entry.app or entry.title or ""), width = w - 16, elide = "right",
            horizontal_alignment = "center", font_size = theme.size.small, font_weight = 700 } } }
    end
  end

  -- ------------------------------------------------------------ backdrop --

  S.Backdrop.background = function(_, spec)
    return draw.surface { anchors = { fill = true }, size = "none", fill = function() return get(spec.color) or P().window_bg end }
  end
  S.Backdrop.scrim = function(t)
    return draw.surface { anchors = { fill = true }, z = 1, size = "none", fill_motion = eased(),
      fill = function() return BLACK:alpha(t.dim) end }
  end
end
