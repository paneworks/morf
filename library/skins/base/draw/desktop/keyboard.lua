-- The base skin's on-screen keyboard (the Keyboard archetype): the board's
-- ground, each key a rounded face -- the accent for Return and a lit
-- modifier, dimmer for the function keys, darker while pressed -- and the
-- grounds of the preview bubble and the alternates strip.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade

  S.Keyboard = {
    background = function() return H.ground("bar") end,
    key = function()
      return function(key)
        local function on() return key.accent or (key.lit and key.lit()) end
        local function ink() return on() and P().accent_fg or P().window_fg end
        local label = key.icon and draw.icon(key.icon, math.floor(key.height * 0.45), ink,
            { anchors = { center_in = true }, scale_x = key.mirror and -1 or 1 })
          or draw.text { anchors = { center_in = true }, text = key.label, color = ink,
            font_size = math.floor(key.height * (key.kind == "char" and 0.42 or 0.3)) }
        return draw.surface { anchors = { fill = true }, size = "medium", radius = R.medium or 9,
          fill_motion = draw.timing("key"), fill = function()
            local p = P()
            if key.down() then return fade(p.window_fg, 0.3) end
            if on() then return p.accent_bg end
            return fade(p.window_fg, key.dim and 0.08 or 0.14)
          end,
          label,
          key.hint and draw.text { anchors = { top = true, right = true, top_margin = 3, right_margin = 4 },
            text = key.hint, color = H.dim, font_size = math.floor(key.height * 0.24) } or ui.Item {} }
      end
    end,
    preview = function() return function() return H.ground("float") end end,
    alternates = function() return function() return H.ground("float") end end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
