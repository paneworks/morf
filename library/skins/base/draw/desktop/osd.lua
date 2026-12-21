-- The base skin's on-screen display (the Osd archetype): a dark pill, the
-- level's icon, a white bar filling a faint track (amber past full) and its
-- reading; and the shell's slider, a GtkScale with its icon and reading.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade
  local white = morf.color("#ffffff")

  -- The icon for a kind of level.
  local ICONS = { volume = { "volume_up", "volume_off" }, brightness = { "brightness_medium", "brightness_low" },
    microphone = { "mic", "mic_off" }, keyboard_brightness = { "keyboard", "keyboard" } }
  local function icon_of(spec, t)
    return function()
      if type(spec.icon) == "function" then return spec.icon(t.kind, t.muted) end
      if spec.icon then return spec.icon end
      local pair = ICONS[t.kind] or { t.kind, t.kind }
      return pair[t.muted and 2 or 1]
    end
  end
  local LEFT, RIGHT = 52, 56

  S.Osd = {
    background = function(t, spec) return H.ground("osd", { size = "full", radius = (spec.height or 56) / 2 }) end,
    icon = function(t, spec)
      return draw.icon(icon_of(spec, t), 22, white:alpha(0.9), { anchors = { left = true, vertical_center = true,
        left_margin = 18 } })
    end,
    track = function()
      return draw.surface { anchors = { left = true, right = true, vertical_center = true, left_margin = LEFT,
        right_margin = RIGHT }, height = 6, size = "full", radius = 3, fill = white:alpha(0.25) }
    end,
    fill = function(t, spec, node)
      return draw.surface { anchors = { left = true, vertical_center = true, left_margin = LEFT }, height = 6,
        size = "full", radius = 3, z = 1,
        width = function() return math.max(0, (node.layout_width or 0) - LEFT - RIGHT) * t.fraction end,
        fill = function() return t.over and P().warning_bg or white:alpha(t.muted and 0.4 or 0.9) end,
        behavior = { width = H.quick() } }
    end,
    value_label = function(t)
      return draw.text { anchors = { right = true, vertical_center = true, right_margin = 18 }, width = 36,
        horizontal_alignment = "right", font_size = theme.size.small, color = white:alpha(0.9),
        text = function() return ("%d%%"):format(math.floor(t.level * 100 + 0.5)) end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  local function clamp01(v)
    v = tonumber(v) or 0
    return v < 0 and 0 or (v > 1 and 1 or v)
  end

  --- A slider with its icon and reading: `t` a Range's state, `spec`
  --- `width`, `height` (38), `icon`, `label` (false: no reading),
  --- `reading(position)` (its text).
  function S.shell_slider(t, spec)
    local high = H.get(spec.height) or (spec.bar_height or 38)
    local icon_w = spec.icon and 28 or 0
    local read_w = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, H.get(spec.width) or t.width) end
    local cy, knob = math.floor(high / 2), 20
    local function rail_x() return icon_w + knob / 2 end
    local function rail_w() return math.max(12, W() - icon_w - read_w - knob - (read_w > 0 and 10 or 0)) end
    local function fill_w() return rail_w() * clamp01(t.visual_position) end
    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = rail_x, y = 0, width = rail_w, height = high },
      background = draw.surface { x = rail_x, y = cy - 2, width = rail_w, height = 4, size = "full", radius = 2,
        fill = function() return fade(P().window_fg, P().dark and 0.18 or 0.16) end },
      fill = draw.surface { id = spec.id and spec.id .. "-level", x = rail_x, y = cy - 2, width = fill_w, height = 4,
        size = "full", radius = 2, fill = function() return P().accent_bg end },
      handle = draw.surface { id = spec.id and spec.id .. "-handle", x = function() return rail_x() + fill_w() - knob / 2 end,
        y = cy - knob / 2, width = knob, height = knob, size = "full", radius = knob / 2, fill = white,
        border = { width = 1, color = function() return morf.color("#000000"):alpha(P().dark and 0.45 or 0.22) end },
        shadow = { blur = 4, offset_y = 1,
          color = function() return morf.color("#000000"):alpha(P().strong and 0 or (P().dark and 0.48 or 0.20)) end } },
      second_handle = draw.ring(t, R.small or 6),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 18, H.dim, { id = spec.id and spec.id .. "-icon", x = 0, y = cy - 9,
        width = 20, height = 20 })
    end
    if spec.label ~= false then
      slots.value_label = draw.text { id = spec.id and spec.id .. "-value", x = function() return W() - read_w end,
        y = cy - 9, width = read_w, height = 18, horizontal_alignment = "right", font_size = theme.size.small,
        color = H.dim, text = function()
          if spec.reading then return spec.reading(clamp01(t.position)) end
          return ("%d%%"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end }
    end
    return slots
  end
end
