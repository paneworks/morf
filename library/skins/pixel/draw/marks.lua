-- The pixel skin's marks: a set's head opens on a block of the accent, as a
-- collection's section headings and footers do. Cards, header bars and rows
-- wear none: their lines are enough.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P = theme.P
  local px = require("skins.pixel.parts")(theme, draw)
  local GRID = px.GRID

  --- The header bar has no mark of its own.
  function S.header_mark() return ui.Item { visible = false } end

  --- A set's head has no mark either: its name stands alone.
  function S.section_mark() return ui.Item { visible = false } end

  local function block(h)
    return draw.surface { x = GRID, y = math.floor(h / 2) - GRID, width = 2 * GRID, height = 2 * GRID, size = "none",
      fill = function() return P().accent_bg end }
  end
  for name, fill in pairs(require("skins.base.draw.collection_slots")(theme, draw, { mark = block })) do
    S.Collection[name] = fill
  end
end
