-- The pixel skin's marks, halo's Pixel: a card carries a cluster of cells
-- at its top right on a wash of the ink; with the pointer on the card the
-- cells drop down it in held steps and turn the ink. The header bar is
-- ruled in the ink.
local ui = require("morf.ui")
local geom = require("skins.pixel.geom")

-- Each cell: right margin, top margin, size, the drop under the pointer.
local CELLS = { { 10, 6, 2, 10 }, { 16, 6, 2, 7 }, { 6, 10, 2, 9 }, { 12, 12, 2, 11 } }
local STEP = { duration = 140, easing = "steps(3)" }

return function(S, theme, draw)
  local P, fade = theme.P, draw.fade
  local press = require("lib.kit.archetypes.press")

  local function blocks(node)
    local function hot() return node.contains_pointer == true end
    ui.reparent(ui.Rect { z = 40, anchors = { right = true, top = true, right_margin = 2, top_margin = 2 },
      width = function() return math.min(92, math.floor((node.layout_width or 200) * 0.42)) end, height = 42,
      opacity = function() return hot() and 1 or 0 end,
      behavior = { opacity = STEP },
      gradient = function()
        local ink = P().accent_fill
        return { kind = "radial", at = { 1, 0 }, radius = 1, stops = { fade(ink, 0.07), fade(ink, 0) } }
      end }, node)
    for _, c in ipairs(CELLS) do
      ui.reparent(ui.Rect { z = 41, width = c[3], height = c[3],
        anchors = { right = true, top = true, right_margin = c[1], top_margin = c[2] },
        translate_y = function() return hot() and c[4] or 0 end,
        color = function() return hot() and P().accent_fill or fade(P().accent_fill, 0.38) end,
        behavior = { translate_y = STEP, color = STEP } }, node)
    end
  end

  local box = S.box
  function S.box(spec)
    local node = box(spec)
    if press.has(spec, "card") then
      ui.reparent(geom.sized_path({
        z = 5,
        fill_color = function() return P().accent_fill or P().accent_bg end,
      }, function(w, h) return geom.corner_d(w, h, 2) end), node)
      blocks(node)
    end
    return node
  end

  local shell_card = S.shell_card
  if type(shell_card) == "function" then
    function S.shell_card(spec)
      local node = shell_card(spec)
      if not (spec and spec.color == "transparent") then blocks(node) end
      return node
    end
  end

  --- The header bar's mark: a rule of the ink along its bottom.
  function S.header_mark()
    return ui.Rect { anchors = { left = true, right = true, bottom = true }, height = 1,
      color = function() return fade(P().accent_fill, 0.6) end }
  end
end
