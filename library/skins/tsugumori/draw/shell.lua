-- Tsugumori desktop shell control skins.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local quick = draw.quick
  local WHITE = morf.color("#ffffff")
  local SHEEN = { angle = 180, stops = { WHITE:alpha(0.025), WHITE:alpha(0) } }

  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end

  local function hairline(p)
    if p.strong then return p.border end
    return p.line or fade(p.accent_fill or p.ink or p.window_fg, 0.16)
  end

  local function corner_marks(l, color, opacity, motion)
    local d = ("M0 0 H%g V1 H1 V%g H0 Z"):format(l, l)
    return ui.Item {
      anchors = { fill = true }, z = 4, opacity = opacity,
      behavior = motion and { opacity = motion } or nil,
      ui.Path { anchors = { left = true, top = true }, width = l, height = l,
        view_box = { 0, 0, l, l }, d = d, fill_color = color },
      ui.Path { anchors = { right = true, bottom = true }, width = l, height = l,
        view_box = { 0, 0, l, l }, d = d, rotation = 180, fill_color = color },
    }
  end

  -- Machined dual-line card surface with anodized sheen, outer keyline, inset hairline, and top catch-light.
  function S.shell_card(spec)
    spec = spec or {}
    local function base_of(p)
      local c = spec.color and get(spec.color) or (p.card_bg or p.surface_raised)
      return type(c) == "string" and morf.color(c) or c
    end
    return ui.Rect {
      anchors = { fill = true }, z = -1, radius = 0,
      color = function()
        local p = P()
        if spec.color then return get(spec.color) end
        return p.card_bg or p.surface_raised
      end,
      border_width = function() return P().strong and 2 or 1 end,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        return morf.color("#000000"):alpha(p.dark and 0.42 or 0.22)
      end,
      ui.Rect {
        anchors = { fill = true, margins = 2 }, z = 0, radius = 0,
        visible = function() return not P().strong end,
        gradient = function()
          local base = base_of(P())
          if not base or (base.a or 1) < 0.05 then return SHEEN end
          return { angle = 180, stops = { base:mix(WHITE, 0.025), base } }
        end,
      },
      ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 1, radius = 0, color = "transparent",
        border_width = 1,
        border_color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or hairline(p)
        end,
      },
      ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = 10, right_margin = 10, top_margin = 1 },
        z = 2, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or WHITE:alpha(p.dark and 0.07 or 0.55)
        end,
      },
    }
  end

  -- Sharp bar-lit toggle tile with anodized sheen, dual-line rim, calibration bar, and diagonal brackets.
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
    local motion = quick()
    local tile = ui.Rect {
      id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true }, radius = 0,
      color = function()
        local p = P()
        local base = p.surface_side or p.card_bg
        if on() then
          local wash = base:mix(p.accent_fill or p.accent_bg, 0.15)
          return pressed() and wash:mix(p.accent_fill or p.accent_bg, 0.10) or wash
        end
        if pressed() then return base:mix(p.ink or p.window_fg, 0.10) end
        if hovered() then return base:mix(p.ink or p.window_fg, 0.05) end
        return base
      end,
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        return morf.color("#000000"):alpha(on() and (p.dark and 0.35 or 0.22) or (p.dark and 0.38 or 0.20))
      end,
      behavior = { color = motion, border_color = motion },
      ui.Rect {
        anchors = { fill = true, margins = 2 }, z = 0, radius = 0,
        visible = function() return not P().strong end,
        gradient = SHEEN,
      },
      ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 1, radius = 0, color = "transparent",
        border_width = 1,
        border_color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          if on() then return (p.accent_fill or p.accent_bg):alpha(0.68) end
          if hovered() or pressed() then return (p.accent_fill or p.accent_bg):alpha(0.45) end
          return hairline(p)
        end,
        behavior = { border_color = motion },
      },
      ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = 3, right_margin = 2, top_margin = 1 },
        z = 2, height = 1,
        color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return WHITE:alpha(on() and (p.dark and 0.09 or 0.55) or (p.dark and 0.045 or 0.45))
        end,
        behavior = { color = motion },
      },
      ui.Rect {
        anchors = { left = true, top = true, bottom = true }, z = 3, width = 3,
        color = function() return P().accent_fill or P().accent_bg end,
        opacity = function() return on() and 1 or 0 end,
        behavior = { opacity = motion },
      },
      ui.Rect {
        anchors = { right = true, vertical_center = true, right_margin = 6 },
        z = 3, width = 4, height = 12,
        color = function() return (P().accent_fill or P().accent_bg):alpha(0.28) end,
        opacity = function() return on() and 1 or 0 end,
        behavior = { opacity = motion },
      },
      corner_marks(8, function() return P().accent_fill or P().accent_bg end,
        function() return on() and 1 or 0 end, motion),
    }
    return tile
  end

  -- Shell button delegating to Tsugumori's S.Press button.
  function S.shell_button(t, spec)
    local bspec = {}
    for k, v in pairs(spec) do bspec[k] = v end
    bspec.widget = "button"
    if not bspec.variant then
      local tone = get(bspec.tone)
      if tone == "primary" or bspec.suggested == true then
        bspec.variant = "suggested"
      elseif tone == "destructive" or tone == "error" then
        bspec.variant = "destructive"
      elseif bspec.flat == true then
        bspec.variant = "flat"
      end
    end
    if bspec.custom_color ~= true then
      bspec.color = nil
      bspec.ink = nil
    end
    return (draw.skins or S).Press(t, bspec)
  end

  -- Numbered HUD tab bar with dual-line depth on active and inactive plates.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local PAD = spec.pad or 0
    local Hh = spec.height or 54
    local motion = quick()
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
      x = ix, y = 2, width = iw, height = Hh - 4, radius = 0,
      color = function() return P().accent_fill or P().accent_bg end,
      behavior = { x = motion, width = motion, color = motion },
      ui.Rect {
        anchors = { left = true, right = true, top = true }, z = 1, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#ffffff"):alpha(0.24)
        end,
      },
      ui.Rect {
        anchors = { left = true, right = true, bottom = true }, z = 1, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(0.24)
        end,
      },
      corner_marks(6, function() return P().accent_fill or P().accent_bg end, 1),
    }

    local bg = ui.Rect {
      anchors = { fill = true }, radius = 0,
      color = function() return P().surface_side or P().card_bg end,
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        return morf.color("#000000"):alpha(p.dark and 0.38 or 0.20)
      end,
      ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 1, radius = 0, color = "transparent",
        border_width = 1,
        border_color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or hairline(p)
        end,
      },
      ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = 2, right_margin = 2, top_margin = 1 },
        z = 2, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#ffffff"):alpha(p.dark and 0.05 or 0.45)
        end,
      },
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
          if s.current() then return p.accent_ink or p.accent_fg end
          return p.dim_fg or fade(p.window_fg, 0.68)
        end
        local label_text = ("%02d | %s"):format(i, tostring(entry.name or ""):upper())
        return ui.Item {
          anchors = { fill = true },
          ui.Rect {
            anchors = { fill = true, margins = 2 }, radius = 0,
            color = function()
              if s.hovered() and not s.current() then return fade(P().window_fg, 0.06) end
              return "transparent"
            end,
            border_width = 1,
            border_color = function()
              local p = P()
              if s.current() or p.strong then return morf.color("#00000000") end
              return s.hovered() and fade(p.accent_fill or p.accent_bg, 0.45) or morf.color("#000000"):alpha(0.22)
            end,
            behavior = { color = motion, border_color = motion },
          },
          i > 1 and ui.Rect {
            x = 0, y = 10, width = 1, height = Hh - 20,
            color = function() return fade(hairline(P()), 0.55) end,
          } or ui.Item { width = 0, height = 0 },
          ui.Column {
            anchors = { center_in = true }, gap = 3, align = "center",
            ui.Item {
              width = 20, height = 20,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 18, ink, { id = name .. "-icon", anchors = { center_in = true } }),
            },
            not spec.icons_only and draw.text {
              text = label_text, font_size = theme.size.small,
              font_weight = 500, color = ink,
            } or ui.Item { width = 0, height = 0 },
          },
        }
      end,
    }
  end

  -- Recessed hatched gauge slider with tick ruler, haloed indicator needle, and zero-padded readout.
  function S.shell_slider(t, spec)
    local Hh = get(spec.height) or (spec.bar_height or 38)
    local ICON_W = spec.icon and 28 or 0
    local READ_W = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy = math.floor(Hh / 2)
    local K, bh = 6, 12
    local THUMB_W, THUMB_H = 5, 20
    local function rail_x() return ICON_W + math.floor(K / 2) end
    local function rail_w() return math.max(12, W() - ICON_W - READ_W - K - (READ_W > 0 and 10 or 0)) end
    local function fill_w() return rail_w() * clamp01(t.visual_position) end
    local function hx() return rail_x() + fill_w() - math.floor(THUMB_W / 2) end
    local by = cy - math.floor(bh / 2)

    local bg_node = ui.Item {
      x = rail_x, y = by, width = rail_w, height = bh + 6,
      ui.Rect {
        width = rail_w, height = bh, radius = 0,
        color = function() return fade(P().accent_fill or P().accent_bg, 0.08) end,
        border_width = 1, border_color = function() return hairline(P()) end,
        ui.Rect {
          anchors = { left = true, right = true, top = true, left_margin = 1, right_margin = 1, top_margin = 1 },
          z = 1, height = 1,
          color = function()
            local p = P()
            return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(p.dark and 0.36 or 0.14)
          end,
        },
        ui.Rect {
          anchors = { left = true, right = true, bottom = true, left_margin = 1, right_margin = 1, bottom_margin = 1 },
          z = 1, height = 1,
          color = function()
            local p = P()
            return p.strong and morf.color("#00000000") or morf.color("#ffffff"):alpha(p.dark and 0.06 or 0.45)
          end,
        },
      },
      ui.Path {
        y = bh + 2, width = rail_w, height = 4, fill_color = "transparent", stroke_width = 1,
        stroke_color = function() return fade(P().accent_fill or P().accent_bg, 0.35) end,
        d = function() return morf.geometry.ruler(rail_w(), 4, { pitch = 8, major = 5, min_count = 4 }) end,
      },
    }

    local fill_node = ui.Item {
      id = spec.id and spec.id .. "-level", clip = true,
      x = rail_x, y = by + 1, width = fill_w, height = bh - 2,
      ui.Rect { anchors = { fill = true }, color = function() return fade(P().accent_fill or P().accent_bg, 0.18) end },
      ui.Path {
        width = rail_w, height = bh - 2, fill_color = "transparent", stroke_width = 1.5,
        stroke_color = function() return P().accent_fill or P().accent_bg end,
        d = function() return morf.geometry.hatch(rail_w(), bh - 2, 5) end,
      },
      ui.Rect {
        anchors = { left = true, right = true, top = true }, z = 2, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(p.dark and 0.24 or 0.10)
        end,
      },
    }

    local handle = ui.Item {
      id = spec.id and spec.id .. "-handle",
      x = hx, y = cy - math.floor(THUMB_H / 2), width = THUMB_W, height = THUMB_H,
      ui.Rect {
        x = 0, y = 2, width = 1, height = THUMB_H - 4,
        color = function() return morf.color("#000000"):alpha(P().dark and 0.38 or 0.20) end,
      },
      ui.Rect {
        x = THUMB_W - 1, y = 2, width = 1, height = THUMB_H - 4,
        color = function() return morf.color("#000000"):alpha(P().dark and 0.38 or 0.20) end,
      },
      ui.Rect {
        x = 1, y = 1, width = THUMB_W - 2, height = THUMB_H - 2,
        color = function() return P().accent_fill or P().accent_bg end,
      },
      ui.Rect {
        x = 2, y = 2, width = 1, height = THUMB_H - 4,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or WHITE:alpha(0.42)
        end,
      },
      ui.Rect {
        x = 0, y = 0, width = THUMB_W, height = 2,
        color = function() return P().accent_fill or P().accent_bg end,
      },
      ui.Rect {
        x = 0, y = 0, width = THUMB_W, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or WHITE:alpha(0.32)
        end,
      },
      ui.Rect {
        x = 0, y = THUMB_H - 2, width = THUMB_W, height = 2,
        color = function() return P().accent_fill or P().accent_bg end,
      },
      ui.Rect {
        x = 0, y = THUMB_H - 1, width = THUMB_W, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(0.28)
        end,
      },
    }

    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = Hh },
      background = bg_node,
      fill = fill_node,
      handle = handle,
      second_handle = ring(t, 0),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 18, function() return P().dim_fg or P().window_fg end, {
        id = spec.id and spec.id .. "-icon",
        x = 0, y = cy - 9, width = 20, height = 20,
      })
    end
    if spec.label ~= false then
      slots.value_label = draw.text {
        id = spec.id and spec.id .. "-value",
        x = function() return W() - READ_W end, y = cy - 9, width = READ_W, height = 18,
        horizontal_alignment = "right",
        text = function()
          if spec.reading then return spec.reading(clamp01(t.position)) end
          return ("%03d"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end,
        font_size = theme.size.small,
        color = function() return P().dim_fg or P().window_fg end,
      }
    end
    return slots
  end
end
