-- The base skin's swap verb (lib.kit.motion): how a page gives way to
-- the next. `swap(t, spec, o)` returns the transition, a function of the
-- page going, the page coming and the direction.
local morf = require("morf")
local ui = require("morf.ui")

return function(theme, draw, verbs)
  local P = theme.P
  local fade = draw.fade

  --- The edge of a page sliding over another as a meniscus: a box with a
  --- lens melted onto its leading side, the middle ahead of the corners
  --- while the page is still on its way and flat once it has landed. The
  --- page behind gets the same front in its own box, inverted.
  local function meniscus(front, back, push, W, H, under, d, go)
    local B, c0 = 40, math.max(24, math.min(64, W * 0.1))
    local p0, p1 = push and 1 or 0, push and 0 or 1
    local s0, s1 = push and W or under * W, push and under * W or W
    local function shade() return fade(morf.color("#000006"), P().dark and 0.25 or 0.07) end
    -- The front's mask, the inverted one behind it, and the front's line
    -- (its shadow in a skin with depth) over the page behind, which
    -- darkens under the shade.
    local flat = (theme.shape or {}).flat == true
    local edge = ui.Sdf { anchors = { fill = true }, z = 1001, fill_color = "#00000000", blend = c0 * 0.7,
      stroke_width = flat and 1 or 0, stroke_color = function() local p = P() return p.line_strong or p.border end,
      shadow_color = function() return fade(morf.color("#000006"), flat and 0 or (P().dark and 0.5 or 0.16)) end,
      shadow_blur = flat and 0 or 14 }
    local dim = ui.Rect { anchors = { fill = true }, z = 1000, color = shade }
    local masks = {}
    for i, shift in ipairs { { 0, 0 }, { s0, s1 }, { s0, s1 } } do
      local mask = i == 3 and edge or ui.Sdf { fill_color = "#ffffff", blend = c0 * 0.7 }
      local box = ui.SdfShape { shape = "box", y = -B, height = H + 2 * B }
      local lens = ui.SdfShape { shape = "ellipse", operation = "smooth_union", y = H * 0.1, height = H * 0.8 }
      ui.reparent(box, mask)
      ui.reparent(lens, mask)
      go(box, "x", shift[1] + c0 * p0, shift[2] + c0 * p1, d)
      go(box, "width", W + B - c0 * p0, W + B - c0 * p1, d)
      go(lens, "x", shift[1], shift[2], d)
      go(lens, "width", 2 * c0 * p0, 2 * c0 * p1, d)
      masks[i] = mask
    end
    front.mask, front.mask_invert = masks[1], false
    back.mask, back.mask_invert = masks[2], true
    ui.reparent(dim, back)
    ui.reparent(edge, back)
    go(dim, "opacity", 1 - p0, 1 - p1, d)
    return { edge, dim }
  end

  --- A transition from `o`: `to` comes from (`in_x` widths along the
  --- direction, `in_y` px, `in_opacity`, `in_scale`), `from` leaves to the
  --- `out_*` values; `over`, the page in front slides the full width behind
  --- a meniscus while the one behind drifts `under` widths; `pour`, the
  --- new page floods over the old from the side it comes from, through a
  --- mask of drops melted into one front, the middle one leading; the old
  --- one is shown only past the front.
  function verbs.swap(t, spec, o)
    local latest
    -- Which pour last masked a page: one that finishes (or is cut short)
    -- takes away only the masks still its own.
    local owner, pours = setmetatable({}, { __mode = "k" }), 0
    local function width(node) return tonumber(draw.get(spec.width)) or (node and node.layout_width) or t.width or 400 end
    return function(from, to, direction, done)
      latest = to
      direction = direction or 1
      done = done or function() end
      local W = width(to)
      local function reset(node) node.translate_x, node.translate_y, node.opacity, node.scale, node.z = 0, 0, 1, 1, 0 end
      if theme.reduced or not from then
        reset(to)
        if from and from ~= to then from.visible = false reset(from) end
        return done()
      end
      local steps = {}
      local function go(node, prop, a, b, duration, easing, delay)
        node[prop] = a
        steps[#steps + 1] = { node = node, property = prop, to = b, duration = duration, easing = easing or "out_cubic",
          delay = delay }
      end
      local d = o.duration or theme.duration.page
      if o.pour then
        reset(to)
        to.z, from.z = 1, 0
        local H = to.layout_height or t.height or 400
        local x0 = direction > 0 and 0 or W
        local reach = 2.1 * math.sqrt(W * W + H * H)
        local seam = math.max(24, math.min(W, H) * 0.12)
        -- The two masks, and the front itself: a wash of the accent with a
        -- rim, inside the new page, gone by the time it has landed.
        local wet = ui.Sdf { anchors = { fill = true }, z = 1000, blend = seam,
          fill_color = function() return fade(P().accent_bg, 0.06) end,
          stroke_color = function() return fade(P().accent_bg, 0.3) end, stroke_width = 2 }
        local masks = { ui.Sdf { fill_color = "#ffffff", blend = seam }, ui.Sdf { fill_color = "#ffffff", blend = seam }, wet }
        for _, mask in ipairs(masks) do
          for k, along in ipairs { 0.5, 0.12, 0.88 } do
            local cy = H * along
            local drop = ui.SdfShape { shape = "circle", operation = k > 1 and "smooth_union" or nil,
              x = x0, y = cy, width = 0, height = 0 }
            ui.reparent(drop, mask)
            local D, delay = reach * (k == 1 and 1 or 0.9), k == 1 and 0 or 60
            for prop, value in pairs { x = x0 - D / 2, y = cy - D / 2, width = D, height = D } do
              steps[#steps + 1] = { node = drop, property = prop, to = value, duration = d, easing = "in_out_quad",
                delay = delay }
            end
          end
        end
        pours = pours + 1
        local mine = pours
        to.mask, to.mask_invert = masks[1], false
        from.mask, from.mask_invert = masks[2], true
        owner[to], owner[from] = mine, mine
        ui.reparent(wet, to)
        steps[#steps + 1] = { node = wet, property = "opacity", duration = d + 60,
          keyframes = { { at = 0, value = 1 }, { at = 0.3, value = 1 }, { at = 0.7, value = 0 }, { at = 1, value = 0 } } }
        morf.animation.play { { parallel = steps }, on_finished = function()
          ui.destroy(wet)
          for _, node in ipairs { to, from } do
            if owner[node] == mine then node.mask, node.mask_invert, owner[node] = nil, false, nil end
          end
          if from ~= latest then from.visible = false reset(from) end
          if to == latest then to.z = 0 end
          done()
        end }
        return
      end
      local marks = {}
      if o.over then
        local front, back = to, from
        if direction < 0 then front, back = from, to end
        front.z, back.z = 1, 0
        local extra = meniscus(front, back, direction > 0, W, front.layout_height or t.height or 400, o.under or 0.3, d, go)
        pours = pours + 1
        marks = { front, back, mine = pours, extra = extra }
        owner[front], owner[back] = pours, pours
        if direction > 0 then
          go(to, "translate_x", W, 0, d)
          go(from, "translate_x", 0, -W * (o.under or 0.3), d)
          to.opacity, from.opacity = 1, 1
        else
          go(from, "translate_x", 0, W, d)
          go(to, "translate_x", -W * (o.under or 0.3), 0, d)
          to.opacity, from.opacity = 1, 1
        end
      else
        go(to, "translate_x", direction * W * (o.in_x or 0), 0, d, o.easing)
        go(to, "translate_y", o.in_y or 0, 0, d, o.easing)
        go(to, "opacity", o.in_opacity or 1, 1, o.fade_in or d, "linear", o.delay)
        go(to, "scale", o.in_scale or 1, 1, d, o.easing)
        steps[#steps + 1] = { node = from, property = "translate_x", to = -direction * W * (o.out_x or 0), duration = d,
          easing = o.easing or "out_cubic" }
        steps[#steps + 1] = { node = from, property = "translate_y", to = o.out_y or 0, duration = d, easing = "out_cubic" }
        steps[#steps + 1] = { node = from, property = "opacity", to = o.out_opacity or 1, duration = o.fade_out or d,
          easing = "linear" }
        steps[#steps + 1] = { node = from, property = "scale", to = o.out_scale or 1, duration = d, easing = "out_cubic" }
      end
      morf.animation.play { { parallel = steps }, on_finished = function()
        for _, node in ipairs(marks.extra or {}) do ui.destroy(node) end
        for _, node in ipairs(marks) do
          if owner[node] == marks.mine then node.mask, node.mask_invert, owner[node] = nil, false, nil end
        end
        if from ~= latest then from.visible = false reset(from) end
        if to == latest then to.z = 0 end
        done()
      end }
    end
  end
end
