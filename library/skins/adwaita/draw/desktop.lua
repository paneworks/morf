-- The adwaita skin's shell archetypes: notifications, the launcher, the
-- window switcher and the notification centre on its own cards, quick
-- toggles on its tiles, GNOME's workspace pill that stretches over the
-- current workspace, and the OSD's level in the accent.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, R, fade, quick = theme.P, theme.radius, draw.fade, draw.quick

  -- A control's hover and press read as a MouseArea's.
  local function area(t)
    return setmetatable({}, { __index = function(_, k)
      if k == "hovered" then return t.hovered end
      if k == "pressed" then return t.down end
    end })
  end
  local function card(radius) return function() return S.shell_card { radius = radius, z = 0 } end end

  S.Notification.background = card()
  S.NotificationList.background = card(R.window)
  S.Launcher.background = card(R.window)
  S.WindowSwitcher.background = card(R.window)

  S.QuickTile.background = function(t)
    return S.shell_tile { on = function() return t.active end, area = area(t), z = 0 }
  end

  S.Workspaces.indicator = function(t, spec)
    local dot = 8
    return ui.Rect { x = function() return t.current_x + 4 end, z = 1,
      y = function() return t.current_y + (t.current_height - dot) / 2 end,
      width = function() return math.max(dot, t.current_width - 8) end, height = dot, radius = dot / 2,
      visible = function() return t.current > 0 end, color = function() return P().window_fg end,
      behavior = { x = quick(), width = quick() } }
  end
  S.Workspaces.item = function()
    return function(_, s)
      return ui.Rect { anchors = { center_in = true }, width = 8, height = 8, radius = 4,
        visible = function() return not s.current() end,
        color = function()
          local p = P()
          if s.urgent() then return p.destructive_bg end
          return fade(p.window_fg, s.occupied() and 0.7 or (s.hovered() and 0.5 or 0.3))
        end, behavior = { color = quick() } }
    end
  end

  S.Osd.fill = function(t, spec, node)
    local left, right = 52, 56
    return ui.Rect { anchors = { left = true, vertical_center = true, left_margin = left }, height = 6, radius = 3,
      z = 1, width = function() return math.max(0, (node.layout_width or 0) - left - right) * t.fraction end,
      color = function()
        local p = P()
        if t.over then return p.warning_bg end
        return t.muted and fade(p.accent_bg, 0.4) or p.accent_bg
      end, behavior = { width = quick() } }
  end
end
