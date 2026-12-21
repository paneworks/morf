-- The adwaita skin's shell controls, GNOME Shell's: a quick-settings
-- toggle's pill and its ink, the card a group of controls stands on (a
-- message bubble's 18 px corners), a tab bar whose current tab takes a
-- plain tint, the slider of a quick-settings menu, and buttons and
-- switches as the skin's Press draws them.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local A = require("skins.adwaita.parts")(theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local function eased() return theme.motion.transition or A.quick() end
  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end

  function S.shell_icon(name, size, color, props) return draw.icon(name, size, color, props) end

  --- A toggle's ink as a binding: the accent's ink while `spec.on()`.
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then return p.accent_fg end
      return spec.idle or p.window_fg
    end
  end

  --- A card holding a group of controls: `color` over the card's ground,
  --- `radius` (18).
  function S.shell_card(spec)
    spec = spec or {}
    return A.ground("card", { anchors = spec.anchors, z = spec.z or -1, radius = spec.radius or 18,
      fill = function() return spec.color and get(spec.color) or P().card_bg end })
  end

  --- GNOME Shell's quick toggle: a pill, currentColor 10 % (15 under the
  --- pointer, 20 held), the accent while on.
  function S.shell_tile(spec)
    local on = spec.on or function() return false end
    local function pressed() return (spec.area and spec.area.pressed) or (spec.pressed and spec.pressed()) or false end
    local function hovered() return (spec.area and spec.area.hovered) or false end
    return draw.surface { id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true }, size = "full",
      fill_motion = eased(), border = { width = function() return P().strong and 1 or 0 end },
      fill = function()
        local p = P()
        if on() then
          if pressed() then return p.accent_bg:mix(morf.color("#000006"), 0.2) end
          return hovered() and p.accent_bg:mix(p.accent_fg, 0.1) or p.accent_bg
        end
        return fade(p.window_fg, pressed() and 0.2 or (hovered() and 0.15 or 0.1))
      end }
  end

  --- A tab bar (`spec` as base's): each tab its own plate, the current one
  --- currentColor 10 %, a hovered one 7 %, eased; nothing travels.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local pad, high = spec.pad or 4, spec.height or 54
    local function width() local w = get(spec.width_of) or t.width return w > 0 and w or 360 end
    local function slot() return math.max(1, (width() - 2 * pad) / math.max(1, #list)) end
    return {
      indicator = ui.Item { id = spec.tab_id and spec.tab_id .. "-tab-indicator" },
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
        local function color() return s.current() and P().window_fg or A.dim() end
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true, margins = 4 }, size = "small", fill_motion = eased(),
            fill = function()
              local p = P()
              return fade(p.window_fg, s.current() and 0.1 or (s.hovered() and 0.07 or 0))
            end },
          ui.Column { anchors = { center_in = true }, gap = 3, align = "center",
            ui.Item { width = 20, height = 20,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 16, color, { id = name .. "-icon", anchors = { center_in = true } }) },
            not spec.icons_only and draw.text { text = entry.name or "", font_size = theme.size.small,
              font_weight = 700, color = color } or ui.Item { width = 0, height = 0 } } }
      end,
    }
  end

  --- GNOME Shell's slider: a 4 px bar, currentColor 15 %, filled with the
  --- accent to a 20 px white handle; its icon and reading (`spec` as base's).
  function S.shell_slider(t, spec)
    local high = get(spec.height) or (spec.bar_height or 38)
    local icon_w = spec.icon and 28 or 0
    local read_w = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy, knob = math.floor(high / 2), 20
    local function rail_x() return icon_w + knob / 2 end
    local function rail_w() return math.max(12, W() - icon_w - read_w - knob - (read_w > 0 and 10 or 0)) end
    local function fill_w() return rail_w() * clamp01(t.visual_position) end
    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = high },
      background = draw.surface { x = rail_x, y = cy - 2, width = rail_w, height = 4, size = "full",
        fill = function() return fade(P().window_fg, 0.15) end },
      fill = draw.surface { id = spec.id and spec.id .. "-level", x = rail_x, y = cy - 2, width = fill_w, height = 4,
        size = "full", fill = function() return P().accent_bg end },
      handle = draw.surface { id = spec.id and spec.id .. "-handle", x = function() return rail_x() + fill_w() - knob / 2 end,
        y = cy - knob / 2, width = knob, height = knob, size = "full", fill = A.white,
        border = { width = function() return t.visual_focus and 2 or 0 end, color = function() return P().focus end },
        shadow = { offset_y = 1, blur = 3, spread = 1, color = A.shade(0.2) } },
      second_handle = ui.Item {},
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 16, A.dim, { id = spec.id and spec.id .. "-icon", x = 0, y = cy - 8,
        width = 16, height = 16 })
    end
    if spec.label ~= false then
      slots.value_label = draw.text { id = spec.id and spec.id .. "-value", x = function() return W() - read_w end,
        y = cy - 9, width = read_w, height = 18, horizontal_alignment = "right", font_size = theme.size.small,
        color = A.dim, text = function()
          if spec.reading then return spec.reading(clamp01(t.position)) end
          return ("%d%%"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end }
    end
    return slots
  end

  --- A button as the skin's Press draws one: `tone` "primary" is
  --- suggested, "destructive" or "error" destructive; `flat` too.
  function S.shell_button(t, spec)
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    s.widget = "button"
    if not s.variant then
      local tone = get(s.tone)
      if tone == "primary" or s.suggested == true then s.variant = "suggested"
      elseif tone == "destructive" or tone == "error" then s.variant = "destructive"
      elseif s.flat == true then s.variant = "flat" end
    end
    if s.custom_color ~= true then s.color, s.ink = nil, nil end
    return (draw.skins or S).Press(t, s)
  end

  --- A switch as the skin's Press draws one.
  function S.shell_switch(t, spec)
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    s.widget = "switch"
    return (draw.skins or S).Press(t, s)
  end
end
