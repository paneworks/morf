-- The base skin's press and focus verbs (lib.kit.motion): `press` pours
-- the pressed tone out of where a press went down; `focus` floods a ring
-- from the caret as focus arrives and drains it back as it leaves.
local morf = require("morf")
local ui = require("morf.ui")

return function(theme, draw, verbs)
  --- What a control or an entry wears under the pointer and on a press
  --- (`t` its live state, `o.ink` and `o.wash` its colours): nothing here,
  --- where each drawing has its own hover and press.
  function verbs.feedback() return nil end

  --- A press pouring out of where it went down (`t.press_x`, `t.press_y`,
  --- the middle for a key's): a disc of the pressed tone that grows to
  --- cover a control of `radius` (a function) and fades once it is let go.
  --- `down()` is the pressed tone and `up()` the one under it, so the
  --- disc adds only the difference. Made at the first press, hidden at rest.
  function verbs.press(t, radius, down, up)
    local holder = ui.Item { anchors = { fill = true } }
    local node, frame, disc
    local function make()
      frame = ui.SdfShape { shape = "box" }
      disc = ui.SdfShape { shape = "circle", operation = "intersect" }
      node = ui.Sdf { anchors = { fill = true }, visible = false, frame, disc,
        fill_color = function()
          local top, under = down(), up()
          if top.a >= 0.999 or under.a >= 0.999 then return top end
          return top:alpha(math.max(0, math.min(1, (top.a - under.a) / (1 - under.a))))
        end }
      ui.reparent(node, holder)
    end
    local was, running = false, nil
    morf.effect("kit.default.press_pour." .. tostring(holder), function()
      local on = t.down == true
      if on == was then return end
      was = on
      if running then running:stop() running = nil end
      if not node then make() end
      local W, H = t.width or 0, t.height or 0
      if on then
        local x, y = t.press_x or -1, t.press_y or -1
        if x < 0 or y < 0 then x, y = W / 2, H / 2 end
        local reach = 2 * math.sqrt(math.max(x, W - x) ^ 2 + math.max(y, H - y) ^ 2) + 2
        frame.x, frame.y, frame.width, frame.height, frame.radius = 0, 0, W, H, radius()
        disc.x, disc.y, disc.width, disc.height = x, y, 1e-3, 1e-3
        node.opacity, node.visible = 1, true
        running = morf.animation.play { { parallel = {
          { node = disc, property = "x", to = x - reach / 2, duration = 300, easing = "out_cubic" },
          { node = disc, property = "y", to = y - reach / 2, duration = 300, easing = "out_cubic" },
          { node = disc, property = "width", to = reach, duration = 300, easing = "out_cubic" },
          { node = disc, property = "height", to = reach, duration = 300, easing = "out_cubic" } } } }
      else
        running = morf.animation.play { { node = node, property = "opacity", to = 0, duration = 220, easing = "out_quad" },
          on_finished = function(reason) if reason == "completed" and not was then node.visible = false end end }
      end
    end, { owner = holder })
    return holder
  end

  --- Focus arriving at `node`: `disc`, a shape cutting its field, swells
  --- from `o.x()` across the middle of `o.size()` (its width and height)
  --- while `o.on()`, so the ring runs round both ways from there, and
  --- drains back to it once not.
  function verbs.focus(node, disc, o)
    local was, running
    morf.effect("kit.default.text_field.ring." .. tostring(node), function()
      local on = o.on() == true
      if on == was then return end
      was = on
      local w, h = o.size()
      local cx = math.max(0, math.min(w, o.x()))
      local cy = h / 2
      local reach = 2 * math.sqrt(math.max(cx, w - cx) ^ 2 + cy ^ 2) + 8
      if running then running:stop() running = nil end
      if on and theme.reduced then
        disc.x, disc.y, disc.width, disc.height = cx - reach / 2, cy - reach / 2, reach, reach
        return
      end
      if on then disc.x, disc.y, disc.width, disc.height = cx, cy, 0, 0 end
      local D = on and reach or 0
      local ease, ms = on and "out_cubic" or "in_quad", on and 420 or 260
      local steps = {}
      for property, value in pairs { x = cx - D / 2, y = cy - D / 2, width = D, height = D } do
        steps[#steps + 1] = { node = disc, property = property, to = value, duration = ms, easing = ease }
      end
      running = morf.animation.play { { parallel = steps } }
    end, { owner = node })
  end
end
