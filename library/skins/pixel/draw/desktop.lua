-- The pixel skin's desktop shell, part one: a panel in the bar's tone ruled
-- in the strong line (as a frame, round a stepped opening), a dock floating
-- on a hard shadow whose running apps wear a block, workspace blocks with
-- the accent's plate jumping between them, tray icons on stepped plates, a
-- launcher and a window switcher on floating grounds with a plate that
-- jumps to the current entry, and notification cards with a critical bar,
-- an icon, and their timeout running out in blocks. Every ground and mark is
-- a field.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local px = require("skins.pixel.parts")(theme, draw)
  local tone, travel, GRID = px.held("tone"), px.held("travel"), px.GRID

  local function ink() return P().ink end
  local function dim() local p = P() return p.ink_dim or fade(p.ink, 0.65) end
  local function accent() return P().accent_fill end
  local line = px.line
  local function wash(a) return function() return fade(P().ink, a) end end
  local function empty() return ui.Item { anchors = { fill = true } } end

  S.Panel = {
    frame = function(_, spec, node)
      return draw.frame(spec, { fill = function() local p = P() return p.headerbar_bg or p.window_bg end,
        depth = px.shadow() }, node)
    end,
    background = function() return px.ground("bar") end,
    separator = function(t, spec)
      local anchors = H.side(get(spec.edge) or "top", true)
      local across = anchors.left and anchors.right
      return draw.surface { anchors = anchors, width = across and 0 or GRID, height = across and GRID or 0, z = 1,
        size = "none", fill = line }
    end,
    handle = function(t, spec)
      local anchors, at = H.side(get(spec.edge) or "top", true)
      local across = anchors.left and anchors.right
      return draw.surface { anchors = { [at] = true, [across and "horizontal_center" or "vertical_center"] = true },
        width = across and 32 or 4, height = across and 4 or 32, z = 2, size = "none", fill = wash(0.35),
        visible = function() return not t.revealed end }
    end,
    content = function(t, spec)
      local edge = get(spec.edge) or "top"
      local across = edge == "top" or edge == "bottom"
      return ui.Item { anchors = across and { fill = true, left_margin = 8, right_margin = 8 }
        or { fill = true, top_margin = 8, bottom_margin = 8 } }
    end,
  }

  S.AppDock = {
    background = function(t, spec)
      local anchors = H.side(get(spec.edge) or "bottom", false)
      local thick = (spec.item_size or 48) + 2 * (spec.padding or 8)
      local props = { anchors = anchors }
      if anchors.left and anchors.right then props.height = thick else props.width = thick end
      return px.ground("float", props)
    end,
    item = function()
      return function(_, entry, s)
        local size = function() return s.area.layout_width or 0 end
        return draw.surface { anchors = { fill = true }, size = "medium", motion = tone,
          states = { hover = function() return P().accent_soft end, press = wash(0.16) },
          on = { hover = s.hovered, press = s.pressed }, focus = s.cursor, focus_color = accent,
          draw.icon(entry.icon or "apps", 40, ink, { anchors = { center_in = true },
            scale = function() return math.max(1, math.floor(size() / 48 + 0.25)) end }) }
      end
    end,
    indicator = function(t, spec)
      local edge = get(spec.edge) or "bottom"
      return function(_, _, s)
        local across = edge == "top" or edge == "bottom"
        local long = function() return s.focused() and 3 * 2 * GRID or 2 * GRID end
        return draw.surface { anchors = { [edge] = true, [across and "horizontal_center" or "vertical_center"] = true,
            [edge .. "_margin"] = -4 }, size = "none", visible = s.running,
          width = across and long or 2 * GRID, height = across and 2 * GRID or long,
          fill = function() return s.attention() and P().warn or (s.focused() and accent() or ink()) end,
          behavior = { width = tone, height = tone } }
      end
    end,
    content = empty,
  }

  S.Workspaces = {
    background = function() return px.ground("sunk", { size = "small" }) end,
    indicator = function(t)
      return draw.surface { x = function() return t.current_x + GRID end, y = function() return t.current_y + GRID end,
        width = function() return t.current_width - 2 * GRID end, height = function() return t.current_height - 2 * GRID end,
        size = "small", visible = function() return t.current > 0 end, fill = accent,
        depth = px.shadow(), behavior = { x = travel, y = travel } }
    end,
    item = function()
      return function(_, s)
        return draw.surface { anchors = { center_in = true }, width = 3 * GRID, height = 3 * GRID, z = 1, size = "none",
          fill_motion = tone, fill = function()
            local p = P()
            if s.current() then return p.accent_ink end
            if s.target() then return p.accent_fill end
            if s.urgent() then return p.bad end
            return fade(p.ink, s.occupied() and 0.9 or (s.hovered() and 0.55 or 0.3))
          end }
      end
    end,
    content = empty,
  }

  S.TrayItem = {
    background = function(t)
      return draw.surface { anchors = { fill = true }, size = "small", t = t, focus = true, motion = tone,
        states = { hover = function() return P().accent_soft end, press = wash(0.16) },
        on = { press = function() return t.down or t.menu_open end } }
    end,
    icon = function(t, spec)
      return draw.icon(spec.icon or "apps", 16 * math.max(1, math.floor((spec.size or 28) * 0.6 / 16)), ink,
        { anchors = { center_in = true } })
    end,
    badge = function(t)
      return draw.surface { anchors = { top = true, right = true, top_margin = 2, right_margin = 2 }, z = 2,
        width = 3 * GRID, height = 3 * GRID, size = "none", visible = function() return t.attention end,
        fill = function() return P().bad end }
    end,
    content = empty,
  }

  -- A plate that jumps to the current entry in held steps.
  local function plate(props)
    props.size, props.fill = props.size or "small", props.fill or function() return P().accent_soft end
    return draw.surface(props)
  end

  -- The caption's and the filters' rooms: the configuration's nodes, as they are.
  local function room(t, spec, y, h)
    local pad = spec.padding or 12
    return ui.Item { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
      y = function() return t[y] end, height = function() return t[h] end, visible = function() return t[h] > 0 end }
  end

  S.Launcher = {
    background = function() return px.ground("float") end,
    caption = function(t, spec) return room(t, spec, "caption_y", "caption_height") end,
    field = function(t, spec)
      local pad = spec.padding or 12
      return px.ground("sunk", { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.field_y end, height = spec.field_height or 44,
        draw.icon("search", 16, dim, { anchors = { left = true, vertical_center = true, left_margin = 12 } }) })
    end,
    filters = function(t, spec) return room(t, spec, "filters_y", "filters_height") end,
    highlight = function(t, spec)
      local pad = spec.padding or 12
      return plate { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.current_y end, height = function() return t.current_height end,
        fill = accent, visible = function() return t.current > 0 end, behavior = { y = travel } }
    end,
    result = function()
      return function(_, entry, s)
        local function own(plain) return function() return s.current() and P().accent_ink or plain() end end
        local row = ui.Item { anchors = { fill = true } }
        local function wide() return math.max(1, (row.layout_width or 0) - 60) end
        for _, node in ipairs {
          draw.surface { anchors = { fill = true }, size = "small", fill = wash(0.08),
            visible = function() return s.hovered() and not s.current() end },
          draw.icon(entry.icon or "apps", 24, own(ink),
            { anchors = { left = true, vertical_center = true, left_margin = 12 } }),
          ui.Column { x = 48, anchors = { vertical_center = true }, gap = 0,
            draw.text { text = function() local e = s.entry() return tostring(e.title or e.name or "") end,
              width = wide, color = own(ink), elide = "right" },
            draw.text { text = function() local e = s.entry() return tostring(e.subtitle or e.description or "") end,
              visible = function() local e = s.entry() return (e.subtitle or e.description) ~= nil end,
              width = wide, font_size = theme.size.small, color = own(dim), elide = "right" } },
        } do ui.reparent(node, row) end
        return row
      end
    end,
    empty = function(t, spec)
      return draw.text { text = spec.empty_text or "No results", color = dim, y = function() return t.list_y + 24 end,
        anchors = { horizontal_center = true }, visible = function() return t.empty and t.query ~= "" end }
    end,
    content = empty,
  }

  S.WindowSwitcher = {
    background = function() return px.ground("float", { size = "large" }) end,
    highlight = function(t, spec)
      return plate { x = function() return t.current_x - 4 end, y = function() return t.current_y - 4 end,
        width = function() return t.current_width + 8 end, height = function() return t.current_height + 8 end,
        size = "medium", visible = function() return t.current > 0 end, fill = function() return P().accent_soft end,
        border = { color = accent }, behavior = { x = travel, y = travel, width = travel, height = travel } }
    end,
    item = function(t, spec)
      local w = spec.item_width or 120
      return function(_, entry, s)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true }, size = "medium", fill = wash(0.06),
            visible = function() return s.hovered() and not s.current() end },
          ui.Column { anchors = { center_in = true }, gap = 8, align = "center",
            draw.icon(entry.icon or "web_asset", 48, ink),
            draw.text { text = tostring(entry.app or entry.title or ""), width = w - 16, elide = "right",
              horizontal_alignment = "center", font_size = theme.size.small, color = dim } } }
      end
    end,
    title = function(t, spec)
      local pad = spec.padding or 16
      return draw.text { anchors = { left = true, right = true, bottom = true, left_margin = pad, right_margin = pad },
        height = spec.title_height or 32, horizontal_alignment = "center", vertical_alignment = "center",
        elide = "right", font_weight = 700, text = function() return t.title end }
    end,
    content = empty,
  }

  local function critical(t) return t.urgency == "critical" end
  S.Notification = {
    background = function(t)
      return px.ground("float", { focus = function() return t.visual_focus == true end })
    end,
    urgency = function(t)
      return draw.surface { anchors = { left = true, top = true, bottom = true, top_margin = 10, bottom_margin = 10,
        left_margin = GRID }, width = GRID, z = 1, size = "none", visible = function() return critical(t) end,
        fill = function() return P().bad end }
    end,
    icon = function(t, spec)
      local size, pad = spec.icon_size or 32, spec.padding or 12
      local function tint() return critical(t) and P().bad or accent() end
      return draw.surface { x = pad, y = pad, width = size, height = size, size = "small", z = 1, fill = tint,
        draw.icon(spec.icon or "notifications", 16, function() return P().accent_ink end,
          { anchors = { center_in = true } }) }
    end,
    close = function(t, spec)
      local size, pad = spec.close_size or 24, spec.padding or 12
      return draw.surface { anchors = { top = true, right = true, top_margin = pad - 4, right_margin = pad - 4 },
        width = size, height = size, size = "small", z = 1,
        fill = function() return fade(P().ink, t.close_hovered and 0.1 or 0) end,
        draw.icon("close", 16, dim, { anchors = { center_in = true } }) }
    end,
    progress = function(t, spec, node)
      local inset, block, gap = theme.radius.large or 6, 4, 2
      local bar = px.row { anchors = { left = true, bottom = true, left_margin = inset, bottom_margin = 3 },
        width = 0, z = 1, visible = false, block = block, gap = gap, color = function() return fade(accent(), 0.6) end }
      local running
      morf.effect("pixel.notification.progress." .. tostring(bar), function()
        local ms, total = t.remaining, t.timeout
        local _ = t.serial
        local whole = math.max(0, (node.layout_width or 0) - 2 * inset)
        if running then running:stop() running = nil end
        bar.visible = ms >= 0 and total > 0
        if not bar.visible then return end
        local from = whole * math.min(1, ms / total)
        local blocks = math.max(1, math.floor(from / (block + gap)))
        bar.width = from
        running = morf.animation.play { { node = bar, property = "width", from = from, to = 0, duration = ms,
          easing = ("steps(%d)"):format(blocks) } }
      end, { owner = bar })
      return bar
    end,
    content = empty,
  }

  S.NotificationList = {
    background = function() return px.ground("float") end,
    header = function(t, spec)
      local pad = spec.padding or 12
      return draw.text { x = pad, y = pad / 2, height = spec.header_height or 40, vertical_alignment = "center",
        text = spec.title or "Notifications", font_weight = 700, font_size = theme.size.larger }
    end,
    empty = function(t, spec)
      local top = (spec.header_height or 40) + (spec.padding or 12)
      return ui.Column { anchors = { horizontal_center = true }, y = top + 8, gap = 4, align = "center",
        visible = function() return t.count == 0 end,
        draw.icon("notifications_off", 24, dim),
        draw.text { text = spec.empty_text or "No Notifications", color = dim } }
    end,
    content = empty,
  }
  local rows = require("skins.base.draw.desktop.center_rows")(draw, { dim = dim, title = function(text)
    return draw.text { text = text, font_weight = 700 }
  end })
  for _, part in ipairs { "section", "group", "undo", "more" } do S.NotificationList[part] = rows[part] end
end
