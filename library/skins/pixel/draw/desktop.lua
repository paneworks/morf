-- The pixel skin's shell archetypes in blocks: its framed surfaces under
-- notifications, the launcher and the switcher, its tiles for quick
-- toggles; square bars and workspace blocks that move in steps, the OSD's
-- level as a row of lit blocks, and square keys that sink as they are hit.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade = theme.P, draw.fade
  -- How many blocks an OSD's level is drawn in, and the icon for each kind.
  local BLOCKS = 16
  local OSD_ICONS = { volume = { "volume_up", "volume_off" }, brightness = { "brightness_medium", "brightness_low" },
    microphone = { "mic", "mic_off" }, keyboard_brightness = { "keyboard", "keyboard" } }

  local function steps(ms, n)
    return theme.reduced and { duration = 0 } or { duration = ms, easing = ("steps(%d)"):format(n) }
  end
  local function accent() local p = P() return p.accent_fill or p.accent_bg end
  local function line() local p = P() return p.strong and p.border or (p.line or fade(p.window_fg, 0.2)) end
  local function area(t)
    return setmetatable({}, { __index = function(_, k)
      if k == "hovered" then return t.hovered end
      if k == "pressed" then return t.down end
    end })
  end
  local function card() return S.shell_card { z = 0 } end

  S.Notification.background = card
  S.NotificationList.background = card
  S.Launcher.background = card
  S.WindowSwitcher.background = card

  S.QuickTile.background = function(t)
    return S.shell_tile { on = function() return t.active end, area = area(t), z = 0 }
  end

  S.Panel.background = function(t)
    local H = require("skins.base.draw.desktop.parts")(theme, draw)
    return ui.Rect { anchors = { fill = true }, color = function() return P().headerbar_bg or P().window_bg end,
      ui.Rect { anchors = H.side(t.edge, true), width = 2, height = 2, color = line } }
  end

  S.Launcher.highlight = function(t, spec)
    local pad = spec.padding or 12
    return ui.Rect { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
      y = function() return t.current_y end, height = spec.row_height or 44,
      visible = function() return t.current > 0 end, color = function() return P().accent_soft or fade(accent(), 0.2) end,
      border_width = 1, border_color = accent, behavior = { y = steps(120, 3) } }
  end

  S.Workspaces.background = function()
    return ui.Rect { anchors = { fill = true }, color = function() return P().surface_side or P().card_bg end,
      border_width = 1, border_color = line }
  end
  S.Workspaces.indicator = function(t)
    return ui.Rect { x = function() return t.current_x + 2 end, y = function() return t.current_y + 2 end,
      width = function() return t.current_width - 4 end, height = function() return t.current_height - 4 end,
      visible = function() return t.current > 0 end, color = accent, behavior = { x = steps(120, 3), y = steps(120, 3) } }
  end
  S.Workspaces.item = function()
    return function(_, s)
      return ui.Rect { anchors = { center_in = true }, width = 6, height = 6, z = 1,
        color = function()
          local p = P()
          if s.current() then return p.accent_fg end
          if s.urgent() then return p.destructive_bg end
          return fade(p.ink or p.window_fg, s.occupied() and 0.9 or (s.hovered() and 0.55 or 0.3))
        end }
    end
  end

  S.Osd.background = function() return S.shell_card { z = 0 } end
  S.Osd.icon = function(t, spec)
    local name = function()
      if type(spec.icon) == "function" then return spec.icon(t.kind, t.muted) end
      if spec.icon then return spec.icon end
      local pair = OSD_ICONS[t.kind] or { t.kind, t.kind }
      return pair[t.muted and 2 or 1]
    end
    return draw.icon(name, 22, function() return P().ink or P().window_fg end,
      { anchors = { left = true, vertical_center = true, left_margin = 18 } })
  end
  S.Osd.track = function()
    return ui.Item { anchors = { left = true, right = true, vertical_center = true, left_margin = 52, right_margin = 56 },
      height = 10 }
  end
  S.Osd.fill = function(t, spec, node)
    local row = ui.Row { anchors = { left = true, vertical_center = true, left_margin = 52 }, gap = 2, z = 1 }
    local function cell() return math.max(2, ((node.layout_width or 0) - 108 - 2 * (BLOCKS - 1)) / BLOCKS) end
    for i = 1, BLOCKS do
      ui.reparent(ui.Rect { width = cell, height = 10,
        color = function()
          local lit = i <= math.ceil(t.fraction * BLOCKS - 0.01)
          if not lit then return fade(P().ink or P().window_fg, 0.14) end
          return t.over and P().warning_bg or (t.muted and fade(accent(), 0.4) or accent())
        end }, row)
    end
    return row
  end
  S.Osd.value_label = function(t)
    return draw.text { anchors = { right = true, vertical_center = true, right_margin = 14 }, width = 40,
      horizontal_alignment = "right", font_size = theme.size.small, color = function() return P().ink or P().window_fg end,
      text = function() return ("%03d"):format(math.floor(t.level * 100 + 0.5)) end }
  end

  S.Keyboard.key = function()
    return function(key)
      local function on() return key.accent or (key.lit and key.lit()) end
      local function ink() return on() and P().accent_fg or (P().ink or P().window_fg) end
      local face = ui.Rect { anchors = { fill = true, bottom_margin = 2 },
        translate_y = function() return key.down() and 2 or 0 end, behavior = { translate_y = steps(60, 2) },
        color = function()
          local p = P()
          if on() then return accent() end
          return (p.surface_side or p.card_bg):mix(p.window_fg, key.dim and 0 or 0.06)
        end, border_width = 1, border_color = line,
        key.icon and draw.icon(key.icon, math.floor(key.height * 0.4), ink, { anchors = { center_in = true } })
          or draw.text { anchors = { center_in = true }, text = key.label, color = ink,
            font_size = math.floor(key.height * (key.kind == "char" and 0.4 or 0.28)) } }
      return ui.Item { anchors = { fill = true },
        ui.Rect { anchors = { fill = true, top_margin = 2 }, color = function() return morf.color("#000000"):alpha(0.35) end },
        face }
    end
  end
end
