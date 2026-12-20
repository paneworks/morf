-- Desktop shell control skins (card, quick tile, state ink, tab bar,
-- button, switch, slider, icon) driven directly by the active Morf skin's
-- palette, tokens, sprite icons, and motion verbs.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local R = theme.radius
  local X = theme.extra or {}
  local H = X.halo or {}
  local SC = X.scale
  local MT = X.meter
  local pixel = H.blocks == true or theme.ease.standard == "linear"
  local instrument = H.square == true or (R.small == 0)
  local expressive = H.round == true
  local clean = not pixel and not instrument and not expressive
  local quick = draw.quick

  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end

  local function hairline(p)
    if p.strong then return p.border end
    return p.line or fade(p.ink or p.window_fg, p.dark and 0.18 or 0.16)
  end

  local function step_motion(ms, n)
    return theme.reduced and { duration = 0 } or { duration = ms, easing = ("steps(%d)"):format(n) }
  end

  -- Icon helper delegating to draw.icon (Pixel renders 12x12 pixel sprites).
  function S.shell_icon(name, size, color, props)
    return draw.icon(name, size, color, props)
  end

  -- Ink on a toggle tile: bright accent on dark hairline surfaces (Pixel,
  -- Tsugumori) vs accent_fg on solid-fill tiles (Adwaita, Material).
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then
        if pixel or instrument then return p.accent_text or p.accent_fill end
        return p.accent_ink or p.accent_fg
      end
      return spec.idle or p.ink or p.window_fg
    end
  end

  -- Card surface tailored to the active skin: soft elevated shadow for
  -- Adwaita, borderless tonal container for Material, calm hairline frame
  -- for Pixel and Tsugumori.
  function S.shell_card(spec)
    spec = spec or {}
    local rad = instrument and 0 or (R.large or 12)
    return ui.Rect {
      anchors = { fill = true }, z = -1,
      radius = rad,
      color = function()
        local p = P()
        if spec.color then return get(spec.color) end
        return p.card_bg or p.surface_raised
      end,
      border_width = function()
        local p = P()
        if p.strong then return 2 end
        if expressive then return 0 end
        return 1
      end,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        if pixel or instrument then return hairline(p) end
        if expressive then return morf.color("#00000000") end
        return p.dark and morf.color("#ffffff"):alpha(0.05) or (p.shade or morf.color("#000006")):alpha(0.10)
      end,
      shadow_color = function()
        local p = P()
        if p.strong or not clean then return morf.color("#00000000") end
        return (p.shade or morf.color("#000006")):alpha(p.dark and 0.30 or 0.10)
      end,
      shadow_blur = clean and 10 or 0,
      shadow_offset_y = clean and 2 or 0,
    }
  end

  -- Quick-settings toggle tile: GNOME elevated pill for Adwaita, calm dark
  -- accent-bordered block with LED pixel and 2px sink for Pixel, M3 morphing
  -- pill for Material, sharp bar-lit frame for Tsugumori.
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
    local motion = pixel and step_motion(120, 3) or quick()
    local rad
    if instrument then rad = 0
    elseif pixel then rad = R.small or 5
    elseif expressive then rad = function() return on() and 16 or 28 end
    else rad = R.window or 15 end

    local tile = ui.Rect {
      id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true },
      radius = rad,
      translate_y = pixel and function() return pressed() and 2 or 0 end or 0,
      color = function()
        local p = P()
        if pixel or instrument then
          local base = p.surface_side or p.card_bg
          if on() then
            local wash = base:mix(p.accent_fill or p.accent_bg, pixel and 0.15 or 0.14)
            return pressed() and wash:mix(p.accent_fill or p.accent_bg, 0.10) or wash
          end
          if pressed() then return base:mix(p.ink or p.window_fg, 0.10) end
          if hovered() then return base:mix(p.ink or p.window_fg, 0.05) end
          return base
        end
        if on() then
          local c = p.accent_bg or p.accent_fill
          if pressed() then return c:mix(p.shade or morf.color("#000000"), 0.20) end
          return hovered() and c:mix(p.accent_fg or p.accent_ink, 0.08) or c
        end
        local base = expressive and (p.highest or p.surface_side or p.card_bg)
          or (p.card_bg or p.surface_raised):mix(p.window_fg, p.dark and 0.09 or 0.04)
        if pressed() then return base:mix(p.window_fg, 0.14) end
        return hovered() and base:mix(p.window_fg, 0.06) or base
      end,
      border_width = expressive and 0 or 1,
      border_color = function()
        local p = P()
        if pixel or instrument then
          if on() then return (p.accent_fill or p.accent_bg):alpha(instrument and 0.70 or 0.85) end
          if hovered() or pressed() then return (p.accent_fill or p.accent_bg):alpha(0.45) end
          return hairline(p)
        end
        if expressive or on() then return morf.color("#00000000") end
        if p.strong then return p.border end
        return p.dark and morf.color("#ffffff"):alpha(0.05) or (p.shade or morf.color("#000006")):alpha(0.09)
      end,
      shadow_color = function()
        local p = P()
        if not clean or p.strong then return morf.color("#00000000") end
        return (p.shade or morf.color("#000006")):alpha(p.dark and 0.22 or 0.07)
      end,
      shadow_blur = clean and 4 or 0,
      shadow_offset_y = clean and 1 or 0,
      behavior = { color = motion, border_color = motion, translate_y = motion, radius = expressive and quick() or nil },
    }
    if pixel then
      ui.reparent(ui.Rect {
        anchors = { right = true, top = true, right_margin = 7, top_margin = 7 },
        width = 4, height = 4, radius = 0,
        color = function()
          local p = P()
          return on() and (p.accent_fill or p.accent_bg) or fade(p.ink or p.window_fg, 0.18)
        end,
        behavior = { color = motion },
      }, tile)
    elseif instrument then
      ui.reparent(ui.Rect {
        anchors = { left = true, top = true, bottom = true }, width = 3,
        color = function() return P().accent_fill or P().accent_bg end,
        opacity = function() return on() and 1 or 0 end,
        behavior = { opacity = motion },
      }, tile)
    end
    return tile
  end

  -- Tab bar: borderless AdwViewSwitcher for Adwaita, calm framed stepped bar
  -- with pixel sprites for Pixel, clean bottom-bar M3 tabs for Material, and
  -- sharp numbered HUD tabs for Tsugumori.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local PAD = spec.pad or ((pixel or instrument) and 0 or 4)
    local Hh = spec.height or 54
    local rad = instrument and 0 or (pixel and (R.toggle or 3) or (R.small or 9))
    local motion = pixel and step_motion(120, 3) or quick()
    local function width()
      local w = get(spec.width_of) or t.width
      return w > 0 and w or 360
    end
    local function slot() return math.max(1, (width() - 2 * PAD) / math.max(1, #list)) end
    local function ix()
      local c = math.max(1, t.current)
      local inset = (pixel or instrument) and 2 or (expressive and 16 or 3)
      return (growing and 0 or PAD) + (c - 1) * slot() + inset
    end
    local function iw()
      local inset = (pixel or instrument) and 4 or (expressive and 32 or 6)
      return math.max(8, slot() - inset)
    end

    local indicator
    if expressive then
      indicator = ui.Rect {
        id = spec.tab_id and spec.tab_id .. "-tab-indicator",
        x = ix, y = Hh - 3, width = iw, height = 3, radius = 1.5,
        color = function() return P().accent_fill or P().accent_bg end,
        behavior = { x = motion, width = motion, color = motion },
      }
    else
      indicator = ui.Rect {
        id = spec.tab_id and spec.tab_id .. "-tab-indicator",
        x = ix, y = (pixel or instrument) and 2 or 4, width = iw, height = Hh - ((pixel or instrument) and 4 or 8),
        radius = rad,
        color = function()
          local p = P()
          if pixel or instrument then
            return (p.surface_side or p.card_bg):mix(p.accent_fill or p.accent_bg, 0.16)
          end
          return fade(p.window_fg, p.dark and 0.11 or 0.08)
        end,
        border_width = (pixel or instrument) and 1 or 0,
        border_color = function()
          local p = P()
          if pixel or instrument then return (p.accent_fill or p.accent_bg):alpha(0.75) end
          return morf.color("#00000000")
        end,
        behavior = { x = motion, width = motion, color = motion },
      }
      if pixel or instrument then
        ui.reparent(ui.Rect {
          anchors = { left = true, right = true, bottom = true }, height = 2,
          color = function() return P().accent_fill or P().accent_bg end,
        }, indicator)
      end
    end

    local bg
    if pixel or instrument then
      bg = ui.Rect {
        anchors = { fill = true }, radius = instrument and 0 or (R.small or 5),
        color = function() return P().surface_side or P().card_bg end,
        border_width = 1,
        border_color = function() return hairline(P()) end,
      }
    elseif expressive then
      bg = ui.Item {
        anchors = { fill = true },
        ui.Rect {
          anchors = { left = true, right = true, bottom = true }, height = 1,
          color = function() return fade(P().window_fg, 0.12) end,
        },
      }
    else
      bg = ui.Item { anchors = { fill = true } }
    end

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
          if s.current() then
            return clean and p.window_fg or (p.accent_text or p.accent_fill)
          end
          return p.dim_fg or fade(p.window_fg, 0.65)
        end
        local icon_box_h = expressive and math.min(20, math.max(16, Hh - 32)) or 20
        local col_anchors = expressive and { horizontal_center = true } or { center_in = true }
        local col_y = expressive and math.max(3, math.floor((Hh - 5 - icon_box_h - 17) / 2)) or nil
        local label_text = instrument and ("%02d %s"):format(i, tostring(entry.name or ""):upper()) or (entry.name or "")
        return ui.Item {
          anchors = { fill = true },
          ui.Rect {
            anchors = { fill = true, margins = (pixel or instrument) and 2 or 4 }, radius = rad,
            color = function()
              if s.hovered() and not s.current() then return fade(P().window_fg, 0.06) end
              return "transparent"
            end,
            behavior = { color = motion },
          },
          (pixel or instrument) and i > 1 and ui.Rect {
            x = 0, y = 10, width = 1, height = Hh - 20,
            color = function() return fade(hairline(P()), 0.55) end,
          } or ui.Item { width = 0, height = 0 },
          ui.Column {
            anchors = col_anchors, y = col_y, gap = expressive and 2 or 3, align = "center",
            ui.Item {
              width = 20, height = icon_box_h,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, pixel and 14 or 18, ink, { id = name .. "-icon", anchors = { center_in = true } }),
            },
            not spec.icons_only and draw.text {
              text = label_text, font_size = theme.size.small,
              font_weight = clean and 600 or 500, color = ink,
            } or ui.Item { width = 0, height = 0 },
          },
        }
      end,
    }
  end

  -- Shell button delegating directly to the active skin's real S.Press button.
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

  -- Shell switch delegating directly to the active skin's real S.Press switch.
  function S.shell_switch(t, spec)
    local sspec = {}
    for k, v in pairs(spec) do sspec[k] = v end
    sspec.widget = "switch"
    return (draw.skins or S).Press(t, sspec)
  end

  -- Shell slider: clean GtkScale for Adwaita, dual-layer segmented pixel-block
  -- meter for Pixel, thick expressive pill for Material, hatched precision
  -- scale with tick ruler for Tsugumori.
  function S.shell_slider(t, spec)
    local Hh = get(spec.height) or (spec.bar_height or 38)
    local ICON_W = spec.icon and 28 or 0
    local READ_W = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy = math.floor(Hh / 2)

    if expressive then
      local TR = math.min(30, math.max(22, Hh - 8))
      local TH_W, TH_H, GAP = 4, TR + 6, 4
      local function rail_x() return 0 end
      local function rail_w() return math.max(20, W() - READ_W - (READ_W > 0 and 10 or 0)) end
      local function pos() return clamp01(t.visual_position) end
      local function split() return rail_w() * pos() end
      local function fill_w() return math.max(0, split() - GAP) end
      local function rem_x() return math.min(rail_w(), split() + GAP) end
      local function rem_w() return math.max(0, rail_w() - rem_x()) end
      local slots = {
        track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = Hh },
        background = ui.Rect {
          x = rem_x, y = cy - math.floor(TR / 2), width = rem_w, height = TR, radius = 10,
          color = function() return P().highest or P().track or fade(P().window_fg, 0.16) end,
        },
        fill = ui.Rect {
          id = spec.id and spec.id .. "-level",
          x = rail_x, y = cy - math.floor(TR / 2), width = fill_w, height = TR, radius = 10,
          color = function() return P().accent_fill or P().accent_bg end,
        },
        handle = ui.Rect {
          id = spec.id and spec.id .. "-handle",
          x = function() return split() - TH_W / 2 end, y = cy - math.floor(TH_H / 2),
          width = TH_W, height = TH_H, radius = 2,
          color = function() return P().accent_fill or P().accent_bg end,
        },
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

    local K = (pixel or instrument) and 6 or 20
    local TR = SC and SC.track or 4
    local TRR = SC and SC.radius ~= nil and SC.radius or (TR / 2)
    local THUMB_W = SC and SC.thumb and SC.thumb[1] or (pixel and 4 or (instrument and 3 or K))
    local THUMB_H = SC and SC.thumb and SC.thumb[2] or ((pixel or instrument) and 20 or K)
    local THUMB_R = (pixel or instrument) and 0 or (THUMB_H / 2)
    local function rail_x() return ICON_W + math.floor(K / 2) end
    local function rail_w() return math.max(12, W() - ICON_W - READ_W - K - (READ_W > 0 and 10 or 0)) end
    local function fill_w() return rail_w() * clamp01(t.visual_position) end
    local function hx() return rail_x() + fill_w() - math.floor(THUMB_W / 2) end

    local bg_node, fill_node
    if pixel and MT and MT.block then
      local step = MT.block + (MT.gap or 2)
      local bw, bh = MT.block, 10
      local function seg_path(limit)
        local parts, x = {}, 0
        while x + 2 <= limit do
          local seg = math.min(bw, limit - x)
          parts[#parts + 1] = ("M%.1f 0h%.1fv%dH%.1fz"):format(x, seg, bh, x)
          x = x + step
        end
        return #parts > 0 and table.concat(parts, " ") or "M0 0"
      end
      bg_node = ui.Path {
        x = rail_x, y = cy - math.floor(bh / 2), width = rail_w, height = bh,
        d = function() return seg_path(rail_w()) end,
        fill_color = function() return fade(P().ink or P().window_fg, 0.14) end,
      }
      fill_node = ui.Path {
        id = spec.id and spec.id .. "-level",
        x = rail_x, y = cy - math.floor(bh / 2), width = rail_w, height = bh,
        d = function() return seg_path(fill_w()) end,
        fill_color = function() return P().accent_fill or P().accent_bg end,
      }
    elseif instrument then
      local bh = 10
      bg_node = ui.Item {
        x = rail_x, y = cy - math.floor(bh / 2), width = rail_w, height = bh + 6,
        ui.Rect {
          width = rail_w, height = bh, radius = 0,
          color = function() return fade(P().accent_fill or P().accent_bg, 0.10) end,
          border_width = 1, border_color = function() return hairline(P()) end,
        },
        ui.Path {
          y = bh + 2, width = rail_w, height = 4, fill_color = "transparent", stroke_width = 1,
          stroke_color = function() return fade(P().accent_fill or P().accent_bg, 0.35) end,
          d = function() return morf.geometry.ruler(rail_w(), 4, { pitch = 8, major = 5, min_count = 4 }) end,
        },
      }
      fill_node = ui.Item {
        id = spec.id and spec.id .. "-level", clip = true,
        x = rail_x, y = cy - math.floor(bh / 2), width = fill_w, height = bh,
        ui.Rect { anchors = { fill = true }, color = function() return fade(P().accent_fill or P().accent_bg, 0.18) end },
        ui.Path {
          width = rail_w, height = bh, fill_color = "transparent", stroke_width = 1.5,
          stroke_color = function() return P().accent_fill or P().accent_bg end,
          d = function() return morf.geometry.hatch(rail_w(), bh, 5) end,
        },
      }
    else
      bg_node = ui.Rect {
        x = rail_x, y = cy - math.floor(TR / 2), width = rail_w, height = TR, radius = TRR,
        color = function() return fade(P().window_fg, P().dark and 0.18 or 0.16) end,
      }
      fill_node = ui.Rect {
        id = spec.id and spec.id .. "-level",
        x = rail_x, y = cy - math.floor(TR / 2), width = fill_w, height = TR, radius = TRR,
        color = function() return P().accent_bg end,
      }
    end

    local handle = ui.Rect {
      id = spec.id and spec.id .. "-handle",
      x = hx, y = cy - math.floor(THUMB_H / 2), width = THUMB_W, height = THUMB_H, radius = THUMB_R,
      color = function()
        local p = P()
        if pixel then return (p.ink or p.window_fg) end
        if instrument then return p.accent_fill or p.accent_bg end
        return morf.color("#ffffff")
      end,
      border_width = (pixel or instrument) and 0 or 1,
      border_color = function()
        local p = P()
        if pixel or instrument then return "transparent" end
        return morf.color("#000000"):alpha(p.dark and 0.45 or 0.22)
      end,
      shadow_color = function()
        local p = P()
        if pixel or instrument or p.strong then return morf.color("#00000000") end
        return morf.color("#000000"):alpha(p.dark and 0.48 or 0.20)
      end,
      shadow_blur = (pixel or instrument) and 0 or 4,
      shadow_offset_y = (pixel or instrument) and 0 or 1,
    }

    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = Hh },
      background = bg_node,
      fill = fill_node,
      handle = handle,
      second_handle = ring(t, R.small or 6),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, pixel and 14 or 18, function() return P().dim_fg or P().window_fg end, {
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
          local pct = math.floor(clamp01(t.position) * 100 + 0.5)
          return instrument and ("%03d"):format(pct) or ("%d%%"):format(pct)
        end,
        font_size = theme.size.small,
        color = function() return P().dim_fg or P().window_fg end,
      }
    end
    return slots
  end
end
