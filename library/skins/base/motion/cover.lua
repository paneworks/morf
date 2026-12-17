-- The base skin's `change_skin` verb (lib.kit.motion): the look a surface
-- had, held over it, drained through a liquid hole that opens from a point
-- -- a ring of drops riding its rim -- until the new look fills it.
local morf = require("morf")
local ui = require("morf.ui")

local DURATION, SAMPLES, DROPS = 620, 30, 7

local function in_out(u) return u < 0.5 and 4 * u ^ 3 or 1 - (-2 * u + 2) ^ 3 / 2 end

return function(theme, draw, verbs)
  --- Covers `root` with its old look and opens a hole through it from
  --- `o.x`, `o.y` (its centre): `o.picture` the held frame (a scrim until
  --- it shows, or without one), `o.width`, `o.height` the root's size,
  --- `o.held` (the hole waits for `go()`), `o.on_done()` once the cover
  --- is gone. Returns `{ go, stop }`.
  function verbs.change_skin(root, o)
    o = o or {}
    local finished = false
    local function finish()
      if finished then return end
      finished = true
      if o.on_done then o.on_done() end
    end
    local W = o.width or root.layout_width or 0
    local H = o.height or root.layout_height or 0
    if theme.reduced or W <= 0 or H <= 0 then
      finish()
      return { stop = function() end, go = function() end }
    end
    local cx, cy = o.x or W / 2, o.y or H / 2
    local reach = 0
    for _, c in ipairs { { 0, 0 }, { W, 0 }, { 0, H }, { W, H } } do
      reach = math.max(reach, math.sqrt((c[1] - cx) ^ 2 + (c[2] - cy) ^ 2))
    end
    reach = reach * 1.2
    local keys = {}
    local function key(node, property, u, value)
      keys[node] = keys[node] or {}
      keys[node][property] = keys[node][property] or {}
      table.insert(keys[node][property], { at = u, value = value })
    end
    local function place(node, u, x, y, d)
      d = math.max(1e-3, d)
      key(node, "x", u, x - d / 2)
      key(node, "y", u, y - d / 2)
      key(node, "width", u, d)
      key(node, "height", u, d)
    end
    local hole = ui.SdfShape { shape = "circle" }
    local shapes = { hole }
    for i = 1, DROPS do shapes[i + 1] = ui.SdfShape { shape = "circle", operation = "smooth_union" } end
    for s = 0, SAMPLES do
      local u = s / SAMPLES
      local r = reach * in_out(u)
      place(hole, u, cx, cy, 2 * r)
      for i = 1, DROPS do
        local a = (i / DROPS) * 2 * math.pi + u * 1.6 + i * 0.9
        local lead = r * (1.04 + 0.09 * math.sin(u * 9 + i * 1.7))
        place(shapes[i + 1], u, cx + lead * math.cos(a), cy + lead * math.sin(a), r * 0.34 * (1 - u ^ 2))
      end
    end
    local picture = o.picture and ui.Image { source = o.picture, anchors = { fill = true } }
    local tokens = require("lib.kit.tokens")
    local cover = ui.Item { id = "kit-change-skin", anchors = { fill = true }, z = 100000, mask_invert = true,
      mask = ui.Sdf { blend = math.max(6, math.min(W, H) * 0.05), fill_color = "#ffffff", table.unpack(shapes) },
      ui.Rect { anchors = { fill = true }, color = tokens.role("scrim"),
        visible = function() return picture == nil or picture.status ~= "ready" end } }
    if picture then ui.reparent(picture, cover) end
    ui.reparent(cover, root)
    local tracks = {}
    for node, properties in pairs(keys) do
      for property, list in pairs(properties) do
        node[property] = list[1].value
        tracks[#tracks + 1] = { node = node, property = property, duration = DURATION, keyframes = list }
      end
    end
    local running, started
    local function done()
      if cover then ui.destroy(cover, true) cover = nil end
      finish()
    end
    local function go()
      if started or not cover then return end
      started = true
      running = morf.animation.play { { parallel = tracks }, on_finished = function() running = nil done() end }
    end
    if not o.held then go() end
    return { go = go, stop = function()
      if running then local r = running running = nil r:stop() end
      done()
    end }
  end
end
