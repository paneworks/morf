-- The tsugumori skin's bars and notices as instruments, on fields: a bar
-- in the side tone over a rule; a dock a chamfered float whose apps light
-- under the pointer and carry a cut bar while running; tray icons in
-- chamfered wells; workspaces numbered over a lit rule that hops to the
-- current one; a notification a chamfered card with its urgency down its
-- start and its timeout running out in blocks; an OSD's level a needle
-- along a ticked rule read in three digits; a quick tile one of the
-- shell's toggle tiles; a screen frame ruled along its opening's lip.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.tsugumori.draw.parts")(theme, draw)
  local P, fade = theme.P, draw.fade
  local get = H.get
  -- The ticks along an OSD's rule, and its rule's ends.
  local TICKS, LEFT, RIGHT = 11, 52, 56

  S.Panel = {
    frame = require("skins.tsugumori.draw.frame")(S, theme, draw),
    background = function() return H.ground("bar") end,
    separator = function(_, spec)
      return H.rule(select(2, H.side(get(spec.edge) or "top", true)), H.line, { z = 1 })
    end,
    handle = function(t, spec)
      local anchors, at = H.side(get(spec.edge) or "top", true)
      local across = anchors.left and anchors.right
      return draw.surface { anchors = { [at] = true, [across and "horizontal_center" or "vertical_center"] = true },
        width = across and 32 or 3, height = across and 3 or 32, size = "none", z = 2, fill = H.accent,
        depth = { "glow", color = H.tint(0.6) }, visible = function() return not t.revealed end }
    end,
    content = function(_, spec)
      local edge = get(spec.edge) or "top"
      local across = edge == "top" or edge == "bottom"
      return ui.Item { anchors = across and { fill = true, left_margin = 8, right_margin = 8 }
        or { fill = true, top_margin = 8, bottom_margin = 8 } }
    end,
  }

  S.AppDock = {
    background = function(_, spec)
      local anchors = H.side(get(spec.edge) or "bottom", false)
      local thick = (spec.item_size or 48) + 2 * (spec.padding or 8)
      local props = { anchors = anchors }
      if anchors.left and anchors.right then props.height = thick else props.width = thick end
      return H.ground("float", props)
    end,
    item = function()
      return function(_, entry, s)
        local size = function() return s.area.layout_width or 0 end
        return draw.surface { anchors = { fill = true }, size = "small", motion = H.hop(2),
          states = { hover = H.tint(0.14), press = H.tint(0.28) }, on = { hover = s.hovered, press = s.pressed },
          border = { width = 1, color = function() return s.hovered() and P().accent_fill or fade(P().ink, 0) end },
          focus = s.cursor, focus_color = function() return P().focus end,
          draw.icon(entry.icon or "apps", 30, H.ink, { anchors = { center_in = true },
            scale = function() return size() / 48 end }) }
      end
    end,
    indicator = function(_, spec)
      local edge = get(spec.edge) or "bottom"
      return function(_, _, s)
        local across = edge == "top" or edge == "bottom"
        local long = function() return s.focused() and 14 or 6 end
        local hop = H.hop(2)
        return draw.surface { anchors = { [edge] = true, [across and "horizontal_center" or "vertical_center"] = true,
            [edge .. "_margin"] = -5 }, size = "none", visible = s.running,
          width = across and long or 3, height = across and 3 or long, behavior = { width = hop, height = hop },
          fill = function() return s.attention() and P().warning_bg or (s.focused() and P().accent_fill or H.dim()) end }
      end
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  S.TrayItem = {
    background = function(t)
      return draw.surface { anchors = { fill = true }, size = "small", t = t, focus = true, fill_motion = H.hop(2),
        fill = function() return fade(P().accent_fill, (t.down or t.menu_open) and 0.28 or (t.hovered and 0.14 or 0)) end,
        border = { width = 1, color = function() return t.hovered and P().accent_fill or fade(P().ink, 0) end } }
    end,
    icon = function(_, spec)
      return draw.icon(spec.icon or "apps", math.floor((spec.size or 28) * 0.6), H.ink, { anchors = { center_in = true } })
    end,
    badge = function(t)
      return draw.surface { anchors = { top = true, right = true, top_margin = 2, right_margin = 2 }, width = 6,
        height = 6, size = "small", radius = 2, z = 2, visible = function() return t.attention end,
        fill = function() return P().destructive_bg end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  S.Workspaces = {
    background = function()
      return draw.surface { anchors = { fill = true }, size = "small", fill = function() return P().surface_side end,
        border = { width = 1, color = H.line } }
    end,
    indicator = function(t)
      local hop = H.hop(3)
      return draw.surface { x = function() return t.current_x + 4 end, width = function() return t.current_width - 8 end,
        y = function() return t.current_y + t.current_height - 3 end, height = 2, size = "none",
        visible = function() return t.current > 0 end, fill = H.accent, depth = { "glow", color = H.tint(0.6) },
        behavior = { x = hop, y = hop } }
    end,
    item = function()
      return function(i, s)
        return draw.text { anchors = { center_in = true }, z = 1, text = ("%02d"):format(i), font_size = theme.size.small,
          font_weight = function() return s.current() and 700 or 400 end,
          color = function()
            local p = P()
            if s.current() or s.target() then return p.accent_text end
            if s.urgent() then return p.destructive end
            return fade(p.ink, s.occupied() and 0.85 or (s.hovered() and 0.6 or 0.38))
          end }
      end
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  local function critical(t) return t.urgency == "critical" end
  S.Notification = {
    background = function(t) return H.ground("card", { t = t, focus = true }) end,
    urgency = function(t)
      return draw.surface { anchors = { left = true, top = true, bottom = true, top_margin = 6, bottom_margin = 6 },
        width = 3, size = "none", z = 2,
        fill = function()
          local p = P()
          if critical(t) then return p.destructive_bg end
          return t.urgency == "low" and p.line_strong or p.accent_fill
        end,
        depth = { "glow", color = function() return critical(t) and fade(P().destructive_bg, 0.7) or fade(P().ink, 0) end } }
    end,
    icon = function(t, spec)
      local size, pad = spec.icon_size or 32, spec.padding or 12
      local function tone() return critical(t) and P().destructive_bg or P().accent_fill end
      return draw.surface { x = pad, y = pad, width = size, height = size, size = "small", z = 1,
        fill = function() return fade(tone(), 0.16) end, border = { width = 1, color = function() return fade(tone(), 0.6) end },
        draw.icon(spec.icon or "notifications", math.floor(size * 0.56), function()
          return critical(t) and P().destructive or P().accent_text
        end, { anchors = { center_in = true } }) }
    end,
    close = function(t, spec)
      local size, pad = spec.close_size or 24, spec.padding or 12
      return draw.surface { anchors = { top = true, right = true, top_margin = pad - 4, right_margin = pad - 4 },
        width = size, height = size, size = "small", z = 1, fill_motion = H.hop(2),
        fill = function() return fade(P().accent_fill, t.close_hovered and 0.16 or 0) end,
        draw.icon("close", 16, function() return t.close_hovered and P().accent_text or H.dim() end,
          { anchors = { center_in = true } }) }
    end,
    progress = function(t, _, node)
      local run = ui.SdfShape { shape = "box", x = 0, y = 0, width = 0, height = 2, repeat_cell = 6, repeat_gap = 2 }
      local bar = ui.Sdf(draw.edged { anchors = { left = true, right = true, bottom = true, left_margin = 12,
          right_margin = 12, bottom_margin = 3 }, height = 2, z = 1, fill_color = H.tint(0.7), run })
      local running
      morf.effect("tsugumori.notification.progress." .. tostring(bar), function()
        local ms, total = t.remaining, t.timeout
        local _ = t.serial
        local whole = math.max(0, (node.layout_width or 0) - 24)
        if running then running:stop() running = nil end
        if ms < 0 or total <= 0 then run.width = 0 return end
        local from = whole * math.min(1, ms / total)
        run.width = from
        running = morf.animation.play { { node = run, property = "width", from = from, to = 0, duration = ms,
          easing = draw.timing("countdown").easing } }
      end, { owner = bar })
      return bar
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  S.NotificationList = {
    background = function() return H.ground("float") end,
    header = function(_, spec)
      local pad = spec.padding or 12
      return ui.Row { x = pad, y = pad / 2, height = spec.header_height or 40, gap = 8, align = "center",
        draw.surface { width = 3, height = 14, size = "none", fill = H.accent },
        draw.text { text = tostring(spec.title or "Notifications"):upper(), font_weight = 600, letter_spacing = 2,
          font_size = theme.size.normal, color = function() return P().accent_text end } }
    end,
    empty = function(t, spec)
      local top = (spec.header_height or 40) + (spec.padding or 12)
      return ui.Column { anchors = { horizontal_center = true }, y = top + 8, gap = 4, align = "center",
        visible = function() return t.count == 0 end,
        draw.icon("notifications_off", 28, H.dim),
        draw.text { text = spec.empty_text or "No Notifications", color = H.dim } }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
  local rows = require("skins.base.draw.desktop.center_rows")(draw, { dim = H.dim, title = function(text)
    return ui.Row { gap = 8, align = "center",
      draw.surface { width = 3, height = 12, size = "none", fill = H.accent },
      draw.text { text = function() return tostring(text()):upper() end, font_weight = 600, letter_spacing = 2,
        font_size = theme.size.small, color = function() return P().accent_text end } }
  end })
  for _, part in ipairs { "section", "group", "undo", "more" } do S.NotificationList[part] = rows[part] end

  -- The icon for a kind of level.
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
  local white = morf.color("#ffffff")
  S.Osd = {
    background = function() return H.ground("osd") end,
    icon = function(t, spec)
      return draw.icon(icon_of(spec, t), 22, white:alpha(0.9), { anchors = { left = true, vertical_center = true,
        left_margin = 18 } })
    end,
    track = function()
      local field = { anchors = { fill = true }, fill_color = white:alpha(0.35),
        ui.SdfShape { shape = "box", anchors = { left = true, right = true, vertical_center = true }, height = 1 } }
      local rule = ui.Item { anchors = { left = true, right = true, vertical_center = true, left_margin = LEFT,
        right_margin = RIGHT }, height = 12 }
      for i = 0, TICKS - 1 do
        field[#field + 1] = ui.SdfShape { shape = "box", width = 1, y = i % 5 == 0 and 0 or 3,
          height = i % 5 == 0 and 12 or 6, x = function() return math.floor(((rule.layout_width or 0) - 1) * i / (TICKS - 1)) end }
      end
      ui.reparent(ui.Sdf(draw.edged(field)), rule)
      return rule
    end,
    fill = function(t, _, node)
      local function span() return math.max(0, (node.layout_width or 0) - LEFT - RIGHT) end
      local function tone() return t.over and P().warning_bg or (t.muted and white:alpha(0.4) or P().osd_accent) end
      return ui.Item { anchors = { left = true, vertical_center = true, left_margin = LEFT }, height = 16, z = 1,
        width = function() return span() * t.fraction end, behavior = { width = H.hop(2) },
        ui.Sdf(draw.edged { anchors = { fill = true }, fill_color = tone, glow_color = function() return fade(tone(), 0.6) end,
          glow_radius = 5,
          ui.SdfShape { shape = "box", anchors = { left = true, right = true, vertical_center = true }, height = 2 },
          ui.SdfShape { shape = "box", anchors = { right = true, top = true, bottom = true }, width = 2 } }) }
    end,
    value_label = function(t)
      return draw.text { anchors = { right = true, vertical_center = true, right_margin = 14 }, width = 40,
        horizontal_alignment = "right", font_size = theme.size.small, color = function() return P().osd_accent end,
        text = function() return ("%03d"):format(math.floor(t.level * 100 + 0.5)) end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  local function ink(t) return function() return t.active and P().accent_text or P().ink end end
  S.QuickTile = {
    background = function(t)
      return S.shell_tile { on = function() return t.active end, z = 0,
        area = setmetatable({}, { __index = function(_, k)
          if k == "hovered" then return t.hovered end
          if k == "pressed" then return t.down end
        end }) }
    end,
    indicator = function(t, spec)
      return ui.Item { anchors = { right = true, top = true, bottom = true, right_margin = spec.detail_width or 40 },
        width = 1, visible = function() return t.has_detail end,
        H.rule("left", function() return fade(ink(t)(), 0.3) end, { inset = 14 }) }
    end,
    icon = function(t, spec)
      return draw.icon(spec.icon or "toggle_on", 20, ink(t), { anchors = { left = true, vertical_center = true,
        left_margin = 16 } })
    end,
    label = function(t, spec)
      local right = 12 + (spec.has_detail and (spec.detail_width or 40) or 0)
      return ui.Column { anchors = { left = true, right = true, vertical_center = true, left_margin = 48,
          right_margin = right }, gap = 0,
        draw.text { text = tostring(spec.title or ""):upper(), font_weight = 600, letter_spacing = 1,
          font_size = theme.size.small, color = ink(t), elide = "right" },
        spec.subtitle and draw.text { text = spec.subtitle, font_size = theme.size.small, elide = "right",
          color = function() return fade(ink(t)(), 0.75) end } or ui.Item {} }
    end,
    detail = function(t, spec)
      local w = spec.detail_width or 40
      return ui.Item { anchors = { right = true, top = true, bottom = true }, width = w,
        visible = function() return t.has_detail end,
        draw.surface { anchors = { fill = true, margins = 6 }, size = "small", fill_motion = H.hop(2),
          fill = function() return fade(ink(t)(), t.detail_hovered and 0.12 or 0) end },
        draw.icon("chevron_right", 18, ink(t), { anchors = { center_in = true },
          rotation = function() return t.detail_open and 90 or 0 end, behavior = { rotation = H.hop(2) } }) }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
