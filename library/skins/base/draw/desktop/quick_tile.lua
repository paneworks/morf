-- The base skin's quick-settings tile (the QuickTile archetype): a pill
-- filled with the accent while on, its icon, title and subtitle, and an
-- arrow past a hairline when it has details; and the shell's toggle tile,
-- its state ink and its tab bar, the parts of a quick-settings page.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade

  local function ink(t) return function() return t.active and P().accent_fg or P().window_fg end end

  S.QuickTile = {
    background = function(t, spec)
      local radius = (spec.height or 56) / 2
      return draw.surface { anchors = { fill = true }, size = "full", radius = radius, fill_motion = H.quick(),
        t = t, focus = true, fill = function()
          local p = P()
          if t.active then
            local c = p.accent_bg
            if t.down then return c:mix(p.shade or morf.color("#000000"), 0.2) end
            return t.hovered and c:mix(p.accent_fg, 0.08) or c
          end
          return fade(p.window_fg, t.down and 0.2 or (t.hovered and 0.14 or 0.1))
        end }
    end,
    indicator = function(t, spec)
      return ui.Rect { anchors = { right = true, top = true, bottom = true, right_margin = spec.detail_width or 40,
          top_margin = 14, bottom_margin = 14 }, width = require("lib.kit.tokens").hairline(), visible = function() return t.has_detail end,
        color = function() return fade(ink(t)(), 0.3) end }
    end,
    icon = function(t, spec)
      return draw.icon(spec.icon or "toggle_on", 20, ink(t), { anchors = { left = true, vertical_center = true,
        left_margin = 16 } })
    end,
    label = function(t, spec)
      local right = 12 + (spec.has_detail and (spec.detail_width or 40) or 0)
      return ui.Column { anchors = { left = true, right = true, vertical_center = true, left_margin = 48,
          right_margin = right }, gap = 0,
        draw.text { text = spec.title or "", font_weight = 700, font_size = theme.size.small, color = ink(t),
          elide = "right" },
        spec.subtitle and draw.text { text = spec.subtitle, font_size = theme.size.small, elide = "right",
          color = function() return fade(ink(t)(), 0.75) end } or ui.Item {} }
    end,
    detail = function(t, spec)
      local w = spec.detail_width or 40
      return ui.Item { anchors = { right = true, top = true, bottom = true }, width = w,
        visible = function() return t.has_detail end,
        draw.surface { anchors = { fill = true, margins = 6 }, size = "full", radius = (w - 12) / 2,
          fill = function() return fade(ink(t)(), t.detail_hovered and 0.12 or 0) end },
        draw.icon("chevron_right", 18, ink(t), { anchors = { center_in = true },
          rotation = function() return t.detail_open and 90 or 0 end, behavior = { rotation = H.quick() } }) }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  --- A toggle tile's ink as a binding: the accent's ink while `spec.on()`,
  --- else `spec.idle` or the window's.
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then return p.accent_ink or p.accent_fg end
      return spec.idle or p.ink or p.window_fg
    end
  end

  --- A quick-settings toggle tile: `on()`, `area` (its MouseArea) or
  --- `pressed()`, `id`, `z`, `anchors`.
  function S.shell_tile(spec)
    local on = spec.on or function() return false end
    local function pressed() return (spec.area and spec.area.pressed) or (spec.pressed and spec.pressed()) or false end
    local function hovered() return (spec.area and spec.area.hovered) or false end
    return draw.surface { id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true }, size = "large",
      radius = R.window or 15, fill_motion = H.quick(), fill = function()
        local p = P()
        if on() then
          local c = p.accent_bg or p.accent_fill
          if pressed() then return c:mix(p.shade or morf.color("#000000"), 0.20) end
          return hovered() and c:mix(p.accent_fg or p.accent_ink, 0.08) or c
        end
        local base = (p.card_bg or p.surface_raised):mix(p.window_fg, p.dark and 0.09 or 0.04)
        if pressed() then return base:mix(p.window_fg, 0.14) end
        return hovered() and base:mix(p.window_fg, 0.06) or base
      end,
      border = { width = 1, color = function()
        local p = P()
        if on() then return morf.color("#00000000") end
        if p.strong then return p.border end
        return p.dark and morf.color("#ffffff"):alpha(0.05) or (p.shade or morf.color("#000006")):alpha(0.09)
      end },
      shadow = { blur = 4, offset_y = 1, color = function()
        local p = P()
        return (p.shade or morf.color("#000006")):alpha(p.strong and 0 or (p.dark and 0.22 or 0.07))
      end },
      behavior = { stroke_color = H.quick() } }
  end

  --- A tab bar: `t.current`, `spec.items` (`{ name, icon, icon_build }`),
  --- `width_of`, `height` (54), `pad` (4), `growing`, `icons_only`,
  --- `item_id(i, entry)`, `tab_id`. Its slots for a Selection.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local pad, high = spec.pad or 4, spec.height or 54
    local function width() local w = H.get(spec.width_of) or t.width return w > 0 and w or 360 end
    local function slot() return math.max(1, (width() - 2 * pad) / math.max(1, #list)) end
    return {
      indicator = draw.surface { id = spec.tab_id and spec.tab_id .. "-tab-indicator",
        x = function() return (growing and 0 or pad) + (math.max(1, t.current) - 1) * slot() + 3 end,
        y = 4, width = function() return math.max(8, slot() - 6) end, height = high - 8, radius = R.small or 9,
        fill = function() return fade(P().window_fg, P().dark and 0.11 or 0.08) end,
        behavior = { x = H.quick(), width = H.quick() } },
      background = ui.Item { anchors = { fill = true } },
      container = function()
        if growing then return ui.Flex { anchors = { fill = true }, direction = "row", padding = 0 } end
        return ui.Item { anchors = { fill = true } }
      end,
      place = function(i)
        if growing then return { width = 10, height = high, layout = { grow = 1 } } end
        return { y = 0, height = high, width = slot, x = function() return pad + (i - 1) * slot() end }
      end,
      item = function(i, entry, s)
        local name = spec.item_id and spec.item_id(i, entry) or ("tab-" .. i)
        local function color() return s.current() and P().window_fg or H.dim() end
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true, margins = 4 }, radius = R.small or 9, fill_motion = H.quick(),
            fill = function() return (s.hovered() and not s.current()) and fade(P().window_fg, 0.06) or "transparent" end },
          ui.Column { anchors = { center_in = true }, gap = 3, align = "center",
            ui.Item { width = 20, height = 20,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 18, color, { id = name .. "-icon", anchors = { center_in = true } }) },
            not spec.icons_only and draw.text { text = entry.name or "", font_size = theme.size.small,
              font_weight = 600, color = color } or ui.Item { width = 0, height = 0 } } }
      end,
    }
  end
end
