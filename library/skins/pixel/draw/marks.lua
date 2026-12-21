-- The pixel skin's marks, halo's Pixel: a card carries a cluster of cells
-- at its top right on a wash of the ink, which drop down it in held steps
-- and take the ink while the pointer is on the card; a set's head wears a
-- grip of blocks on a wash to its right edge; the header bar is ruled in
-- the ink's blocks; a boxed list's row wears the press's feedback; a
-- collection's section heading and footer open on a block of the accent.
-- Each mark is one field.
local ui = require("morf.ui")

-- Each cell: right margin, top margin, the drop under the pointer.
local CELLS = { { 10, 6, 10 }, { 16, 6, 6 }, { 6, 10, 8 }, { 12, 12, 12 } }

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local px = require("skins.pixel.parts")(theme, draw)
  local press = require("lib.kit.archetypes.press")
  local tone, GRID = px.held("tone"), px.GRID

  -- The cells and their wash on `node`, lit while the pointer is on it.
  local function cells(node)
    local function hot() return node.contains_pointer == true end
    local W = 24
    local field = { anchors = { right = true, top = true, right_margin = 2, top_margin = 2 }, z = 41, width = W,
      height = 32, edge = "grid", edge_grid = GRID, behavior = { fill_color = tone },
      fill_color = function() return hot() and P().accent_fill or fade(P().accent_fill, 0.38) end }
    for i, c in ipairs(CELLS) do
      field[i] = ui.SdfShape { shape = "box", width = GRID, height = GRID, x = W - 2 - c[1],
        y = function() return c[2] - 2 + (hot() and c[3] or 0) end, behavior = { y = tone } }
    end
    ui.reparent(ui.Sdf { z = 40, anchors = { right = true, top = true, right_margin = 2, top_margin = 2 },
      width = function() return math.min(92, math.floor((node.layout_width or 200) * 0.42)) end, height = 42,
      fill_color = "#ffffff", opacity = function() return hot() and 1 or 0 end, behavior = { opacity = tone },
      gradient = function()
        local ink = P().accent_fill
        return { kind = "radial", at = { 1, 0 }, radius = 1, stops = { fade(ink, 0.07), fade(ink, 0) } }
      end,
      ui.SdfShape { shape = "box", anchors = { fill = true } } }, node)
    ui.reparent(ui.Sdf(field), node)
  end

  local box = S.box
  function S.box(spec)
    local node = box(spec)
    if press.has(spec, "card") then cells(node) end
    return node
  end

  local shell_card = S.shell_card
  function S.shell_card(spec)
    local node = shell_card(spec)
    if not (spec and spec.color == "transparent") then cells(node) end
    return node
  end

  --- The header bar's mark: a rule of the ink's blocks along its bottom.
  function S.header_mark()
    return ui.Sdf { anchors = { left = true, right = true, bottom = true }, height = 1, edge = "hard",
      fill_color = function() return fade(P().accent_fill, 0.6) end,
      ui.SdfShape { shape = "box", anchors = { fill = true }, repeat_cell = 1, repeat_gap = 1 } }
  end

  --- A set's head: the ink's wash to the right edge, a grip of 4 px
  --- blocks on it.
  function S.section_mark(spec)
    local h = get(spec.height) or 24
    local function wash() return math.min(72, math.floor((get(spec.width) or 360) * 0.2)) end
    return ui.Item { z = -1, anchors = { right = true, vertical_center = true }, width = wash, height = h,
      ui.Sdf { anchors = { fill = true }, edge = "hard", fill_color = "#ffffff",
        gradient = function()
          local ink = P().accent_text
          return { angle = 90, stops = { fade(ink, 0), fade(ink, 0.08) } }
        end,
        ui.SdfShape { shape = "box", anchors = { fill = true } } },
      ui.Sdf { anchors = { right = true, top = true }, width = 4, height = h, edge = "hard",
        fill_color = function() return fade(P().accent_text, 0.35) end,
        ui.SdfShape { shape = "box", anchors = { fill = true }, repeat_cell = 4, repeat_gap = 4 } } }
  end

  local row = S.action_row
  function S.action_row(t, spec, ...)
    return require("lib.kit.feedback").badge(t, row(t, spec, ...), draw.motion)
  end

  local function block(h)
    return draw.surface { x = GRID, y = math.floor(h / 2) - GRID, width = 2 * GRID, height = 2 * GRID, size = "none",
      fill = function() return P().accent_bg end }
  end
  for name, fill in pairs(require("skins.base.draw.collection_slots")(theme, draw, { mark = block })) do
    S.Collection[name] = fill
  end
end
