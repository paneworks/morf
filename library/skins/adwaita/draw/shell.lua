-- Adwaita desktop shell control skins with dual-line optical depth.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get, ring = theme.P, draw.fade, draw.get, draw.ring
  local R = theme.radius
  local quick = draw.quick

  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end

  local function shade(a) return morf.color("#000000"):alpha(a) end
  local function clear() return morf.color("#00000000") end

  local function is_transparent(c)
    if c == nil then return false end
    if c == "transparent" or c == "#00000000" then return true end
    local ok, a = pcall(function() return c.a end)
    return ok and type(a) == "number" and a <= 0
  end

  local function as_color(c)
    return type(c) == "string" and morf.color(c) or c
  end

  local function overhead_gradient(base, dark_mix, light_mix)
    local p = P()
    local c = as_color(base)
    if p.strong or is_transparent(c) then
      return { angle = 180, stops = { c, c } }
    end
    if p.dark then
      return { angle = 180, stops = { c:mix(morf.color("#ffffff"), dark_mix or 0.03), c } }
    end
    return {
      angle = 180,
      stops = { c:mix(morf.color("#ffffff"), light_mix or 0.025), c:mix(morf.color("#000000"), 0.015) },
    }
  end

  local function add_sheen(node, rad, top_alpha)
    local ir = type(rad) == "function"
      and function() return math.max(0, (rad() or 0) - 1) end
      or math.max(0, (rad or 0) - 1)
    ui.reparent(ui.Rect {
      anchors = { fill = true, margins = 1 }, z = 1, radius = ir,
      gradient = function()
        local p = P()
        if p.strong then return { angle = 180, stops = { clear(), clear() } } end
        local a = type(top_alpha) == "function" and top_alpha(p) or (p.dark and 0.03 or 0.025)
        local bot = p.dark and clear() or shade(0.015)
        return { angle = 180, stops = { morf.color("#ffffff"):alpha(a), bot } }
      end,
    }, node)
  end

  -- Ink on a toggle tile: accent_fg when active, window_fg when idle.
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then return p.accent_ink or p.accent_fg end
      return spec.idle or p.ink or p.window_fg
    end
  end

  -- Elevated card surface with outer dark hairline, inner 1px light bevel,
  -- and soft ambient drop shadow.
  function S.shell_card(spec)
    spec = spec or {}
    local rad = spec.radius or R.large or 12
    local function fill()
      local p = P()
      if spec.color ~= nil then return get(spec.color) end
      return p.card_bg or p.surface_raised
    end
    local card = ui.Rect {
      anchors = spec.anchors or { fill = true },
      z = spec.z ~= nil and spec.z or -1,
      radius = rad,
      color = fill,
      gradient = function() return overhead_gradient(fill(), 0.03, 0.025) end,
      border_width = function() return P().strong and 2 or 1 end,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        return shade(p.dark and 0.34 or 0.12)
      end,
      shadow_color = function()
        local p = P()
        if p.strong or is_transparent(fill()) then return clear() end
        return (p.shade or morf.color("#000006")):alpha(p.dark and 0.32 or 0.10)
      end,
      shadow_blur = 10,
      shadow_offset_y = 2,
    }
    draw.bevel(card, { radius = rad, dark_alpha = 0.075, light_alpha = 0.55, top = false })
    return card
  end

  -- GNOME 47 quick-settings toggle pill with dual-line edge on both states.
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
    local rad = spec.radius or R.window or 15

    local tile = ui.Rect {
      id = spec.id,
      z = spec.z ~= nil and spec.z or -1,
      anchors = spec.anchors or { fill = true },
      radius = rad,
      color = function()
        local p = P()
        local fg = p.window_fg or p.ink
        if on() then
          local c = p.accent_bg or p.accent_fill
          if pressed() then return c:mix(p.shade or morf.color("#000000"), 0.20) end
          return hovered() and c:mix(p.accent_fg or p.accent_ink, 0.08) or c
        end
        local base = (p.card_bg or p.surface_raised):mix(fg, p.dark and 0.09 or 0.04)
        if pressed() then return base:mix(fg, 0.14) end
        return hovered() and base:mix(fg, 0.06) or base
      end,
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        if on() then return shade(p.dark and 0.24 or 0.10) end
        return shade(p.dark and 0.30 or 0.10)
      end,
      shadow_color = function()
        local p = P()
        if p.strong then return clear() end
        return (p.shade or morf.color("#000006")):alpha(p.dark and 0.24 or 0.08)
      end,
      shadow_blur = 4,
      shadow_offset_y = 1,
      behavior = { color = motion, border_color = motion },
    }
    add_sheen(tile, rad, function(p)
      if p.dark then return on() and 0.045 or 0.03 end
      return on() and 0.035 or 0.025
    end)
    draw.bevel(tile, {
      radius = rad,
      top = false,
      light = function()
        local p = P()
        if p.strong then return clear() end
        if on() then return morf.color("#ffffff"):alpha(p.dark and 0.16 or 0.28) end
        return morf.color("#ffffff"):alpha(p.dark and 0.075 or 0.55)
      end,
    })
    return tile
  end

  -- Borderless AdwViewSwitcher with softly lifted dual-line active pill.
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
      return (growing and 0 or PAD) + (c - 1) * slot() + 3
    end
    local function iw() return math.max(8, slot() - 6) end

    local indicator = ui.Rect {
      id = spec.tab_id and spec.tab_id .. "-tab-indicator",
      x = ix, y = 4, width = iw, height = Hh - 8,
      radius = rad,
      color = function()
        local p = P()
        return fade(p.window_fg or p.ink, p.dark and 0.13 or 0.07)
      end,
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return p.border end
        return shade(p.dark and 0.24 or 0.08)
      end,
      shadow_color = function()
        local p = P()
        if p.strong then return clear() end
        return shade(p.dark and 0.22 or 0.06)
      end,
      shadow_blur = 3,
      shadow_offset_y = 1,
      behavior = { x = motion, width = motion, color = motion },
    }
    add_sheen(indicator, rad, function(p) return p.dark and 0.035 or 0.025 end)
    draw.bevel(indicator, { radius = rad, dark_alpha = 0.085, light_alpha = 0.55, top = false })

    return {
      indicator = indicator,
      background = ui.Item { anchors = { fill = true } },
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
          local fg = p.window_fg or p.ink
          if s.current() then return fg end
          return p.dim_fg or fade(fg, 0.65)
        end
        return ui.Item {
          anchors = { fill = true },
          ui.Rect {
            anchors = { fill = true, margins = 4 }, radius = rad,
            color = function()
              if s.hovered() and not s.current() then return fade(P().window_fg or P().ink, 0.06) end
              return "transparent"
            end,
            behavior = { color = motion },
          },
          ui.Column {
            anchors = { center_in = true }, gap = 3, align = "center",
            ui.Item {
              width = 20, height = 20,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 18, ink, { id = name .. "-icon", anchors = { center_in = true } }),
            },
            not spec.icons_only and draw.text {
              text = entry.name or "", font_size = theme.size.small,
              font_weight = 600, color = ink,
            } or ui.Item { width = 0, height = 0 },
          },
        }
      end,
    }
  end

  -- Shell button delegating to Adwaita's dual-line S.Press button.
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

  -- Shell switch delegating to Adwaita's recessed S.Press switch.
  function S.shell_switch(t, spec)
    local sspec = {}
    for k, v in pairs(spec) do sspec[k] = v end
    sspec.widget = "switch"
    return (draw.skins or S).Press(t, sspec)
  end

  -- GtkScale slider with recessed 5px track, highlighted accent fill, and
  -- dual-rim specular white knob.
  function S.shell_slider(t, spec)
    local Hh = get(spec.height) or (spec.bar_height or 38)
    local ICON_W = spec.icon and 28 or 0
    local READ_W = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy = math.floor(Hh / 2)
    local K = 20
    local TR, TRR = 5, 2.5
    local function rail_x() return ICON_W + math.floor(K / 2) end
    local function rail_w() return math.max(12, W() - ICON_W - READ_W - K - (READ_W > 0 and 10 or 0)) end
    local function fill_w() return rail_w() * clamp01(t.visual_position) end
    local function hx() return rail_x() + fill_w() - math.floor(K / 2) end

    local function rail_bg()
      local p = P()
      return fade(p.window_fg or p.ink, p.dark and 0.16 or 0.14)
    end
    local bg_node = ui.Rect {
      x = rail_x, y = cy - math.floor(TR / 2), width = rail_w, height = TR, radius = TRR,
      color = rail_bg,
      gradient = function()
        local p = P()
        local c = rail_bg()
        if p.strong then return { angle = 180, stops = { c, c } } end
        return { angle = 180, stops = { c:mix(morf.color("#000000"), p.dark and 0.14 or 0.08), c } }
      end,
      border_width = function() return P().strong and 1 or 0 end,
      border_color = function() return P().border end,
    }
    draw.recess(bg_node, { radius = TRR, dark_alpha = 0.36, bottom_alpha = 0.08 })

    local function fill_accent()
      local p = P()
      return p.accent_bg or p.accent_fill
    end
    local fill_node = ui.Rect {
      id = spec.id and spec.id .. "-level",
      x = rail_x, y = cy - math.floor(TR / 2), width = fill_w, height = TR, radius = TRR,
      color = fill_accent,
      gradient = function()
        local p = P()
        local c = fill_accent()
        if p.strong then return { angle = 180, stops = { c, c } } end
        return { angle = 180, stops = { c:mix(morf.color("#ffffff"), p.dark and 0.09 or 0.14), c } }
      end,
    }
    ui.reparent(ui.Rect {
      anchors = { left = true, right = true, top = true, left_margin = 2, right_margin = 2, top_margin = 0 },
      z = 2, height = 1,
      visible = function() return fill_w() > 6 end,
      color = function()
        local p = P()
        if p.strong then return clear() end
        return morf.color("#ffffff"):alpha(p.dark and 0.22 or 0.34)
      end,
    }, fill_node)

    local handle = ui.Rect {
      id = spec.id and spec.id .. "-handle",
      x = hx, y = cy - math.floor(K / 2), width = K, height = K, radius = K / 2,
      color = function()
        return P().strong and morf.color("#ffffff") or morf.color("#fafafa")
      end,
      gradient = function()
        local p = P()
        if p.strong then return { angle = 180, stops = { morf.color("#ffffff"), morf.color("#ffffff") } } end
        return { angle = 180, stops = { morf.color("#ffffff"), morf.color(p.dark and "#e8e8ec" or "#f2f2f5") } }
      end,
      border_width = 1,
      border_color = function()
        local p = P()
        if p.strong then return p.window_fg or p.ink end
        return shade(p.dark and 0.36 or 0.22)
      end,
      shadow_color = function()
        local p = P()
        if p.strong then return clear() end
        return shade(p.dark and 0.48 or 0.22)
      end,
      shadow_blur = 5,
      shadow_offset_y = 1.5,
    }
    ui.reparent(ui.Rect {
      anchors = { fill = true, margins = 1 }, z = 2, radius = K / 2 - 1,
      color = "transparent", border_width = 1,
      border_color = function()
        return P().strong and clear() or morf.color("#ffffff"):alpha(0.75)
      end,
    }, handle)
    ui.reparent(ui.Rect {
      anchors = { top = true, horizontal_center = true, top_margin = 2 }, z = 3,
      width = 6, height = 1.5, radius = 0.75,
      color = function()
        return P().strong and clear() or morf.color("#ffffff"):alpha(0.60)
      end,
    }, handle)

    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = Hh },
      background = bg_node,
      fill = fill_node,
      handle = handle,
      second_handle = ring(t, R.small or 6),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 18, function() return P().dim_fg or P().window_fg or P().ink end, {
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
          return ("%d%%"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end,
        font_size = theme.size.small,
        color = function() return P().dim_fg or P().window_fg or P().ink end,
      }
    end
    return slots
  end
end
