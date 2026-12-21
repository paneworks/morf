-- The material skin's expressive shell archetypes: its tonal cards and
-- shape-shifting tiles, a pill search bar and pill rows for the launcher,
-- a workspace pill that grows over the current workspace, and the OSD's
-- level as a thick split track ended by a slim handle.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, quick = theme.P, draw.fade, draw.quick

  local function accent() local p = P() return p.accent_fill or p.accent_bg end
  local function tonal() local p = P() return p.highest or p.surface_side or fade(p.window_fg, 0.08) end
  local function area(t)
    return setmetatable({}, { __index = function(_, k)
      if k == "hovered" then return t.hovered end
      if k == "pressed" then return t.down end
    end })
  end
  local function card(radius) return function() return S.shell_card { radius = radius, z = 0 } end end

  S.Notification.background = card(16)
  S.NotificationList.background = card(28)
  S.Launcher.background = card(28)
  S.WindowSwitcher.background = card(28)

  S.QuickTile.background = function(t)
    return S.shell_tile { on = function() return t.active end, area = area(t), z = 0 }
  end

  S.Panel.background = function() return ui.Rect { anchors = { fill = true }, color = tonal } end

  S.Launcher.field = function(t, spec)
    local pad, high = spec.padding or 12, spec.field_height or 44
    return ui.Rect { anchors = { left = true, right = true, top = true, left_margin = pad, right_margin = pad,
        top_margin = pad }, height = high, radius = high / 2, color = tonal,
      draw.icon("search", 20, function() return P().window_fg end,
        { anchors = { left = true, vertical_center = true, left_margin = 12 } }) }
  end
  S.Launcher.highlight = function(t, spec)
    local pad, row = spec.padding or 12, spec.row_height or 44
    return ui.Rect { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
      y = function() return t.current_y end, height = row, radius = row / 2,
      visible = function() return t.current > 0 end, color = function() return P().accent_soft or fade(accent(), 0.18) end,
      behavior = { y = quick() } }
  end

  S.Workspaces.background = function(t, spec)
    local thick = math.min(spec.item_width or 24, spec.item_height or 24) + 2 * (spec.padding or 4)
    return ui.Rect { anchors = { fill = true }, radius = thick / 2, color = tonal }
  end
  S.Workspaces.indicator = function(t)
    return ui.Rect { x = function() return t.current_x - 4 end, y = function() return t.current_y end,
      width = function() return t.current_width + 8 end, height = function() return t.current_height end,
      radius = function() return t.current_height / 2 end, visible = function() return t.current > 0 end,
      color = accent, behavior = { x = quick(), width = quick() } }
  end

  S.Osd.background = card(28)
  S.Osd.track = function(t, spec, node)
    local left, right = 52, 56
    local function span() return math.max(0, (node.layout_width or 0) - left - right) end
    return ui.Rect { anchors = { right = true, vertical_center = true, right_margin = right }, height = 16, radius = 8,
      width = function() return math.max(0, span() * (1 - t.fraction) - 6) end, color = tonal,
      behavior = { width = quick() } }
  end
  S.Osd.fill = function(t, spec, node)
    local left, right = 52, 56
    local function split() return math.max(0, (node.layout_width or 0) - left - right) * t.fraction end
    return ui.Item { anchors = { left = true, vertical_center = true, left_margin = left }, height = 28, z = 1,
      width = function() return split() end, behavior = { width = quick() },
      ui.Rect { anchors = { left = true, vertical_center = true }, height = 16, radius = 8,
        width = function() return math.max(0, split() - 6) end,
        color = function() return t.over and P().warning_bg or (t.muted and fade(accent(), 0.4) or accent()) end },
      ui.Rect { anchors = { right = true, vertical_center = true }, width = 4, height = 28, radius = 2, color = accent } }
  end
end
