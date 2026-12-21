-- The tsugumori skin's marks, halo's Tsugumori on fields: a card carries a
-- chamfered keyline within its edge and brackets on its corners that
-- engage as it is drawn and as its page is swapped back in, in from 10 px
-- out in held steps; a shell card carries the brackets too; the header bar
-- carries a ruler along its top.
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local press = require("lib.kit.archetypes.press")

  local box = S.box
  function S.box(spec)
    local node = box(spec)
    if press.has(spec, "card") or press.has(spec, "boxed_list") then
      ui.reparent(draw.surface { anchors = { fill = true, margins = 1 }, z = 39, size = "large",
        border = { width = 1, color = function()
          local p = P()
          return p.strong and fade(p.ink, 0) or p.shade
        end } }, node)
      local ticks = fx.ticks(node, function() return fade(P().accent_fill, 0.6) end, 9, 41)
      if not theme.reduced then fx.arrive(ticks) end
    end
    return node
  end

  local shell_card = S.shell_card
  function S.shell_card(spec)
    local node = shell_card(spec)
    fx.ticks(node, function() return fade(P().accent_fill, 0.55) end, 8, 41)
    return node
  end

  --- The header bar's mark, over its ground: a ruler along its top.
  function S.header_mark(spec)
    local function w() return math.max(1, math.floor((get(spec.width) or 600) + 0.5)) end
    return ui.Path { width = w, height = 6, view_box = function() return { 0, 0, w(), 6 } end,
      fill_color = function() return P().line_strong end, d = function() return fx.ruler(w(), 6) end }
  end
end
