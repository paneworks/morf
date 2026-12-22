-- The default kit's Scroll skin: a GtkScrolledWindow's overlay scroll bar
-- along its right edge while there is somewhere to scroll, shown as the
-- view moves or the pointer is on it and faded a second after, and with the
-- `undershoot_top` and `undershoot_bottom` classes a hairline and a short
-- shade along the edge the content goes on past; a view that refreshes
-- brings a raised disc down with the pull (`draw.refresh_indicator`).
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")

return function(S, theme, draw)
  local P = theme.P
  local R = theme.radius
  local X = theme.extra or {}
  local has = require("lib.kit.archetypes.press").has

  local function undershoot(t, top)
    local edge = top and "top" or "bottom"
    return ui.Item { anchors = { left = true, right = true, [edge] = true }, height = 6, z = 5,
      visible = function() if top then return not t.at_start end return not t.at_end end,
      X.undershoot_line ~= "only" and ui.Rect { anchors = { fill = true },
        gradient = function()
          local c = P().shade
          return { angle = top and 180 or 0, stops = { c, c:alpha(0) } }
        end } or nil,
      X.undershoot_line ~= false and ui.Rect { anchors = { left = true, right = true, [edge] = true },
        height = (theme.shape or {}).stroke and math.max(1, math.floor(theme.shape.stroke.width or 1)) or 1,
        color = function()
          local p = P()
          if X.undershoot_line == "only" then return p.line or p.border end
          return p.headerbar_shade or p.shade
        end } or nil }
  end

  --- What a pull to refresh brings down over a view: a raised disc that
  --- follows the pull, grown as it nears the threshold, holding the skin's
  --- spinner, turned by the pull and running while the view refreshes.
  function draw.refresh_indicator(t, spec)
    local function pull() return math.max(0, math.min(1.4, t.pull or 0)) end
    local spinner = draw.motion.busy(24, function() return P().accent_bg end,
      { active = function() return t.refreshing end, anchors = { center_in = true } })
    spinner.rotation = function() return t.refreshing and 0 or pull() * 320 end
    return ui.Item { id = spec.id and (spec.id .. "-refresh") or nil,
      anchors = { left = true, right = true, top = true }, height = gesture.REST, z = 6,
      visible = function() return t.refreshing or (t.pull or 0) > 0.02 end,
      draw.surface { width = 40, height = 40, size = "full", radius = 20, anchors = { horizontal_center = true },
        y = function() return t.refreshing and (gesture.REST - 40) / 2 or pull() * gesture.REST / 2 - 20 end,
        scale = function() return t.refreshing and 1 or 0.3 + 0.7 * math.min(1, pull()) end,
        fill = function() return P().popover_bg end, depth = "shadow",
        behavior = { y = draw.quick() },
        spinner } }
  end

  function S.Scroll(t, spec)
    local flick = spec.flick
    local function room() return math.max(0, t.content_height - t.viewport_height) end
    local awake = morf.signal("kit.default.scroll.awake." .. tostring(spec.id or flick), false)
    local shown = morf.signal("kit.default.scroll.shown." .. tostring(spec.id or flick), theme.reduced == true)
    local nap, hide_timer, last
    local bar
    -- Whether the pointer is over the bar; false once the bar is gone.
    local function on_bar()
      local ok, over = pcall(function() return bar ~= nil and bar.contains_pointer end)
      return ok and over == true
    end
    local function schedule_hide()
      if hide_timer then hide_timer:cancel() end
      hide_timer = morf.time.timer(280, function()
        hide_timer = nil
        if not awake:get() and not on_bar() then shown:set(false) end
      end, false)
    end
        local inset_y = math.max(4, math.min(14, R.large or 4))
        bar = require("lib.kit.archetypes.range").make("scrollbar", { width = 10, orientation = "vertical",
        opacity = function()
          if awake:get() or theme.reduced or on_bar() then return 1 end
          return 0
        end,
        behavior = { opacity = draw.timing("scrollbar") },
        inverted = true, accessible_name = "Scroll position",
        anchors = { right = true, top = true, bottom = true, right_margin = 3, top_margin = inset_y, bottom_margin = inset_y },
        visible = function() return t.bar_y and (theme.reduced or shown:get() or on_bar()) end,
        value = function() return t.position_y end,
        size = function() return t.size_y end,
        handle_size = function() return math.max(24, t.size_y * t.viewport_height) end,
        on_moved = function(v) if flick then flick.content_y = v * room() end end })
    local function wake()
      if hide_timer then hide_timer:cancel() hide_timer = nil end
      shown:set(true)
      awake:set(true)
      if nap then nap:cancel() end
      nap = morf.time.timer(1000, function()
        nap = nil
        awake:set(false)
        if not theme.reduced and not on_bar() then schedule_hide() end      end, false)
    end
    local inside, bar_over = false, false
    morf.effect("kit.default.scroll.wake." .. tostring(bar), function()
      local at = t.position_y
      local live, over, on_bar = pcall(function()
        return flick and flick.contains_pointer or false, bar.contains_pointer or false
      end)
      if not live then return end
      if (last ~= nil and at ~= last) or (over and not inside) then
        wake()
      elseif on_bar and not bar_over then
        if hide_timer then hide_timer:cancel() hide_timer = nil end
        shown:set(true)
      elseif not on_bar and bar_over and not awake:get() and not theme.reduced then
        schedule_hide()
      end
      last, inside, bar_over = at, over, on_bar
    end, { owner = bar })
    local slots = { scroll_bar_y = bar, overscroll = spec.refreshes and draw.refresh_indicator(t, spec) or nil }
    local top, bottom = has(spec, "undershoot_top"), has(spec, "undershoot_bottom")
    if top or bottom then
      slots.edge_fade = ui.Item { anchors = { fill = true }, z = 5,
        top and undershoot(t, true) or nil, bottom and undershoot(t, false) or nil }
    end
    return slots
  end
end
