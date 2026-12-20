-- Material desktop shell control skins with whisper-subtle dual-line depth.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local R = theme.radius
  local quick = draw.quick

  local WHITE = morf.color("#ffffff")

  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end

  local function to_color(c)
    return type(c) == "string" and morf.color(c) or c
  end

  local function sheen(base, amount)
    local c = to_color(base)
    if not c or (c.a or 1) < 0.05 then return {} end
    local top = amount and amount > 0 and c:mix(WHITE, amount) or c
    return { angle = 180, stops = { { top, 0 }, { c, 1 } } }
  end

  local function dark_keyline(dark_a, light_a)
    return function()
      local p = P()
      if p.strong then return p.border end
      return morf.color("#000000"):alpha(p.dark and dark_a or light_a)
    end
  end

  -- Elevated tonal card with subtle overhead sheen, dual-line rim, and ambient shadow.
  function S.shell_card(spec)
    spec = spec or {}
    local rad = spec.radius or R.large or 18
    local function card_color()
      local p = P()
      if spec.color then return get(spec.color) end
      return p.card_bg or p.surface_raised
    end
    local card = ui.Rect {
      anchors = { fill = true }, z = -1,
      radius = rad,
      color = card_color,
      gradient = function()
        if P().strong then return {} end
        return sheen(card_color(), 0.035)
      end,
      border_width = function() return P().strong and 2 or 1 end,
      border_color = dark_keyline(0.24, 0.08),
      shadow_color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.22 or 0.08)
      end,
      shadow_blur = 10,
      shadow_offset_y = 2,
    }
    draw.bevel(card, {
      radius = rad,
      dark_alpha = 0.065,
      light_alpha = 0.48,
      top = false,
    })
    return card
  end

  -- Quick-settings toggle tile with M3 pill-to-squircle morph, active sheen, and dual-line cushion.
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
    local function rad() return on() and 16 or 28 end
    local function tile_color()
      local p = P()
      if on() then
        local c = p.accent_bg or p.accent_fill
        if pressed() then return c:mix(p.shade or morf.color("#000000"), 0.20) end
        return hovered() and c:mix(p.accent_fg or p.accent_ink, 0.08) or c
      end
      local base = p.highest or p.surface_side or p.card_bg
      if pressed() then return base:mix(p.window_fg, 0.14) end
      return hovered() and base:mix(p.window_fg, 0.06) or base
    end

    local tile = ui.Rect {
      id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true },
      radius = rad,
      color = tile_color,
      gradient = function()
        if P().strong then return {} end
        return sheen(tile_color(), on() and 0.035 or 0)
      end,
      border_width = function() return P().strong and 2 or 1 end,
      border_color = dark_keyline(0.22, 0.08),
      behavior = { color = motion, gradient = motion, border_color = motion, radius = motion },
    }
    ui.reparent(ui.Rect {
      anchors = { fill = true, margins = 1 }, z = 2,
      radius = function() return rad() - 1 end,
      color = "transparent",
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        if on() then return morf.color("#ffffff"):alpha(p.dark and 0.14 or 0.28) end
        return morf.color("#ffffff"):alpha(p.dark and 0.06 or 0.46)
      end,
      behavior = { radius = motion, border_color = motion },
    }, tile)
    return tile
  end

  -- Shell button delegating to Material's S.Press pill implementation.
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

  -- Material tab bar with etched dual-line groove and glowing specular indicator bar.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local PAD = spec.pad or 4
    local Hh = spec.height or 54
    local rad = R.small or 9
    local motion = quick()
    local function width()
      local w = get(spec.width_of) or t.width
      return w > 0 and w or 360
    end
    local function slot() return math.max(1, (width() - 2 * PAD) / math.max(1, #list)) end
    local function ix()
      local c = math.max(1, t.current)
      return (growing and 0 or PAD) + (c - 1) * slot() + 16
    end
    local function iw() return math.max(8, slot() - 32) end

    local indicator = ui.Rect {
      id = spec.tab_id and spec.tab_id .. "-tab-indicator",
      x = ix, y = Hh - 4, width = iw, height = 3,
      top_left_radius = 1.5, top_right_radius = 1.5,
      color = function() return P().accent_fill or P().accent_bg end,
      behavior = { x = motion, width = motion, color = motion },
      ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = 2, right_margin = 2 },
        height = 1,
        color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return morf.color("#ffffff"):alpha(p.dark and 0.24 or 0.45)
        end,
      },
    }

    local bg = ui.Item {
      anchors = { fill = true },
      ui.Rect {
        anchors = { left = true, right = true, bottom = true, bottom_margin = 1 }, height = 1,
        color = function()
          local p = P()
          return morf.color("#000000"):alpha(p.dark and 0.19 or 0.10)
        end,
      },
      ui.Rect {
        anchors = { left = true, right = true, bottom = true, bottom_margin = 0 }, height = 1,
        color = function()
          local p = P()
          return morf.color("#ffffff"):alpha(p.dark and 0.043 or 0.55)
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
          if s.current() then return p.accent_text or p.accent_fill end
          return p.dim_fg or fade(p.window_fg, 0.65)
        end
        local pill_h = math.min(24, math.max(20, Hh - 28))
        local col_y = spec.icons_only
          and math.max(2, math.floor((Hh - 5 - pill_h) / 2))
          or math.max(2, math.floor((Hh - 5 - pill_h - 16) / 2))
        return ui.Item {
          anchors = { fill = true },
          ui.Rect {
            anchors = { fill = true, margins = 4 }, radius = rad,
            color = function()
              if s.hovered() and not s.current() then return fade(P().window_fg, 0.06) end
              return "transparent"
            end,
            behavior = { color = motion },
          },
          ui.Column {
            anchors = { horizontal_center = true }, y = col_y, gap = 2, align = "center",
            ui.Item {
              width = 48, height = pill_h,
              ui.Rect {
                anchors = { fill = true }, radius = pill_h / 2,
                scale_x = function() return s.current() and 1 or 0.65 end,
                color = function()
                  local p = P()
                  if not s.current() then return morf.color("#00000000") end
                  return fade(p.accent_fill or p.accent_bg, p.dark and 0.16 or 0.14)
                end,
                behavior = { color = motion, scale_x = motion },
                ui.Rect {
                  anchors = { fill = true, margins = 1 }, radius = pill_h / 2 - 1,
                  color = "transparent", border_width = 1,
                  border_color = function()
                    local p = P()
                    if p.strong or not s.current() then return morf.color("#00000000") end
                    return WHITE:alpha(p.dark and 0.07 or 0.30)
                  end,
                  behavior = { border_color = motion },
                },
              },
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 18, ink, { id = name .. "-icon", anchors = { center_in = true } }),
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

  -- Expressive split-capsule slider with inner specular fill rim, recessed track, and keylined handle.
  function S.shell_slider(t, spec)
    local Hh = get(spec.height) or (spec.bar_height or 38)
    local READ_W = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy = math.floor(Hh / 2)
    local TR = math.min(30, math.max(22, Hh - 8))
    local rad = TR / 2
    local TH_W, TH_H, GAP = 4, TR + 6, 4
    local function rail_x() return 0 end
    local function rail_w() return math.max(20, W() - READ_W - (READ_W > 0 and 10 or 0)) end
    local function pos() return clamp01(t.visual_position) end
    local function split() return rail_w() * pos() end
    local function fill_w() return math.max(0, split() - GAP) end
    local function rem_x() return math.min(rail_w(), split() + GAP) end
    local function rem_w() return math.max(0, rail_w() - rem_x()) end

    local background = ui.Rect {
      x = rem_x, y = cy - math.floor(TR / 2), width = rem_w, height = TR, radius = rad,
      visible = function() return rem_w() > 0.5 end,
      color = function() return P().highest or P().track or fade(P().window_fg, 0.16) end,
      border_width = 1,
      border_color = dark_keyline(0.22, 0.08),
      ui.Rect {
        anchors = { fill = true, margins = 1 }, radius = math.max(0, rad - 1),
        color = "transparent", clip = true,
        visible = function() return rem_w() > 4 end,
        ui.Rect {
          anchors = { left = true, right = true, top = true }, height = 1,
          color = function()
            local p = P()
            if p.strong then return morf.color("#00000000") end
            return morf.color("#000000"):alpha(p.dark and 0.24 or 0.12)
          end,
        },
        ui.Rect {
          anchors = { left = true, right = true, bottom = true }, height = 1,
          color = function()
            local p = P()
            if p.strong then return morf.color("#00000000") end
            return morf.color("#ffffff"):alpha(p.dark and 0.06 or 0.42)
          end,
        },
      },
    }

    local fill = ui.Rect {
      id = spec.id and spec.id .. "-level",
      x = rail_x, y = cy - math.floor(TR / 2), width = fill_w, height = TR, radius = rad,
      visible = function() return fill_w() > 0.5 end,
      color = function() return P().accent_fill or P().accent_bg end,
      gradient = function()
        local p = P()
        if p.strong then return {} end
        return sheen(p.accent_fill or p.accent_bg, 0.035)
      end,
      border_width = 1,
      border_color = dark_keyline(0.18, 0.08),
      ui.Rect {
        anchors = { fill = true, margins = 1 }, radius = math.max(0, rad - 1),
        color = "transparent", clip = true,
        border_width = 1,
        border_color = function()
          local p = P()
          if p.strong then return morf.color("#00000000") end
          return morf.color("#ffffff"):alpha(p.dark and 0.08 or 0.20)
        end,
        visible = function() return fill_w() > 4 end,
        ui.Rect {
          anchors = { left = true, right = true, top = true }, height = 1,
          color = function()
            local p = P()
            if p.strong then return morf.color("#00000000") end
            return morf.color("#ffffff"):alpha(p.dark and 0.14 or 0.30)
          end,
        },
      },
    }

    local handle = ui.Rect {
      id = spec.id and spec.id .. "-handle",
      x = function() return split() - TH_W / 2 end, y = cy - math.floor(TH_H / 2),
      width = TH_W, height = TH_H, radius = 2,
      color = function() return P().accent_fill or P().accent_bg end,
      border_width = 1,
      border_color = dark_keyline(0.28, 0.16),
      shadow_color = function()
        local p = P()
        if p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.28 or 0.12)
      end,
      shadow_blur = 3,
      shadow_offset_y = 1,
      ui.Rect {
        anchors = { fill = true, margins = 1 }, radius = 1,
        gradient = function()
          local p = P()
          if p.strong then return {} end
          return {
            angle = 180,
            stops = {
              { WHITE:alpha(p.dark and 0.24 or 0.42), 0 },
              { WHITE:alpha(p.dark and 0.16 or 0.26), 0.48 },
              { WHITE:alpha(0), 1 },
            },
          }
        end,
      },
    }

    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = Hh },
      background = background,
      fill = fill,
      handle = handle,
      second_handle = ring(t, 12),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 16, function()
        local p = P()
        return split() > 30 and (p.accent_ink or p.accent_fg) or (p.ink or p.window_fg)
      end, { id = spec.id and spec.id .. "-icon", x = 8, y = cy - 8, width = 16, height = 16, z = 4 })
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
