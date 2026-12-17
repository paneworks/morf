-- halo's marks, shared by the pixel, tsugumori and material skins and
-- switched by `tokens.extra.halo`: `ticks` (corner ticks on a card), `blocks`
-- (a cluster of cells at a card's top right), `header` "rule" (an accent
-- line under the header bar), "ruler" (ticks along its top) or "wave".
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade = theme.P, draw.fade
  local H = (theme.extra or {}).halo or {}
  local press = require("lib.kit.archetypes.press")

  local function ticks(node)
    local function ink() return fade(P().accent_fill, 0.5) end
    for _, corner in ipairs { { "left", "top" }, { "right", "top" }, { "left", "bottom" }, { "right", "bottom" } } do
      local h, v = corner[1], corner[2]
      ui.reparent(ui.Rect { z = 41, width = 8, height = 1, anchors = { [h] = true, [v] = true }, color = ink }, node)
      ui.reparent(ui.Rect { z = 41, width = 1, height = 8, anchors = { [h] = true, [v] = true }, color = ink }, node)
    end
  end

  local function blocks(node)
    local function ink() return fade(P().accent_fill, 0.28) end
    for _, b in ipairs { { 5, 5, 4 }, { 13, 5, 2 }, { 5, 13, 2 }, { 17, 13, 2 } } do
      ui.reparent(ui.Rect { z = 41, width = b[3], height = b[3], color = ink,
        anchors = { right = true, top = true, right_margin = b[1], top_margin = b[2] } }, node)
    end
  end

  local box = S.box
  function S.box(spec)
    local node = box(spec)
    if press.has(spec, "card") then
      if H.ticks then ticks(node) end
      if H.blocks then blocks(node) end
    end
    return node
  end

  -- A wave's outline across `w` by `h`, `phase` along it, closed at the bottom.
  local function wave(w, h, phase)
    local out = { ("M0 %.1f"):format(h) }
    for i = 0, 48 do
      local x = w * i / 48
      local y = h - math.sin(i / 48 * math.pi) * h * (0.42 + 0.22 * math.sin(i / 48 * math.pi * 3 + phase))
      out[#out + 1] = ("L%.1f %.1f"):format(x, y)
    end
    out[#out + 1] = ("L%.1f %.1f Z"):format(w, h)
    return table.concat(out, " ")
  end

  --- The header bar's mark, over its ground: `spec.width`, `spec.height`.
  function S.header_mark(spec)
    local W, Hh = spec.width, spec.height
    local function w() return draw.get(W) or 600 end
    if H.header == "rule" then
      return ui.Rect { anchors = { left = true, right = true, bottom = true }, height = 1,
        color = function() return fade(P().accent_fill, 0.6) end }
    elseif H.header == "ruler" then
      return ui.Path { width = w, height = 6, fill_color = "transparent", stroke_width = 1,
        stroke_color = function() return P().line_strong end,
        d = function() return morf.geometry.ruler(w(), 6, { pitch = 8, major = 5 }) end }
    elseif H.header == "wave" then
      local size, h = 360, draw.get(Hh) or 46
      local function x() return math.floor((w() - size) / 2) end
      return ui.Item { x = x, width = size, height = h, clip = true,
        ui.Path { width = size, height = h, d = wave(size, h, 0), fill_color = function() return fade(P().accent_fill, 0.12) end },
        ui.Path { width = size, height = h, d = wave(size, h, 1.4), fill_color = function() return fade(P().tertiary or P().accent_fill, 0.1) end } }
    end
  end
end
