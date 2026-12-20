-- Pixel desktop shell control skins with dual-line optical depth and stepped motion.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local R = theme.radius
  local X = theme.extra or {}
  local MT = X.meter

  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end

  local function step_motion(ms, n)
    return theme.reduced and { duration = 0 } or { duration = ms, easing = ("steps(%d)"):format(n) }
  end

  local function hairline(p)
    if p.strong then return p.border end
    return p.line or fade(p.ink or p.window_fg, p.dark and 0.18 or 0.16)
  end

  local function keyline(p, dark_a, light_a)
    if p.strong then return p.border end
    return morf.color("#000000"):alpha(p.dark and dark_a or light_a)
  end

  -- Bright accent ink on active pixel tiles, standard ink when idle.
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then return p.accent_text or p.accent_fill end
      return spec.idle or p.ink or p.window_fg
    end
  end

  -- Dual-line card surface with outer dark keyline and inset hairline bevel.
  function S.shell_card(spec)
    spec = spec or {}
    local rad = R.large or 7
    if spec.color == "transparent" then
      return ui.Rect { anchors = { fill = true }, z = -1, radius = rad, color = "transparent" }
    end
    local card = ui.Rect {
      anchors = { fill = true }, z = -1,
      radius = rad,
      color = function()
        local p = P()
        if spec.color then return get(spec.color) end
        return p.card_bg or p.surface_raised
      end,
      border_width = function() return P().strong and 2 or 1 end,
      border_color = function() return keyline(P(), 0.42, 0.16) end,
    }
    draw.bevel(card, {
      radius = rad,
      top_alpha = 0.08,
      top_light_alpha = 0.55,
      light = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return fade(hairline(p), p.dark and 0.82 or 0.75)
      end,
    })
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, bottom = true, left_margin = rad, right_margin = rad, bottom_margin = 1 },
      z = 3, height = 1,
      color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.24 or 0.09)
      end,
    }, card)
    return card
  end

  -- Toggle tile with dual-line bevel, 2px stepped press sink, and recessed LED socket.
  function S.shell_tile(spec)
    local on = spec.on or function() return false end
    local function pressed()
      local a = spec.area
      return (a and a.pressed) or (spec.pressed and spec.pressed()) or false
    end
    local function hovered()
      local a = spec.area
      return (a and a.hovered) or false
    end
    local motion = step_motion(120, 3)
    local rad = R.small or 5

    local tile = ui.Rect {
      id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true },
      radius = rad,
      translate_y = function() return pressed() and 2 or 0 end,
      color = function()
        local p = P()
        local base = p.surface_side or p.card_bg
        if on() then
          local wash = base:mix(p.accent_fill or p.accent_bg, 0.16)
          if pressed() then return wash:mix(p.accent_fill or p.accent_bg, 0.10) end
          if hovered() then return wash:mix(p.accent_fill or p.accent_bg, 0.05) end
          return wash
        end
        if pressed() then return base:mix(p.ink or p.window_fg, 0.10) end
        if hovered() then return base:mix(p.ink or p.window_fg, 0.05) end
        return base
      end,
      border_width = function() return P().strong and 2 or 1 end,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        if on() then return (p.accent_fill or p.accent_bg):alpha(0.85) end
        if hovered() or pressed() then return (p.accent_fill or p.accent_bg):alpha(0.45) end
        return keyline(p, 0.38, 0.16)
      end,
      behavior = { color = motion, border_color = motion, translate_y = motion },
    }

    draw.bevel(tile, {
      radius = rad,
      light = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        if on() then return (p.accent_fill or p.accent_bg):alpha(p.dark and 0.16 or 0.24) end
        return fade(hairline(p), p.dark and 0.78 or 0.72)
      end,
      top_color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        if pressed() then return morf.color("#000000"):alpha(p.dark and 0.22 or 0.10) end
        if on() then return morf.color("#ffffff"):alpha(p.dark and 0.07 or 0.45) end
        return morf.color("#ffffff"):alpha(p.dark and 0.06 or 0.50)
      end,
    })
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, bottom = true, left_margin = rad, right_margin = rad, bottom_margin = 1 },
      z = 3, height = 1,
      color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        if pressed() then return morf.color("#ffffff"):alpha(p.dark and 0.06 or 0.35) end
        return morf.color("#000000"):alpha(p.dark and 0.24 or 0.10)
      end,
      behavior = { color = motion },
    }, tile)
    ui.reparent(ui.Rect {
      anchors = { left = true, top = true, bottom = true, left_margin = 2, top_margin = 8, bottom_margin = 8 },
      z = 4, width = 2, radius = 0,
      color = function()
        local p = P()
        return (p.accent_fill or p.accent_bg):alpha(p.dark and 0.75 or 0.85)
      end,
      opacity = function() return on() and 1 or 0 end,
      behavior = { opacity = motion, color = motion },
    }, tile)

    local socket = ui.Rect {
      anchors = { right = true, top = true, right_margin = 6, top_margin = 6 },
      z = 4, width = 6, height = 6, radius = 0,
      color = function()
        local p = P()
        if on() then return morf.color("#000000"):alpha(p.dark and 0.48 or 0.18) end
        return morf.color("#000000"):alpha(p.dark and 0.34 or 0.14)
      end,
      behavior = { color = motion },
    }
    local led = ui.Rect {
      anchors = { fill = true, margins = 1 }, radius = 0,
      color = function()
        local p = P()
        return on() and (p.accent_fill or p.accent_bg) or fade(p.ink or p.window_fg, 0.16)
      end,
      behavior = { color = motion },
    }
    ui.reparent(ui.Rect {
      anchors = { center_in = true }, width = 2, height = 2, radius = 0,
      color = function() return morf.color("#ffffff"):alpha(P().dark and 0.45 or 0.55) end,
      opacity = function() return on() and 1 or 0 end,
      behavior = { opacity = motion },
    }, led)
    ui.reparent(led, socket)
    ui.reparent(socket, tile)
    return tile
  end

  -- Recessed tab tray with pixel dividers, raised active plate, and sprite icons.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local PAD = spec.pad or 0
    local Hh = spec.height or 54
    local rad = R.toggle or 3
    local tray_rad = R.small or 5
    local motion = step_motion(120, 3)

    local function width()
      local w = get(spec.width_of) or t.width
      return w > 0 and w or 360
    end
    local function slot() return math.max(1, (width() - 2 * PAD) / math.max(1, #list)) end
    local function ix()
      local c = math.max(1, t.current)
      return (growing and 0 or PAD) + (c - 1) * slot() + 2
    end
    local function iw() return math.max(8, slot() - 4) end

    local indicator = ui.Rect {
      id = spec.tab_id and spec.tab_id .. "-tab-indicator",
      x = ix, y = 2, width = iw, height = Hh - 4,
      radius = rad,
      color = function()
        local p = P()
        return p.accent_soft or (p.surface_side or p.card_bg):mix(p.accent_fill or p.accent_bg, 0.16)
      end,
      border_width = 1,
      border_color = function()
        local p = P()
        return (p.accent_fill or p.accent_bg):alpha(0.82)
      end,
      behavior = { x = motion, width = motion, color = motion },
    }
    ui.reparent(ui.Rect {
      anchors = { fill = true, margins = 1 }, z = 1,
      radius = math.max(0, rad - 1),
      color = "transparent",
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        if p.dark then return (p.accent_fill or p.accent_bg):alpha(0.16) end
        return morf.color("#ffffff"):alpha(0.35)
      end,
    }, indicator)
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, top = true, left_margin = rad, right_margin = rad, top_margin = 1 },
      z = 2, height = 1,
      color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#ffffff"):alpha(p.dark and 0.12 or 0.58)
      end,
    }, indicator)
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, bottom = true, left_margin = rad, right_margin = rad, bottom_margin = 1 },
      z = 3, height = 2,
      color = function() return P().accent_fill or P().accent_bg end,
    }, indicator)

    local bg = ui.Rect {
      anchors = { fill = true },
      radius = tray_rad,
      color = function() return P().surface_side or P().card_bg end,
      border_width = function() return P().strong and 2 or 1 end,
      border_color = function() return keyline(P(), 0.42, 0.16) end,
    }
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, bottom = true, left_margin = tray_rad, right_margin = tray_rad, bottom_margin = -1 },
      z = 0, height = 1,
      color = function() return keyline(P(), 0.34, 0.12) end,
    }, bg)
    ui.reparent(ui.Rect {
      anchors = { fill = true, margins = 1 }, z = 1,
      radius = math.max(0, tray_rad - 1),
      color = "transparent",
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return fade(hairline(p), p.dark and 0.72 or 0.65)
      end,
    }, bg)
    draw.recess(bg, { radius = tray_rad, z = 2, dark_alpha = 0.28, light_alpha = 0.12, bottom_alpha = 0.05 })
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, top = true, left_margin = tray_rad, right_margin = tray_rad, top_margin = 2 },
      z = 2, height = 1,
      color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.18 or 0.07)
      end,
    }, bg)

    return {
      indicator = indicator,
      background = bg,
      container = function()
        if growing then return ui.Flex { anchors = { fill = true }, direction = "row", padding = 0 } end
        return ui.Item { anchors = { fill = true } }
      end,
      place = function(i)
        if growing then return { width = 10, height = Hh, layout = { grow = 1 } } end
        return { y = 0, height = Hh, width = slot, x = function() return PAD + (i - 1) * slot() end }
      end,
      item = function(i, entry, s)
        local name = spec.item_id and spec.item_id(i, entry) or ("tab-" .. i)
        local function ink()
          local p = P()
          if s.current() then return p.accent_text or p.accent_fill end
          return p.dim_fg or fade(p.window_fg, 0.65)
        end
        return ui.Item {
          anchors = { fill = true },
          ui.Rect {
            anchors = { fill = true, margins = 2 }, radius = rad,
            color = function()
              if s.hovered() and not s.current() then return fade(P().window_fg, 0.06) end
              return "transparent"
            end,
            behavior = { color = motion },
          },
          i > 1 and ui.Rect {
            x = 0, y = 10, width = 1, height = Hh - 20,
            color = function() return fade(hairline(P()), 0.45) end,
          } or ui.Item { width = 0, height = 0 },
          ui.Column {
            anchors = { center_in = true }, gap = 3, align = "center",
            ui.Item {
              width = 20, height = 20,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 16, ink, { id = name .. "-icon", anchors = { center_in = true } }),
            },
            not spec.icons_only and draw.text {
              text = entry.name or "", font_size = theme.size.small,
              font_weight = 500, color = ink,
            } or ui.Item { width = 0, height = 0 },
          },
        }
      end,
    }
  end

  -- Recessed segmented LED meter channel with beveled blocks and notched fader cap.
  function S.shell_slider(t, spec)
    local Hh = get(spec.height) or (spec.bar_height or 38)
    local ICON_W = spec.icon and 28 or 0
    local READ_W = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy = math.floor(Hh / 2)

    local K = 6
    local THUMB_W, THUMB_H = 4, 22
    local HALO_W, HALO_H = THUMB_W + 2, THUMB_H + 2
    local SLOT_PAD, SLOT_H = 2, 14
    local function rail_x() return ICON_W + math.floor(K / 2) end
    local function rail_w() return math.max(12, W() - ICON_W - READ_W - K - (READ_W > 0 and 10 or 0)) end
    local function fill_w() return rail_w() * clamp01(t.visual_position) end
    local function hx() return rail_x() + fill_w() - math.floor(HALO_W / 2) end

    local bw = (MT and MT.block) or 6
    local step = bw + ((MT and MT.gap) or 2)
    local bh = 10
    local function seg_path(limit, y0, h)
      local parts, x = {}, 0
      while x + 2 <= limit do
        local seg = math.min(bw, limit - x)
        parts[#parts + 1] = ("M%.1f %dh%.1fv%dH%.1fz"):format(x, y0, seg, h, x)
        x = x + step
      end
      return #parts > 0 and table.concat(parts, " ") or "M0 0"
    end

    local bg_node = ui.Rect {
      x = function() return rail_x() - SLOT_PAD end,
      y = cy - math.floor(SLOT_H / 2),
      width = function() return rail_w() + 2 * SLOT_PAD end,
      height = SLOT_H,
      radius = 2,
      color = function()
        local p = P()
        local base = p.field or p.surface_side or p.card_bg
        return base:mix(morf.color("#000000"), p.dark and 0.24 or 0.06)
      end,
      border_width = 1,
      border_color = function() return keyline(P(), 0.48, 0.20) end,
      ui.Item {
        x = SLOT_PAD, y = math.floor((SLOT_H - bh) / 2), width = rail_w, height = bh,
        ui.Path {
          anchors = { fill = true },
          d = function() return seg_path(rail_w(), 0, bh) end,
          fill_color = function() return fade(P().ink or P().window_fg, 0.12) end,
        },
        ui.Path {
          anchors = { fill = true },
          d = function() return seg_path(rail_w(), bh - 1, 1) end,
          fill_color = function()
            local p = P()
            return morf.color("#000000"):alpha(p.dark and 0.32 or 0.12)
          end,
        },
      },
    }
    draw.recess(bg_node, { radius = 2, z = 2, dark_alpha = 0.38, light_alpha = 0.16, bottom_alpha = 0.08, bottom_light_alpha = 0.55 })
    ui.reparent(ui.Rect {
      anchors = { left = true, top = true, bottom = true, left_margin = 1, top_margin = 1, bottom_margin = 1 },
      z = 2, width = 1,
      color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.28 or 0.10)
      end,
    }, bg_node)

    local fill_node = ui.Item {
      id = spec.id and spec.id .. "-level",
      x = rail_x, y = cy - math.floor(bh / 2), width = rail_w, height = bh,
      ui.Path {
        anchors = { fill = true },
        d = function() return seg_path(fill_w(), 0, bh) end,
        fill_color = function() return P().accent_fill or P().accent_bg end,
      },
      ui.Path {
        anchors = { fill = true },
        d = function() return seg_path(fill_w(), 0, 1) end,
        fill_color = function()
          local p = P()
          return morf.color("#ffffff"):alpha(p.dark and 0.26 or 0.38)
        end,
      },
      ui.Path {
        anchors = { fill = true },
        d = function() return seg_path(fill_w(), bh - 1, 1) end,
        fill_color = function()
          local p = P()
          return morf.color("#000000"):alpha(p.dark and 0.22 or 0.12)
        end,
      },
    }

    local handle = ui.Rect {
      id = spec.id and spec.id .. "-handle",
      x = hx, y = cy - math.floor(HALO_H / 2), width = HALO_W, height = HALO_H, radius = 0,
      color = function()
        local p = P()
        if p.dark then return morf.color("#000000"):alpha(0.72) end
        return morf.color("#ffffff"):alpha(0.82)
      end,
      ui.Rect {
        anchors = { fill = true, margins = 1 }, radius = 0,
        color = function()
          local p = P()
          return p.ink or p.window_fg
        end,
        ui.Rect {
          anchors = { left = true, right = true, top = true }, height = 1,
          color = function()
            local p = P()
            return morf.color("#ffffff"):alpha(p.dark and 0.35 or 0.18)
          end,
        },
        ui.Rect {
          anchors = { left = true, right = true, bottom = true }, height = 1,
          color = function() return morf.color("#000000"):alpha(0.24) end,
        },
        ui.Rect {
          anchors = { center_in = true }, width = 2, height = 2, radius = 0,
          color = function()
            local p = P()
            return p.dark and morf.color("#000000"):alpha(0.62) or morf.color("#ffffff"):alpha(0.70)
          end,
        },
      },
    }

    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = Hh },
      background = bg_node,
      fill = fill_node,
      handle = handle,
      second_handle = ring(t, R.small or 5),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 16, function() return P().dim_fg or P().window_fg end, {
        id = spec.id and spec.id .. "-icon",
        x = 0, y = cy - 10, width = 20, height = 20,
      })
    end
    if spec.label ~= false then
      slots.value_label = draw.text {
        id = spec.id and spec.id .. "-value",
        x = function() return W() - READ_W end, y = cy - 9, width = READ_W, height = 18,
        horizontal_alignment = "right",
        text = function()
          if spec.reading then return spec.reading(clamp01(t.position)) end
          return ("%d%%"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end,
        font_size = theme.size.small,
        color = function() return P().dim_fg or P().window_fg end,
      }
    end
    return slots
  end
end
