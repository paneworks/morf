-- The tsugumori skin's screen frame (the Panel's `frame` slot): the
-- surface tone round a square opening, joined without a seam, and a ruler
-- along each side of the opening whose ticks rise from its lip into the
-- band, placed by `S.frame_ruler`.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local STEP, LONG, MID = 10, 100, 50
  local PITCH, MAJOR, PAD = 8, 10, 4

  --- The ticks along side `edge` of an opening from `from` to `to` px
  --- along it, in the frame's box, as `{ at, length, major }`: one every
  --- 10 px along the top and bottom, 7 long every 100 and 4 every 50; one
  --- every 8 px down the sides from `from`, 5 long every tenth.
  function S.frame_ruler(edge, from, to)
    local out = {}
    if edge == "top" or edge == "bottom" then
      for at = math.ceil(from / STEP) * STEP, to, STEP do
        local major = at % LONG == 0
        out[#out + 1] = { at = at, length = major and 7 or (at % MID == 0 and 4 or 2), major = major }
      end
      return out
    end
    local k = 0
    for at = from, to, PITCH do
      out[#out + 1] = { at = at, length = k % MAJOR == 0 and 5 or 2, major = k % MAJOR == 0 }
      k = k + 1
    end
    return out
  end

  -- The opening's box at rest: the configuration's, else as laid out.
  local function lip(f, opening)
    local o = f.opening or {}
    if o.x ~= nil and o.y ~= nil and o.width ~= nil and o.height ~= nil then
      return get(o.x), get(o.y), get(o.width), get(o.height)
    end
    return opening.layout_x or 0, opening.layout_y or 0, opening.layout_width or 0, opening.layout_height or 0
  end

  -- One side's ruler: its minor and its major ticks, one path each.
  local function ruler(id, f, opening, edge)
    local function d(major)
      local x, y, w, h = lip(f, opening)
      local across = edge == "top" or edge == "bottom"
      local out = {}
      for _, tick in ipairs(S.frame_ruler(edge, (across and x or y) + PAD, (across and x + w or y + h) - PAD)) do
        if tick.major == major then
          local p, s = math.floor(tick.at) + 0.5, tick.length
          if edge == "top" then out[#out + 1] = ("M%g %g V%g "):format(p, y, y - s)
          elseif edge == "bottom" then out[#out + 1] = ("M%g %g V%g "):format(p, y + h, y + h + s)
          elseif edge == "left" then out[#out + 1] = ("M%g %g H%g "):format(x, p, x - s)
          else out[#out + 1] = ("M%g %g H%g "):format(x + w, p, x + w + s) end
        end
      end
      return #out > 0 and table.concat(out) or "M0 0"
    end
    local name = id and (id .. "-ruler-" .. edge) or nil
    local function path(kind, share)
      return ui.Path { id = name and (name .. "-" .. kind) or nil, anchors = { fill = true },
        d = function() return d(kind == "major") end, fill_color = "transparent", stroke_width = 1,
        stroke_color = function() return fade(P().accent_fill, share) end }
    end
    return ui.Item { id = name, anchors = { fill = true }, path("minor", 0.4), path("major", 0.72) }
  end

  return function(_, spec, node)
    return draw.frame(spec, { fill = function() return P().surface end, size = "none", edge = "smooth",
      seam = { profile = "quadratic", blend = 0 },
      marks = function(_, opening, f)
        if not opening then return nil end
        local id = f.id
        return ui.Item { id = id and (id .. "-marks") or nil, anchors = { fill = true },
          ruler(id, f, opening, "top"), ruler(id, f, opening, "bottom"),
          ruler(id, f, opening, "left"), ruler(id, f, opening, "right") }
      end }, node)
  end
end
