-- The tsugumori skin's marks: the header bar carries a ruler along its top.
-- Cards and sections wear none: their line is enough.
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local P, get = theme.P, draw.get

  --- The header bar's mark, over its ground: a ruler along its top.
  function S.header_mark(spec)
    local function w() return math.max(1, math.floor((get(spec.width) or 600) + 0.5)) end
    return ui.Path { width = w, height = 6, view_box = function() return { 0, 0, w(), 6 } end,
      fill_color = function() return P().line_strong end, d = function() return fx.ruler(w(), 6) end }
  end
end
