-- The tsugumori skin's marks, halo's Tsugumori: a card's corners carry
-- ticks that engage as it is drawn and as its page is swapped back in (from
-- 10 px out to 2 px in, then home, on the snap); the header bar carries a
-- ruler along its top.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local press = require("lib.kit.archetypes.press")
  local WHITE = morf.color("#ffffff")
  local SHEEN = { angle = 180, stops = { WHITE:alpha(0.025), WHITE:alpha(0) } }

  local box = S.box
  function S.box(spec)
    local node = box(spec)
    if press.has(spec, "card") or press.has(spec, "boxed_list") then
      ui.reparent(ui.Rect {
        anchors = { fill = true, margins = 2 }, z = 0, radius = 0,
        visible = function() return not P().strong end,
        gradient = SHEEN,
      }, node)
      ui.reparent(ui.Rect {
        anchors = { fill = true }, z = 38, radius = 0, color = "transparent", border_width = 1,
        border_color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(p.dark and 0.42 or 0.22)
        end,
      }, node)
      ui.reparent(ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 39, radius = 0, color = "transparent", border_width = 1,
        border_color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or (p.line or fade(p.accent_fill, 0.14))
        end,
      }, node)
      ui.reparent(ui.Rect {
        anchors = { left = true, right = true, top = true, left_margin = 11, right_margin = 11, top_margin = 1 },
        z = 40, height = 1,
        color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or WHITE:alpha(p.dark and 0.07 or 0.55)
        end,
      }, node)
      local ticks = fx.ticks(node, function() return fade(P().accent_fill, 0.6) end, 9, 41)
      if not theme.reduced then fx.arrive(ticks) end
    end
    return node
  end

  local shell_card = S.shell_card
  if type(shell_card) == "function" then
    function S.shell_card(spec)
      local node = shell_card(spec)
      fx.ticks(node, function() return fade(P().accent_fill, 0.55) end, 8, 41)
      return node
    end
  end

  --- The header bar's mark, over its ground: a ruler along its top.
  function S.header_mark(spec)
    local function w() return get(spec.width) or 600 end
    return ui.Path { width = w, height = 6, fill_color = "transparent", stroke_width = 1,
      stroke_color = function() return P().line_strong end,
      d = function() return morf.geometry.ruler(w(), 6, { pitch = 8, major = 5 }) end }
  end
end
