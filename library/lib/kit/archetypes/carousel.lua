-- AdwCarousel (morf-kit's carousel.rs): pages side by side along a strip
-- and a fractional position across them -- moved by a swipe, a mouse drag,
-- the wheel, the arrows at its sides and the keys, and carried to rest on a
-- page by a spring -- with an indicator under it that follows the position
-- (`indicator`: "dots", the default, "lines", or false).
--
--     local node, car = require("lib.kit.archetypes.carousel").make {
--       id = "tips", width = 520, height = 300,
--       pages = { first_node, function(w, h) return second_node end },
--       current = 1, spacing = 0, wrap = false, interactive = true,
--       allow_mouse_drag = true, allow_long_swipes = false, allow_scroll_wheel = true,
--       reveal_duration = 0, orientation = "horizontal",
--       scroll_params = { damping_ratio = 1, mass = 0.5, stiffness = 500 },
--       on_page_changed = function(index) end,   -- each time it rests, from 1
--       on_changed = function(index) end,        -- when the page it rests on changes
--     }
--     car.scroll_to(3, true) car.next() car.previous() car.go(3) car.current() car.position()
--     car.append(page) car.prepend(page) car.insert(page, at) car.remove(at) car.reorder(from, to)
--     car.n_pages() car.get_nth_page(i)
--
-- A page is a node or a builder `function(width, height)`, built when it
-- first comes near the view. `car.position()` is libadwaita's (0 the first
-- page); `car.t` is the archetype's state. With a `reveal_duration` a page
-- added or removed grows or shrinks in place. Ids: `<id>-slides`,
-- `<id>-swipe`, `<id>-previous`, `<id>-next`, `<id>-indicator`, `<id>-dot-<i>`.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local animation = require("lib.kit.animation")

local M = {}
M.orientations = { "horizontal", "vertical" }

local serial = 0

function M.make(spec)
  spec = spec or {}
  local press = require("lib.kit.archetypes.press")
  local selection = require("lib.kit.archetypes.selection")
  local swipe = require("lib.kit.swipe")
  serial = serial + 1
  local key = "kit.carousel." .. serial
  local id = spec.id
  local W_raw, H_raw = spec.width or 520, spec.height or 300
  local W_dyn, H_dyn = type(W_raw) == "function", type(H_raw) == "function"
  local function W() return W_dyn and (W_raw() or 520) or W_raw end
  local function H() return H_dyn and (H_raw() or 300) or H_raw end
  local indicator = spec.indicator
  if indicator == nil then indicator = "dots" end
  local BAR = indicator and 40 or 0
  local function SH() return math.max(1, H() - BAR) end
  local W_prop = W_dyn and W or W_raw
  local H_prop = H_dyn and H or H_raw
  local SH_prop = H_dyn and SH or (H_raw - BAR)
  local vertical = spec.orientation == "vertical"
  local spacing = spec.spacing or 0
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  local revision = morf.signal(key .. ".revision", 0)
  local function bump() revision:set(revision:get() + 1) end
  local slots = {}
  local strip = ui.Item {}
  local car
  local shortcuts = {}
  for _, name in ipairs { "Left", "Right", "Up", "Down", "Home", "End" } do
    shortcuts[name] = function() return car.send("key", name, "").handled end
  end
  local area = ui.MouseArea { id = sid("swipe"), width = W_prop, height = SH_prop, focus_policy = "none", cursor = "grab", strip }
  local viewport = ui.Item { id = sid("slides"), width = W_prop, height = SH_prop, clip = true, focus_policy = "strong",
    accessible_role = "list", accessible_name = spec.accessible_name or "Slides", shortcuts = shortcuts, area }
  local root = ui.Item { id = id, width = W_prop, height = H_prop, viewport }
  local function stride() return (vertical and SH() or W()) + spacing end

  local settings = { owner = root }
  for _, k in ipairs { "interactive", "allow_mouse_drag", "allow_long_swipes", "allow_scroll_wheel", "reveal_duration",
    "scroll_params", "orientation", "wrap" } do settings[k] = spec[k] end
  settings.spacing = spacing
  settings.mirrored = function() return root.effective_direction == "rtl" end
  local last_page
  settings.on_page_changed = function(page)
    if spec.on_page_changed then spec.on_page_changed(page + 1) end
    if page + 1 ~= last_page then
      last_page = page + 1
      if spec.on_changed then spec.on_changed(page + 1) end
    end
  end
  -- The kit's `page` verb between the pages the position lies between:
  -- `at`, carried to `to` with a release; a pair left behind is settled.
  local pair
  local function paged(at, to, velocity)
    local lo = math.floor(math.min(at, to or at))
    local hi = math.max(lo + 1, math.ceil(math.max(at, to or at)))
    local from_slot, to_slot = slots[lo + 1], slots[hi + 1]
    if not (from_slot and to_slot) then return end
    local pages = { from = from_slot.node or from_slot.holder, to = to_slot.node or to_slot.holder }
    local verbs = require("lib.kit.motion").current()
    if pair and (pair.from ~= pages.from or pair.to ~= pages.to) then
      verbs.page(pair, { progress = lo >= pair.hi and 1 or 0, direction = 1, release = { land = true } })
    end
    pair = { from = pages.from, to = pages.to, hi = hi }
    verbs.page(pages, { progress = (at - lo) / (hi - lo), direction = 1 })
    if to then
      verbs.page(pages, { progress = (to - lo) / (hi - lo), direction = 1,
        release = require("lib.kit.gesture").release(0, 1, (velocity or 0) / (hi - lo)) })
    end
  end
  local running
  settings.on_animate = function(from, to, velocity)
    if running then running.pause() running = nil end
    if from ~= to then paged(from, to, velocity) end
    local params = car.t
    local mine
    mine = animation.spring { value_from = from, value_to = to, initial_velocity = velocity or 0,
      spring_params = animation.spring_params(params.damping_ratio, params.mass, params.stiffness),
      target = animation.callback_target(function(v) if running == mine then car.send("position", v) end end),
      on_done = function() if running == mine then running = nil car.send("settle", to) end end }
    running = mine
    mine.play()
  end
  settings.on_wheel_pause = function(ms) morf.time.timer(ms, function() car.send("wheel_ready") end, false) end
  car = control.headless("Carousel", settings)
  local t = car.t

  -- Where each page stands: the pages before it, each as wide as it has
  -- grown.
  local function offset(slot)
    revision:get()
    local at = 0
    for _, s in ipairs(slots) do
      if s == slot then return at * stride() end
      at = at + s.size:get()
    end
    return at * stride()
  end
  local function shown_at() return -(t.position or 0) * stride() end
  if vertical then strip.y = shown_at else
    strip.x = function()
      local x = shown_at()
      return root.effective_direction == "rtl" and -x or x
    end
  end
  local function place(slot)
    if vertical then slot.holder.y = function() return offset(slot) end
    else
      slot.holder.x = function()
        local x = offset(slot)
        return root.effective_direction == "rtl" and -x or x
      end
    end
  end
  local function make_slot(page, grow)
    serial = serial + 1
    local slot = { page = page, built = false, size = morf.signal(key .. ".size." .. serial, grow and 0 or 1) }
    slot.holder = ui.Item { width = W_prop, height = SH_prop, clip = true }
    ui.reparent(slot.holder, strip)
    place(slot)
    return slot
  end
  local function build(slot)
    if slot.built then return end
    slot.built = true
    local node = type(slot.page) == "function" and slot.page(W_prop, SH_prop) or slot.page
    if node then ui.reparent(node, slot.holder) end
    slot.node = node
  end
  -- A page grows or shrinks over `reveal_duration`.
  local function reveal(slot, to, on_done)
    local duration = t.reveal_duration or 0
    if duration <= 0 then slot.size:set(to) bump() if on_done then on_done() end return end
    animation.timed { value_from = slot.size:get(), value_to = to, duration = duration, easing = "out_cubic",
      target = animation.callback_target(function(v) slot.size:set(v) bump() end), on_done = on_done }.play()
  end
  -- Built as they come near the view.
  morf.effect(key .. ".build", function()
    revision:get()
    local p = t.position or 0
    for i, slot in ipairs(slots) do
      if math.abs((i - 1) - p) < 1.5 then build(slot) end
    end
  end, { owner = root })

  local handle = { node = root, t = t, ctl = car }
  local function sync_count() car.configure("n_pages", #slots) end
  function handle.insert(page, at)
    at = math.max(1, math.min(#slots + 1, at or (#slots + 1)))
    local slot = make_slot(page, (t.reveal_duration or 0) > 0 and #slots > 0)
    table.insert(slots, at, slot)
    car.send("insert", at - 1)
    bump()
    reveal(slot, 1)
    return slot.holder
  end
  function handle.append(page) return handle.insert(page, #slots + 1) end
  function handle.prepend(page) return handle.insert(page, 1) end
  function handle.remove(at)
    local slot = slots[at]
    if not slot then return end
    reveal(slot, 0, function()
      for i, s in ipairs(slots) do
        if s == slot then
          table.remove(slots, i)
          car.send("remove", i - 1)
          break
        end
      end
      ui.destroy(slot.holder, true)
      bump()
    end)
  end
  function handle.reorder(from, to)
    local slot = slots[from]
    if not slot or not slots[to] or from == to then return end
    table.remove(slots, from)
    table.insert(slots, to, slot)
    car.send("reorder", from - 1, to - 1)
    bump()
  end
  function handle.n_pages() return t.n_pages or 0 end
  function handle.get_nth_page(i) local slot = slots[i] if slot then build(slot) return slot.node end end
  function handle.scroll_to(i, animate) car.send("scroll_to", (i or 1) - 1, animate ~= false) end
  function handle.go(i)
    local n = #slots
    if n == 0 then return end
    if i < 1 or i > n then
      if not t.wrap then return end
      i = (i - 1) % n + 1
    end
    handle.scroll_to(i, true)
  end
  function handle.next() car.send("next") end
  function handle.previous() car.send("previous") end
  function handle.current() return t.current end
  function handle.position() return t.position end
  handle.get_n_pages, handle.get_position = handle.n_pages, handle.position

  for _, page in ipairs(spec.pages or {}) do
    slots[#slots + 1] = make_slot(page, false)
  end
  sync_count()
  local first = math.max(1, math.min(#slots, spec.current or 1))
  car.configure("position", first - 1)
  last_page = first
  bump()

  -- Swipe, mouse drag and wheel handlers on the area wrapping the page strip.
  area.on_wheel = function(_, _, _, _, step_x, step_y)
    return car.send("wheel", step_x or 0, step_y or 0).handled
  end
  local tracker = swipe.track(area, {
    snap_points = function()
      local points = {}
      for i = 1, (t.n_pages or 0) do points[i] = i - 1 end
      return points
    end,
    progress = function() return t.position or 0 end,
    distance = stride, orientation = vertical and "vertical" or "horizontal",
    allow_mouse_drag = spec.allow_mouse_drag ~= false, allow_long_swipes = spec.allow_long_swipes == true,
    mirrored = function() return root.effective_direction == "rtl" end,
    enabled = function() return t.interactive ~= false end,
    on_pressed = function() morf.focus.set(viewport, true) end,
    on_begin_swipe = function() if running then running.pause() running = nil end end,
    on_update_swipe = function(p)
      car.send("position", p)
      paged(t.position or p)
    end,
    on_end_swipe = function(velocity, to) car.send("scroll_to", to, true, velocity) end })

  local function arrow(dir)
    local can = function()
      local n = t.n_pages or 0
      return t.wrap or (dir < 0 and (t.current or 1) > 1) or (dir > 0 and (t.current or 1) < n)
    end
    return press.make("button", { id = sid(dir < 0 and "previous" or "next"), variant = "circular osd",
      accessible_name = dir < 0 and "Previous page" or "Next page", width = 36, height = 36,
      icon = dir < 0 and "chevron_left" or "chevron_right", z = 2,
      x = dir < 0 and 8 or (W_dyn and function() return W() - 44 end or (W_raw - 44)),
      y = H_dyn and function() return SH() / 2 - 18 end or ((H_raw - BAR) / 2 - 18),
      enabled = can, opacity = function() return can() and 1 or 0.35 end,
      on_clicked = function() if dir < 0 then handle.previous() else handle.next() end end })
  end
  if spec.arrows ~= false and not vertical then
    ui.reparent(arrow(-1), viewport)
    ui.reparent(arrow(1), viewport)
  end
  if indicator then
    local size = indicator == "lines" and 24 or 16
    local items = function()
      local list = {}
      for i = 1, (t.n_pages or 0) do list[i] = { label = "Page " .. i } end
      return list
    end
    ui.reparent(selection.make("carousel_indicator_" .. indicator, { id = sid("indicator"), accessible_name = "Page",
      items = items, item_width = size, item_height = 20,
      x = function() return math.floor((W() - (t.n_pages or 0) * size) / 2) end,
      y = H_dyn and function() return SH() + (BAR - 20) / 2 end or ((H_raw - BAR) + (BAR - 20) / 2),
      current = function() return t.current end,
      position = function() return t.position end,
      item_id = function(i) return sid("dot-" .. i) end,
      on_current_changed = function(i) if i ~= t.current then handle.scroll_to(i, true) end end }), root)
  end
  -- AdwCarousel's settings, read and set; the swipe's own told too.
  for _, k in ipairs { "interactive", "allow_mouse_drag", "allow_long_swipes", "allow_scroll_wheel",
    "reveal_duration", "scroll_params", "spacing" } do
    handle["get_" .. k] = function()
      if k == "scroll_params" then
        return settings[k] or animation.spring_params(t.damping_ratio, t.mass, t.stiffness)
      end
      local v = t[k]
      if v == nil then v = settings[k] end
      return v
    end
    handle["set_" .. k] = function(v)
      settings[k] = v
      if k == "scroll_params" and type(v) == "table" then
        car.configure(k, { damping_ratio = v.damping_ratio, mass = v.mass, stiffness = v.stiffness })
      else
        car.configure(k, v)
      end
      local tell = tracker["set_" .. k]
      if tell then pcall(tell, v) end
    end
  end
  -- AdwSwipeable: what the swipe over it reads.
  for k, f in pairs(tracker.swipeable or {}) do handle[k] = f end
  handle.swipeable = tracker.swipeable
  for _, k in ipairs { "x", "y", "anchors", "visible", "z" } do if spec[k] ~= nil then root[k] = spec[k] end end
  return root, handle
end

return M
