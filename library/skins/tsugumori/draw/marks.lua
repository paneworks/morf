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

  local box = S.box
  function S.box(spec)
    local node = box(spec)
    if press.has(spec, "card") or press.has(spec, "boxed_list") then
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
