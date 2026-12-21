-- The probe's switch and button: a square trough whose block jumps
-- across it (draw.motion.travel), and a box with a hard edge that flashes
-- when pressed (draw.motion.press), its label and ring its parent's.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P = theme.P

  function S.switch(t)
    local TW, TH, K = 44, 20, 14
    local function ox() return math.floor(((t.width > 0 and t.width or 52) - TW) / 2) end
    local function oy() return math.floor(((t.height > 0 and t.height or 32) - TH) / 2) end
    local block = ui.Rect { id = "probe-switch", width = K, height = K,
      color = function() return t.checked and P().accent_fg or P().window_fg end }
    local was
    morf.effect("probe.switch." .. tostring(block), function()
      local on = t.checked ~= (t.mirrored == true)
      local box = { ox() + (on and TW - K - 3 or 3), oy() + (TH - K) / 2, K, K }
      if was == nil or was == on then block.x, block.y = box[1], box[2]
      else draw.motion.travel(block, { block.x, block.y, K, K }, box, 240) end
      was = on
    end, { owner = block })
    return {
      background = ui.Rect { x = ox, y = oy, width = TW, height = TH, border_width = 1,
        color = function() return t.checked and P().accent_bg or P().view_bg end,
        border_color = function() return P().window_fg end },
      indicator = block,
      badge = draw.ring(t, 0),
    }
  end

  local parent = S.Press
  function S.button(t, spec)
    local has = require("lib.kit.archetypes.press").has
    local slots = parent(t, spec)
    if has(spec, "titlebutton") or has(spec, "osd") then return slots end
    local function ground()
      local p = P()
      if has(spec, "suggested") then return p.accent_bg end
      if has(spec, "destructive") then return p.destructive_bg end
      return t.hovered and p.view_bg:mix(p.window_fg, 0.08) or p.view_bg
    end
    ui.destroy(slots.background, true)
    slots.background = ui.Item { anchors = { fill = true },
      ui.Rect { id = "probe-button", anchors = { fill = true }, color = ground, border_width = 1,
        border_color = function() return P().window_fg end },
      draw.motion.press(t, function() return 0 end, function() return P().accent_bg:mix(P().view_bg, 0.4) end, ground) }
    return slots
  end
end
