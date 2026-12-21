-- The base skin's backdrop (the Backdrop archetype): the window's ground
-- round an image that does not cover, the image where its fit puts it
-- (repeated for `"tile"`), and a black scrim at its dim.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P = theme.P
  -- The most copies a tiled image is drawn in.
  local TILES = 64

  S.Backdrop = {
    background = function(t, spec)
      return ui.Rect { anchors = { fill = true }, color = function() return H.get(spec.color) or P().window_bg end }
    end,
    image = function(t, spec, node)
      local box = ui.Item { anchors = { fill = true }, clip = true }
      local source = function() return H.get(spec.source) or "" end
      local whole = ui.Image { source = source, fill_mode = "stretch", visible = function() return t.fit ~= "tile" end,
        x = function() return t.x end, y = function() return t.y end,
        width = function() return t.image_width end, height = function() return t.image_height end }
      ui.reparent(whole, box)
      local tiles
      morf.effect("kit.base.backdrop.tiles." .. tostring(box), function()
        if tiles then ui.destroy(tiles, true) tiles = nil end
        local w, h = t.image_width, t.image_height
        if t.fit ~= "tile" or w <= 0 or h <= 0 then return end
        local across = math.ceil((node.layout_width or 0) / w)
        local down = math.min(math.ceil((node.layout_height or 0) / h), math.floor(TILES / math.max(1, across)))
        tiles = ui.Item { anchors = { fill = true } }
        for row = 0, down - 1 do
          for column = 0, math.min(across, TILES) - 1 do
            ui.reparent(ui.Image { source = source, x = column * w, y = row * h, width = w, height = h }, tiles)
          end
        end
        ui.reparent(tiles, box)
      end, { owner = box })
      return box
    end,
    scrim = function(t)
      return ui.Rect { anchors = { fill = true }, z = 1, color = function() return morf.color("#000000"):alpha(t.dim) end,
        behavior = { color = H.quick() } }
    end,
    content = function() return ui.Item { anchors = { fill = true }, z = 2 } end,
  }
end
