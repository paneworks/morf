-- Pixel desktop shell control skins: full-square pixel surfaces with
-- accent-filled corner pixel blocks, hard pixel shadows, subtle Bayer
-- checkerboard dither accents, and 16x16 pixel-art sprites.
local morf = require("morf")
local ui = require("morf.ui")
local geom = require("skins.pixel.geom")

return function(S, theme, draw)
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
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
    return p.line or fade(p.ink or p.window_fg, p.dark and 0.20 or 0.18)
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

  -- Full-square card with hard 2px pixel shadow, crisp 1px border, subtle
  -- inner bevels, and 3-block accent-filled corner pixels.
  function S.shell_card(spec)
    spec = spec or {}
    if spec.color == "transparent" then
      return ui.Item { anchors = { fill = true }, z = -1 }
    end
    return geom.surface {
      z = -1,
      tier = 2,
      shadow = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.40 or 0.14)
      end,
      shadow_x = 2,
      shadow_y = 2,
      fill = function()
        local p = P()
        if spec.color then return get(spec.color) end
        return p.card_bg or p.surface_raised
      end,
      top_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#ffffff"):alpha(p.dark and 0.08 or 0.55)
      end,
      bottom_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.24 or 0.10)
      end,
      border = function() return hairline(P()) end,
      corners = function() return P().accent_fill or P().accent_bg end,
    }
  end

  -- Full-square quick-settings tile with collapsible hard 2px pixel shadow,
  -- accent-filled corner pixel blocks (3-block when active, 1-block when
  -- idle), subtle right-edge dither band, and 4x4 status LED.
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

    local body = geom.surface {
      z = 1,
      tier = 1,
      translate_y = function() return pressed() and 2 or 0 end,
      behavior = { translate_y = motion },
      fill = function()
        local p = P()
        local base = p.surface_side or p.card_bg
        if on() then
          local wash = base:mix(p.accent_fill or p.accent_bg, 0.15)
          if pressed() then return wash:mix(p.accent_fill or p.accent_bg, 0.10) end
          if hovered() then return wash:mix(p.accent_fill or p.accent_bg, 0.05) end
          return wash
        end
        if pressed() then return base:mix(p.ink or p.window_fg, 0.10) end
        if hovered() then return base:mix(p.ink or p.window_fg, 0.05) end
        return base
      end,
      fill_behavior = { color = motion, border_color = motion },
      dither = function() return (P().accent_fill or P().accent_bg):alpha(0.14) end,
      dither_opacity = function() return on() and 1 or 0 end,
      dither_behavior = { opacity = motion },
      dither_band = 18,
      top_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        if on() then return morf.color("#ffffff"):alpha(p.dark and 0.10 or 0.45) end
        return morf.color("#ffffff"):alpha(p.dark and 0.06 or 0.35)
      end,
      bottom_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.22 or 0.10)
      end,
      bevel_behavior = { fill_color = motion },
      border = function()
        local p = P()
        if on() then return (p.accent_fill or p.accent_bg):alpha(0.86) end
        if hovered() or pressed() then return (p.accent_fill or p.accent_bg):alpha(0.55) end
        return hairline(p)
      end,
      corners = function()
        local p = P()
        return p.accent_fill or p.accent_bg
      end,
      corners_behavior = { fill_color = motion },
    }

    -- Extra 2-step accent corner blocks revealed when active.
    ui.reparent(geom.sized_path({
      z = 5,
      fill_color = function() return P().accent_fill or P().accent_bg end,
      opacity = function() return on() and 1 or 0 end,
      behavior = { opacity = motion },
    }, function(w, h) return geom.corner_d(w, h, 2) end), body)

    ui.reparent(ui.Rect {
      anchors = { left = true, top = true, bottom = true, left_margin = 2, top_margin = 8, bottom_margin = 8 },
      z = 5, width = 2, radius = 0,
      color = function()
        local p = P()
        return (p.accent_fill or p.accent_bg):alpha(p.dark and 0.80 or 0.85)
      end,
      opacity = function() return on() and 1 or 0 end,
      behavior = { opacity = motion, color = motion },
    }, body)

    ui.reparent(ui.Rect {
      anchors = { right = true, top = true, right_margin = 8, top_margin = 8 },
      z = 6, width = 4, height = 4, radius = 0,
      color = function()
        local p = P()
        return on() and (p.accent_fill or p.accent_bg) or fade(p.ink or p.window_fg, 0.20)
      end,
      behavior = { color = motion },
    }, body)

    local shadow = ui.Rect {
      z = 0,
      anchors = { fill = true },
      radius = 0,
      translate_x = 2,
      translate_y = 2,
      color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.42 or 0.16)
      end,
      opacity = function() return pressed() and 0 or 1 end,
      behavior = { opacity = motion },
    }

    return ui.Item {
      id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true },
      shadow, body,
    }
  end

  -- Full-square recessed pixel tab tray with accent-filled corner pixels,
  -- 1px dividers, raised square active tab plate, and 16x16 sprites.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local PAD = spec.pad or 0
    local Hh = spec.height or 54
    local motion = step_motion(120, 3)

    local function width()
      local w = get(spec.width_of) or t.width
      return w > 0 and w or 360
    end
    local function slot() return math.max(1, math.floor((width() - 2 * PAD) / math.max(1, #list))) end
    local function ix()
      local c = math.max(1, t.current)
      return math.floor((growing and 0 or PAD) + (c - 1) * slot() + 3)
    end
    local function iw() return math.max(8, math.floor(slot() - 6)) end

    local indicator = geom.surface {
      id = spec.tab_id and spec.tab_id .. "-tab-indicator",
      x = ix, y = 3, width = iw, height = Hh - 6,
      anchors = nil,
      tier = 1,
      behavior = { x = motion, width = motion },
      fill = function()
        local p = P()
        return p.accent_soft or (p.surface_side or p.card_bg):mix(p.accent_fill or p.accent_bg, 0.15)
      end,
      fill_behavior = { color = motion, border_color = motion },
      top_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#ffffff"):alpha(p.dark and 0.11 or 0.45)
      end,
      border = function() return (P().accent_fill or P().accent_bg):alpha(0.84) end,
      corners = function() return P().accent_fill or P().accent_bg end,
    }
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, bottom = true, left_margin = 2, right_margin = 2, bottom_margin = 1 },
      z = 5, height = 2, radius = 0,
      color = function() return P().accent_fill or P().accent_bg end,
    }, indicator)

    local bg = geom.surface {
      tier = 1,
      fill = function() return P().surface_side or P().card_bg end,
      top_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.32 or 0.14)
      end,
      bottom_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#ffffff"):alpha(p.dark and 0.06 or 0.40)
      end,
      border = function() return hairline(P()) end,
      corners = function() return P().accent_fill or P().accent_bg end,
    }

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
            anchors = { fill = true, margins = 3 }, radius = 0,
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

  -- Floating segmented LED slider with individually beveled pixel blocks and
  -- a full-square vertical fader cap with accent corner pixels.
  function S.shell_slider(t, spec)
    local Hh = get(spec.height) or (spec.bar_height or 38)
    local ICON_W = spec.icon and 28 or 0
    local READ_W = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy = math.floor(Hh / 2)

    local K = 8
    local THUMB_W, THUMB_H = 8, 20
    local function rail_x() return ICON_W + math.floor(K / 2) end
    local function rail_w() return math.max(12, math.floor(W() - ICON_W - READ_W - K - (READ_W > 0 and 10 or 0))) end
    local function fill_w() return math.floor(rail_w() * clamp01(t.visual_position) + 0.5) end
    local function hx() return math.floor(rail_x() + fill_w() - math.floor(THUMB_W / 2)) end

    local bw = (MT and MT.block) or 6
    local step = bw + ((MT and MT.gap) or 2)
    local bh = 10
    local function seg_path(limit, y0, h)
      local parts, x = {}, 0
      while x + 2 <= limit do
        local seg = math.min(bw, limit - x)
        parts[#parts + 1] = ("M%d %dh%dv%dH%dZ"):format(x, y0, seg, h, x)
        x = x + step
      end
      return #parts > 0 and table.concat(parts, " ") or "M0 0"
    end

    local bg_node = ui.Item {
      x = rail_x, y = cy - math.floor(bh / 2), width = rail_w, height = bh,
      ui.Path {
        anchors = { fill = true },
        view_box = function() return { 0, 0, math.max(1, rail_w()), bh } end,
        d = function() return seg_path(rail_w(), 0, bh) end,
        fill_color = function() return fade(P().ink or P().window_fg, 0.14) end,
      },
      ui.Path {
        anchors = { fill = true },
        view_box = function() return { 0, 0, math.max(1, rail_w()), bh } end,
        d = function() return seg_path(rail_w(), 0, 1) end,
        fill_color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return morf.color("#000000"):alpha(p.dark and 0.24 or 0.14)
        end,
      },
      ui.Path {
        anchors = { fill = true },
        view_box = function() return { 0, 0, math.max(1, rail_w()), bh } end,
        d = function() return seg_path(rail_w(), bh - 1, 1) end,
        fill_color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return morf.color("#ffffff"):alpha(p.dark and 0.05 or 0.35)
        end,
      },
    }

    local fill_node = ui.Item {
      id = spec.id and spec.id .. "-level",
      x = rail_x, y = cy - math.floor(bh / 2), width = rail_w, height = bh,
      ui.Path {
        anchors = { fill = true },
        view_box = function() return { 0, 0, math.max(1, rail_w()), bh } end,
        d = function() return seg_path(fill_w(), 0, bh) end,
        fill_color = function() return P().accent_fill or P().accent_bg end,
      },
      ui.Path {
        anchors = { fill = true },
        view_box = function() return { 0, 0, math.max(1, rail_w()), bh } end,
        d = function() return seg_path(fill_w(), 0, 1) end,
        fill_color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return morf.color("#ffffff"):alpha(p.dark and 0.14 or 0.28)
        end,
      },
      ui.Path {
        anchors = { fill = true },
        view_box = function() return { 0, 0, math.max(1, rail_w()), bh } end,
        d = function() return seg_path(fill_w(), bh - 1, 1) end,
        fill_color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return morf.color("#000000"):alpha(p.dark and 0.18 or 0.14)
        end,
      },
    }

    local handle = geom.surface {
      id = spec.id and spec.id .. "-handle",
      x = hx, y = cy - math.floor(THUMB_H / 2), width = THUMB_W, height = THUMB_H,
      anchors = nil,
      tier = "notch1",
      shadow = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.48 or 0.20)
      end,
      shadow_x = 2,
      shadow_y = 2,
      fill = function()
        local p = P()
        return p.surface_side or p.card_bg
      end,
      top_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#ffffff"):alpha(p.dark and 0.14 or 0.45)
      end,
      bottom_bevel = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.30 or 0.20)
      end,
      border = function()
        local p = P()
        return (p.ink or p.window_fg):alpha(0.78)
      end,
      corners = function() return P().accent_fill or P().accent_bg end,
    }
    ui.reparent(ui.Rect {
      anchors = { center_in = true },
      z = 6, width = 2, height = 10, radius = 0,
      color = function() return P().ink or P().window_fg end,
    }, handle)

    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = Hh },
      background = bg_node,
      fill = fill_node,
      handle = handle,
      second_handle = ring(t, 0),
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
