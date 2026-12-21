-- The battery widget (`widgets.battery`, docs/UI.md): its settings read as
-- bindings, the role its fill takes, its marks and its node, for every
-- skin's drawing of it (`kit.skins.battery(spec, look)`).
local morf = require("morf")
local ui = require("morf.ui")

local M = { LOW = 0.2, CRITICAL = 0.1, HALO = 1.5 }

--- Each mark's outline on a 24 px canvas.
M.MARKS = {
  alert = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M9.500 1h5L13.400 15h-2.800ZM12 17.500a2.750 2.750 0 1 1 0 5.500 2.750 2.750 0 0 1 0-5.500Z"/></svg>]],
  bolt = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M14 1 4.5 13.5H11L9.5 23 19.5 9.8H12.8Z"/></svg>]],
  leaf = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M22 2C10 2 3 7 3 15.5c0 1.7.4 3.2 1.2 4.5L2 22.2 3.8 24l2.3-2.3c1.4.8 2.9 1.3 4.6 1.3C19 23 22 14 22 2Z"/></svg>]],
  plug = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M7.5 1h3v6h3V1h3v6H20v5c0 3.8-2.7 6.9-6.3 7.5V23h-3.4v-3.5C6.7 18.900 4 15.800 4 12V7h3.500Z"/></svg>]],
  shield = [[<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 1 3.5 4.5V11c0 5.8 3.6 10.6 8.5 12 4.9-1.4 8.5-6.2 8.5-12V4.5Z"/></svg>]],
}

local function get(v) if type(v) == "function" then return v() end return v end

-- Each role's colour name in a palette that has no roles.
local ADWAITA = { ink = "window_fg", good = "success_bg", warn = "warning_bg", bad = "destructive_bg", info = "info_bg" }

--- `spec`'s settings as bindings over palette `P`: `charge`, `mark`, `saver`,
--- `tone` (the fill's role), `ink` and `fill`; `look.tone(role)` recolours a role.
function M.state(spec, P, look)
  local s = {}
  local function on(key) return get(spec[key]) == true end
  local function mains() return on("charging") or on("plugged") end
  local function role(name)
    local p = P()
    return p[name] or p[ADWAITA[name]]
  end
  function s.charge()
    local c = tonumber(get(spec.charge)) or 0
    if c ~= c then return 0 end
    return c < 0 and 0 or (c > 1 and 1 or c)
  end
  function s.saver() return on("saver") end
  function s.mark()
    local m = get(spec.mark)
    if m ~= nil then return (m ~= "leaf" and M.MARKS[m]) and m or "" end
    if on("charging") then return "bolt" end
    if on("plugged") then return "plug" end
    return s.charge() <= M.CRITICAL and "alert" or ""
  end
  function s.tone()
    if on("plain") then return "ink" end
    local c = s.charge()
    if not mains() and c <= M.CRITICAL then return "bad" end
    if not mains() and c <= M.LOW then return "warn" end
    if on("charging") then return "good" end
    return s.saver() and "info" or "ink"
  end
  function s.ink()
    local c = get(spec.color)
    if type(c) == "string" then return morf.color(c) end
    return c or role("ink")
  end
  function s.fill()
    local tone = s.tone()
    if tone == "ink" then return s.ink() end
    local own = look and look.tone and look.tone(tone)
    return own and get(own) or role(tone)
  end
  return s
end

local walks = 0
-- A layer's `source`, `source_morph_to` and `morph_progress` walking onto each mark `want` names.
local function walk(want, owner)
  walks = walks + 1
  local key = "kit.battery.mark." .. walks
  local first = want()
  local from, to = morf.signal(key .. ".from", first), morf.signal(key .. ".to", first)
  local side = morf.signal(key .. ".side", 0)
  morf.effect(key, function()
    local name = want()
    if name == "" or name == (side:get() == 0 and from:get() or to:get()) then return end
    if side:get() == 0 then to:set(name) side:set(1) else from:set(name) side:set(0) end
  end, { owner = owner })
  local function source(signal) return M.MARKS[signal:get()] or "" end
  return function() return source(from) end, function() return source(to) end, function() return side:get() end
end

--- The mark and the leaf in a body `body_w` by `h`: their `seats`, the layers
--- cutting their halo from the fill (`cut`) and the layers drawing them (`marks`).
function M.marks(s, body_w, h, seat, fade, id)
  local MARK, PAIR = h - 3, math.floor(h * 0.68)
  local function paired() return s.mark() ~= "" and s.saver() end
  local function size() return paired() and PAIR or MARK end
  local function place(x)
    local halo = ui.Item { anchors = { fill = true, margins = -M.HALO } }
    local box = ui.Item {
      x = function() return paired() and x or (body_w - MARK) / 2 end,
      y = function() return (h - size()) / 2 end,
      width = size, height = size,
      behavior = { x = seat, width = seat, height = seat },
      halo }
    return box, halo
  end
  local mark_box, mark_halo = place(body_w / 2 - PAIR - 1)
  local leaf_box, leaf_halo = place(body_w / 2 + 1)
  local source, source_to, progress = walk(s.mark, mark_box)
  local function mark_on() return s.mark() ~= "" and 1 or 0 end
  local function leaf_on() return s.saver() and 1 or 0 end
  local morph = { morph_progress = seat, opacity = fade }
  local fading = { opacity = fade }
  return {
    seats = { mark_box, leaf_box },
    cut = {
      ui.SdfShape { source = source, source_morph_to = source_to, morph_progress = progress, track = mark_halo,
        operation = "subtract", opacity = mark_on, behavior = morph },
      ui.SdfShape { source = M.MARKS.leaf, track = leaf_halo, operation = "subtract", opacity = leaf_on,
        behavior = fading },
    },
    marks = {
      ui.SdfShape { id = id and (id .. "-mark"), source = source, source_morph_to = source_to,
        morph_progress = progress, track = mark_box, opacity = mark_on, behavior = morph },
      ui.SdfShape { id = id and (id .. "-leaf"), source = M.MARKS.leaf, track = leaf_box, opacity = leaf_on,
        behavior = fading },
    },
  }
end

--- The widget from a skin's `shape`: `height`, `body` (the frame's layers) in the
--- ink at `frame_alpha`, `body_w`, the fill's `pad`, `inner_w`, `inner_h`, `cells`
--- (its layers), `least` and `snap` (its width), and `edged`.
function M.glyph(spec, theme, draw, look, shape)
  local s = M.state(spec, theme.P, look)
  local H, id = shape.height, spec.id
  local function named(part) return id and (id .. "-" .. part) or nil end
  local function field(props) return shape.edged and draw.edged(props) or props end
  local tint = draw.timing("tint")
  local level = ui.Item { id = named("level"), x = shape.pad, y = shape.pad, height = shape.inner_h,
    width = function()
      local c = s.charge()
      if c <= 0 then return 0 end
      local w = math.max(shape.least, shape.inner_w * c)
      return shape.snap and shape.snap(w) or w
    end,
    behavior = { width = draw.timing("charge") } }
  local marks = M.marks(s, shape.body_w, H, draw.timing("mark"), tint, id)
  local frame = field { id = named("frame"), anchors = { fill = true }, behavior = { fill_color = tint },
    fill_color = function() return s.ink():alpha(shape.frame_alpha) end }
  for i, layer in ipairs(shape.body) do frame[i] = layer end
  local fill = field { id = named("fill"), anchors = { fill = true }, fill_color = s.fill,
    behavior = { fill_color = tint } }
  for i, layer in ipairs(shape.cells) do fill[i] = layer end
  fill[#fill + 1] = ui.SdfShape { shape = "box", track = level, operation = "intersect" }
  for _, layer in ipairs(marks.cut) do fill[#fill + 1] = layer end
  local inked = field { id = named("marks"), anchors = { fill = true }, fill_color = s.ink }
  for i, layer in ipairs(marks.marks) do inked[i] = layer end
  local node = ui.Item { id = id, x = spec.x, y = spec.y, z = spec.z, anchors = spec.anchors, visible = spec.visible,
    opacity = spec.opacity, width = 2 * H, height = H, accessible_role = "meter",
    accessible_name = spec.accessible_name or "Battery", accessible_hidden = spec.accessible_hidden,
    level, marks.seats[1], marks.seats[2], ui.Sdf(frame), ui.Sdf(fill), ui.Sdf(inked) }
  node.accessible = { value = s.charge, minimum = 0, maximum = 1 }
  return node
end

return M
