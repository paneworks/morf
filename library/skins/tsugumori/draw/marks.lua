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

  local function ruler_d(len, size)
    local w = math.max(1, math.floor((tonumber(len) or 1) + 0.5))
    local h = math.max(1, math.floor((tonumber(size) or 6) + 0.5))
    local minor = math.max(1, math.floor(h * 0.5))
    local n = math.max(4, math.floor(w / 8))
    local out = {}
    for k = 0, n do
      local xi = math.floor((w - 1) * k / n + 0.5)
      local tall = (k % 5 == 0) and h or minor
      out[#out + 1] = ("M%d 0 h1 v%d h-1 Z "):format(xi, tall)
    end
    return table.concat(out)
  end

  local box = S.box
  function S.box(spec)
    local node = box(spec)
    if press.has(spec, "card") or press.has(spec, "boxed_list") then
      ui.reparent(ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 39, radius = 0, color = "transparent", border_width = 1,
        border_color = function()
          local p = P()
          return p.strong and morf.color("#00000000") or morf.color("#000000"):alpha(p.dark and 0.36 or 0.16)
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
    local function w() return math.max(1, math.floor((get(spec.width) or 600) + 0.5)) end
    return ui.Path { width = w, height = 6, view_box = function() return { 0, 0, w(), 6 } end,
      fill_color = function() return P().line_strong end,
      d = function() return ruler_d(w(), 6) end }
  end
end
