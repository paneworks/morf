-- The tsugumori skin's shell archetypes as instruments: its matte cards
-- and tiles, square bars with a keyline, a current row marked by an accent
-- edge, numbered workspaces underlined in the accent, the OSD's level as a
-- needle along a ticked rule, and a notification's urgency as its edge.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, quick = theme.P, draw.fade, draw.quick
  -- The ticks along an OSD's rule.
  local TICKS = 11

  local function accent() local p = P() return p.accent_fill or p.accent_bg end
  local function ink() local p = P() return p.ink or p.window_fg end
  local function line() local p = P() return p.strong and p.border or (p.line or fade(ink(), 0.18)) end
  local function area(t)
    return setmetatable({}, { __index = function(_, k)
      if k == "hovered" then return t.hovered end
      if k == "pressed" then return t.down end
    end })
  end
  local function card() return S.shell_card { z = 0 } end
  --- A row marked current: a faint accent wash and the accent along its start.
  local function marked(props)
    props.color = function() return fade(accent(), 0.12) end
    props[#props + 1] = ui.Rect { anchors = { left = true, top = true, bottom = true }, width = 3, color = accent }
    return ui.Rect(props)
  end

  S.Notification.background = card
  S.NotificationList.background = card
  S.Launcher.background = card
  S.WindowSwitcher.background = card
  S.Osd.background = card

  S.QuickTile.background = function(t)
    return S.shell_tile { on = function() return t.active end, area = area(t), z = 0 }
  end

  S.Panel.background = function(t)
    local H = require("skins.base.draw.desktop.parts")(theme, draw)
    return ui.Rect { anchors = { fill = true }, color = function() return P().surface_side or P().headerbar_bg end,
      ui.Rect { anchors = H.side(t.edge, true), width = 1, height = 1, color = line } }
  end

  S.Notification.urgency = function(t)
    return ui.Rect { anchors = { left = true, top = true, bottom = true }, width = 3, z = 2,
      color = function()
        if t.urgency == "critical" then return P().destructive_bg end
        return t.urgency == "low" and line() or accent()
      end }
  end

  S.Launcher.highlight = function(t, spec)
    local pad = spec.padding or 12
    return marked { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
      y = function() return t.current_y end, height = spec.row_height or 44,
      visible = function() return t.current > 0 end, behavior = { y = quick() } }
  end
  S.WindowSwitcher.highlight = function(t, spec)
    return marked { x = function() return t.current_x end, y = function() return t.current_y end,
      width = spec.item_width or 120, height = spec.item_height or 120,
      visible = function() return t.current > 0 end, behavior = { x = quick(), y = quick() } }
  end

  S.Workspaces.background = function() return ui.Item { anchors = { fill = true } } end
  S.Workspaces.indicator = function(t)
    return ui.Rect { x = function() return t.current_x + 4 end, width = function() return t.current_width - 8 end,
      y = function() return t.current_y + t.current_height - 2 end, height = 2,
      visible = function() return t.current > 0 end, color = accent, behavior = { x = quick() } }
  end
  S.Workspaces.item = function()
    return function(i, s)
      return draw.text { anchors = { center_in = true }, text = ("%02d"):format(i), font_size = theme.size.small,
        font_weight = function() return s.current() and 700 or 400 end,
        color = function()
          if s.current() then return P().accent_text or accent() end
          if s.urgent() then return P().destructive end
          return fade(ink(), s.occupied() and 0.85 or (s.hovered() and 0.6 or 0.35))
        end }
    end
  end

  S.Osd.track = function()
    local rule = ui.Item { anchors = { left = true, right = true, vertical_center = true, left_margin = 52,
      right_margin = 56 }, height = 12 }
    ui.reparent(ui.Rect { anchors = { left = true, right = true, vertical_center = true }, height = 1, color = line }, rule)
    for i = 0, TICKS - 1 do
      ui.reparent(ui.Rect { x = function() return math.floor(((rule.layout_width or 0) - 1) * i / (TICKS - 1)) end,
        y = i % 5 == 0 and 0 or 3, width = 1, height = i % 5 == 0 and 12 or 6, color = line }, rule)
    end
    return rule
  end
  S.Osd.fill = function(t, spec, node)
    local function span() return math.max(0, (node.layout_width or 0) - 108) end
    return ui.Item { anchors = { left = true, vertical_center = true, left_margin = 52 }, height = 16, z = 1,
      width = function() return span() * t.fraction end, behavior = { width = quick() },
      ui.Rect { anchors = { left = true, right = true, vertical_center = true }, height = 2,
        color = function() return t.over and P().warning_bg or (t.muted and line() or accent()) end },
      ui.Rect { anchors = { right = true, top = true, bottom = true }, width = 2,
        color = function() return t.over and P().warning_bg or accent() end } }
  end
  S.Osd.value_label = function(t)
    return draw.text { anchors = { right = true, vertical_center = true, right_margin = 14 }, width = 40,
      horizontal_alignment = "right", font_size = theme.size.small, color = function() return P().accent_text or accent() end,
      text = function() return ("%03d"):format(math.floor(t.level * 100 + 0.5)) end }
  end
end
