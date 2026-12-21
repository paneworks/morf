-- Navigations (the Navigation archetype): AdwNavigationView's push and
-- pop, AdwViewStack, GtkStack, AdwCarousel and AdwTabView.
--
--     local node, nav = navigation.make("navigation_view", {
--       width = 400, height = 600, current = "settings",
--       pages = { settings = build_settings,                          -- builders or nodes,
--         sound = navigation.page { title = "Sound", can_pop = true, child = build_sound } },
--       get_next_page = function() return "sound" end,                -- Alt+Right's page
--     })
--     nav.push("sound") ; nav.pop() ; nav.go("settings") ; nav.back()
--     nav.pop_to_tag("settings") ; nav.replace_with_tags { "settings", "sound" }
--     nav.visible_page() ; nav.previous_page() ; nav.find_page("sound")    -- { tag, title, can_pop }
--
-- A view stack's pages may carry `title`, `icon_name`, `badge_number`,
-- `needs_attention`, `visible` and `use_underline` (`nav.pages()` lists
-- them, for a view switcher's `stack`); `homogeneous` (or `hhomogeneous`,
-- `vhomogeneous`), when no size is given, sizes it to its largest page
-- rather than the one shown.
--
-- The skin moves a change of page; `animate_transitions = false` (a
-- navigation view) or `enable_transitions = false` (a view stack) cuts
-- instead, and `transition_duration` sets a stack's time.
-- `pop_on_escape = false` leaves Escape alone. A page's `on_showing`,
-- `on_shown`, `on_hiding` and `on_hidden` follow it;
-- `nav.visible_page_tag()` (`visible_child_name()`) and
-- `nav.transition_running()` ask.
--
-- Escape, Alt+Left and a mouse's back button pop a page that can pop,
-- wherever focus is inside it (its shortcuts), and so does a swipe from
-- left to right (lib.kit.swipe; `swipe_back = false` turns it off); Ctrl+Tab cycles a switcher; a carousel's arrows walk it. A
-- page is built when first shown and kept -- its scroll and focus with it
-- -- while it is in the stack. The skin's `transition(from, to, direction)`
-- moves the pages; without one the new page slides in from its side. Every
-- change, and a swipe back as it goes, passes through the kit's `page` verb.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local gesture = require("lib.kit.gesture")
local motion = require("lib.kit.motion")

-- The kit's `page` verb between `from` and `to`, `progress` of the way,
-- carried there on its spring with `release`.
local function paged(from, to, direction, progress, release)
  motion.current().page({ from = from, to = to }, { progress = progress, direction = direction, release = release })
end

local M = {}

-- A page's fields, each read by `get_<field>` and set by `set_<field>`:
-- on a page record (`navigation.page`), on what `pages()`, `find_page`
-- and `visible_page` return, the stack it is in shown again. A page's
-- name and tag are its key once added.
local FIELDS = { title = true, can_pop = true, icon_name = true, badge_number = true, needs_attention = true,
  visible = true, use_underline = true, starts_section = true, section_title = true, child = true, tag = true,
  name = true }
local function accessor(k)
  if type(k) ~= "string" then return nil end
  local verb, field = k:match("^([gs]et)_(.+)$")
  if not verb or not FIELDS[field] then return nil end
  return verb, field
end
local function read(v) if type(v) == "function" then return v() end return v end
local PAGE = {}
PAGE.__index = function(page, k)
  local verb, field = accessor(k)
  if verb == "get" then return function() return read(rawget(page, field)) end end
  if verb == "set" then
    return function(v)
      rawset(page, field, v)
      local changed = rawget(page, "_changed")
      if changed then changed(field) end
    end
  end
end
local RECORD = {}
RECORD.__index = function(rec, k)
  local verb, field = accessor(k)
  if verb == "get" then return function() return rawget(rec, field) end end
  if verb == "set" then
    return function(v)
      rawset(rec, field, v)
      local apply = rawget(rec, "_apply")
      if apply then apply(rawget(rec, "name"), field, v) end
    end
  end
end

--- AdwViewStackPages: a view stack's pages as a selection model --
--- `n_items()`, `get_item(i)` (a page record), `is_selected(i)`,
--- `select_item(i)` -- the shown page the one selected.
function M.stack_pages(stack)
  local model = {}
  local function list() return stack.pages() end
  function model.n_items() return #list() end
  function model.get_item_type() return "AdwViewStackPage" end
  model.item_type = "AdwViewStackPage"
  function model.get_item(i) return list()[i] end
  function model.is_selected(i) local p = list()[i] return p ~= nil and p.name == stack.t.current end
  function model.select_item(i) local p = list()[i] if p then stack.go(p.name) end return p ~= nil end
  --- The page shown, as a record or by name.
  function model.set_selected_page(page)
    local name = type(page) == "table" and page.name or page
    if name then stack.go(name) end
  end
  --- GtkSectionModel: the first and one-past-last positions of the
  --- section `i` is in; a page with `starts_section` opens one.
  function model.get_section(i)
    local pages = list()
    local first, last = 1, #pages + 1
    for j = 1, #pages do
      if pages[j].starts_section then
        if j <= i then first = j elseif j < last then last = j break end
      end
    end
    return first, last
  end
  model.selected_page = function() for _, p in ipairs(list()) do if p.name == stack.t.current then return p end end end
  model.get_selected_page = model.selected_page
  return model
end

--- AdwNavigationPage and AdwViewStackPage: a page's `child` (a builder or
--- a node) with its `title`, `can_pop` and, in a view stack, `icon_name`,
--- `badge_number`, `needs_attention`, `visible`, `use_underline`,
--- `starts_section` and `section_title`.
function M.page(spec) return setmetatable(spec or {}, PAGE) end

local function get(v) if type(v) == "function" then return v() end return v end

-- How each widget changes its pages: a stack pushes and pops, a switcher
-- shows one by name, a carousel walks them in order.
local MODE = { navigation_view = "stack", view_stack = "switcher", stack = "switcher", tab_view = "switcher",
  carousel = "carousel" }

function M.make(widget, spec)
  spec = spec or {}
  local W, H = spec.width, spec.height
  local builders, info, records = {}, {}, {}
  local names = {}
  for name, b in pairs(spec.pages or {}) do
    names[#names + 1] = name
    if getmetatable(b) == PAGE then
      builders[name], info[name] = b.child, b
      records[name] = { title = b.title, can_pop = b.can_pop ~= false, visible = b.visible ~= false }
    else
      builders[name], info[name] = b, {}
    end
  end
  table.sort(names)
  local built = {}
  local area = ui.Item { width = W, height = H, clip = true }
  local active=morf.signal("kit.navigation.active."..tostring(area),"")
  local full = {}
  for k, v in pairs(spec) do full[k] = v end
  full.widget = widget
  if full.mode == nil then full.mode = MODE[widget] end
  full.pages = spec.order or names
  full.records = records
  full.get_next_page, full.homogeneous, full.hhomogeneous, full.vhomogeneous = nil, nil, nil, nil
  full.next_page = spec.get_next_page ~= nil
  local root, t, ctl
  local shown
  local swiped = false
  full.on_get_next_page = function()
    local tag = spec.get_next_page and spec.get_next_page()
    if tag then ctl.send("push", tag) end
  end
  local function page(name)
    if not built[name] then
      local b = builders[name]
      -- A page added to the spec's table after it was made.
      if b == nil and spec.pages and spec.pages[name] ~= nil then
        local late = spec.pages[name]
        b = getmetatable(late) == PAGE and late.child or late
      end
      local node = type(b) == "function" and b() or b
      if not node then return nil end
      -- Outgoing pages still draw during their transition, but must stop
      -- accepting clicks and focus immediately. Keep this gate on a wrapper
      -- so the page's own enabled binding remains intact when it returns.
      local layer=ui.Item {width=W or function() return node.layout_width end,
        height=H or function() return node.layout_height end,visible=false,
        enabled=function() return active:get()==name end,node}
      ui.reparent(layer, area)
      built[name] = layer
    end
    return built[name]
  end
  -- A page change cuts when `animate_transitions` (a navigation view) or
  -- `enable_transitions` (a view stack) is false; else the skin moves it.
  local function animated()
    if widget == "navigation_view" then return get(spec.animate_transitions) ~= false end
    if widget == "view_stack" then return get(spec.enable_transitions) ~= false end
    return true
  end
  local running = morf.signal("kit.navigation.running." .. tostring(area), false)
  local generation = 0
  local shown_name
  local function notify(name, what)
    local i = name and info[name]
    local f = i and i["on_" .. what]
    if f then f() end
  end
  local function show(name, direction)
    local next_node = page(name)
    if not next_node or next_node == shown then return end
    local from, from_name = shown, shown_name
    shown, shown_name = next_node, name
    active:set(name)
    next_node.visible = true
    notify(from_name, "hiding")
    notify(name, "showing")
    generation = generation + 1
    local mine, finished = generation, false
    local function done()
      if finished then return end
      finished = true
      if mine == generation then running:set(false) end
      notify(name, "shown")
      notify(from_name, "hidden")
    end
    local transition = ctl and ctl.builders().transition
    if not from or swiped or not animated() then
      if from then from.visible = false from.translate_x = 0 from.opacity = 1 end
      done()
      return
    end
    paged(from, next_node, direction, 0)
    paged(from, next_node, direction, 1, gesture.release(0, 1, 0))
    if transition then
      running:set(true)
      local failsafe
      local function finish()
        if failsafe then failsafe:cancel() failsafe = nil end
        done()
      end
      transition(from, next_node, direction, finish)
      if not finished then failsafe = morf.time.timer(1500, finish, false) end
    else
      -- The new page in from its side, the old out the other way.
      running:set(true)
      local width = W or 400
      local ms = 260
      next_node.translate_x = direction * width
      morf.animation.play { { parallel = {
        { node = next_node, property = "translate_x", to = 0, duration = ms, easing = "out_cubic" },
        { node = from, property = "translate_x", to = -direction * width * 0.3, duration = ms, easing = "out_cubic" },
      } }, on_finished = function()
        if from ~= shown then from.visible = false from.translate_x = 0 end
        done()
      end }
    end
  end
  local given = spec.on_current_changed
  full.on_current_changed = function(name, direction)
    show(name, direction or 1)
    if given then given(name, direction) end
  end
  local props = { width = W, height = H, focus_policy = spec.focus_policy or "none" }
  for _, k in ipairs { "id", "x", "y", "anchors", "visible", "z" } do props[k] = spec[k] end
  -- The key as the archetype reads it; one it does not use goes on to
  -- what is around.
  local function key(name, modifiers)
    return function() return t ~= nil and ctl.send("key", name, modifiers or "", "", 0).handled end
  end
  local escape = key("Escape")
  props.shortcuts = {
    ["alt+Left"] = key("Left", "alt"),
    ["alt+Right"] = key("Right", "alt"),
    ["back"] = key("XF86Back"),
    ["forward"] = key("XF86Forward"),
    ["Escape"] = function() return get(spec.pop_on_escape) ~= false and escape() end,
    ["ctrl+Tab"] = key("Tab", "ctrl"),
    ["ctrl+shift+Tab"] = key("Tab", "ctrl+shift"),
  }
  root, t, ctl = control.make("Navigation", widget, full, { children = { area }, props = props,
    builders = { transition = true } })
  show(t.current, 1)
  -- Without a size, the largest page built or the one shown.
  local settings_rev, settings_revs = morf.signal("kit.navigation.settings." .. tostring(area), 0), 0
  local function homogeneous(which)
    local v = get(spec[which])
    if v == nil then v = get(spec.homogeneous) end
    return v ~= false
  end
  local function extent(axis, which)
    return function()
      settings_rev:get()
      local shown_name, most, both = active:get(), 0, homogeneous(which)
      for name, layer in pairs(built) do
        if both or name == shown_name then most = math.max(most, layer[axis] or 0) end
      end
      return most
    end
  end
  if W == nil then area.width = extent("layout_width", "hhomogeneous") end
  if H == nil then area.height = extent("layout_height", "vhomogeneous") end
  if full.mode == "stack" and spec.swipe_back ~= false then
    local under, over
    local function width() return W or root.layout_width or 400 end
    local function side() return root.effective_direction == "rtl" and -1 or 1 end
    local tracker
    tracker = require("lib.kit.swipe").track(root, {
      snap_points = { 0, 1 }, progress = 1, distance = width,
      enabled = function() return t.can_pop end,
      mirrored = function() return root.effective_direction == "rtl" end,
      on_begin_swipe = function()
        over, under = shown, page(t.previous)
        if under then under.visible = true end
      end,
      on_update_swipe = function(p)
        if over then over.translate_x = side() * (1 - p) * width() end
        if under then under.translate_x = -side() * 0.3 * width() * p end
        paged(over, under, -1, 1 - p)
      end,
      on_end_swipe = function(velocity, to, duration)
        paged(over, under, -1, 1 - to, gesture.release(0, 1, velocity or 0))
        local tracks = {}
        if over then
          tracks[#tracks + 1] = { node = over, property = "translate_x", to = side() * (1 - to) * width(),
            duration = duration, easing = "out_cubic" }
        end
        if under then
          tracks[#tracks + 1] = { node = under, property = "translate_x", to = -side() * 0.3 * width() * to,
            duration = duration, easing = "out_cubic" }
        end
        local leaving, staying = over, under
        local function settle()
          tracker.configure("progress", 1)
          if to == 0 then
            swiped = true
            ctl.send("back")
            swiped = false
            if leaving then leaving.visible = false leaving.translate_x = 0 end
          elseif staying then
            staying.visible = false
            staying.translate_x = 0
          end
        end
        if #tracks == 0 then return settle() end
        morf.animation.play { { parallel = tracks }, on_finished = settle }
      end,
    })
  end
  local handle = { node = root, t = t }
  local pages_rev = morf.signal("kit.navigation.pages." .. tostring(area), 0)
  local page_changes = 0
  local function pages_changed() page_changes = page_changes + 1 pages_rev:set(page_changes) end
  -- A page's field set again: the stack's own record of it told, and
  -- what reads its pages shown again.
  local function apply(name, field, v)
    local i = info[name]
    if not i then return end
    if field and field ~= "name" and field ~= "tag" then
      if getmetatable(i) == PAGE then rawset(i, field, v) else i[field] = v end
    end
    if records[name] then
      records[name] = { title = get(i.title) or name, can_pop = i.can_pop ~= false, visible = get(i.visible) ~= false }
      ctl.configure("records", records)
    end
    pages_changed()
  end
  for name, i in pairs(info) do
    if getmetatable(i) == PAGE then rawset(i, "_changed", function() apply(name) end) end
  end
  local function record(name)
    pages_rev:get()
    if not name or name == "" or not builders[name] then return nil end
    local i = info[name]
    return setmetatable({ tag = name, name = name, title = get(i.title) or name, can_pop = i.can_pop ~= false,
      icon_name = get(i.icon_name), badge_number = get(i.badge_number), needs_attention = get(i.needs_attention),
      visible = get(i.visible) ~= false, use_underline = i.use_underline == true,
      starts_section = get(i.starts_section) == true, section_title = get(i.section_title),
      child = built[name] or builders[name], _apply = apply }, RECORD)
  end
  local function tag_of(page) return type(page) == "table" and page.tag or page end
  function handle.push(name) ctl.send("push", tag_of(name)) end
  handle.push_by_tag = handle.push
  function handle.pop() ctl.send("pop") end
  function handle.back() return ctl.send("back").handled end
  function handle.pop_to_tag(name) ctl.send("pop_to", tag_of(name)) end
  handle.pop_to_page = handle.pop_to_tag
  function handle.replace(pages)
    local tags = {}
    for i, page in ipairs(pages) do tags[i] = tag_of(page) end
    ctl.send("replace", tags)
  end
  handle.replace_with_tags = handle.replace
  function handle.find_page(name) return record(name) end
  function handle.visible_page() return record(t.current) end
  function handle.previous_page() return record(t.previous) end
  function handle.navigation_stack()
    local out = {}
    for name in tostring(t.stack or ""):gmatch("[^,]+") do out[#out + 1] = record(name) end
    return out
  end
  function handle.pages()
    pages_rev:get()
    local out = {}
    for _, name in ipairs(full.pages) do out[#out + 1] = record(name) end
    return out
  end
  function handle.go(name) ctl.send("go", tag_of(name)) end
  --- Adds a page after the stack was made: `child` a builder, a node or a
  --- `navigation.page`, under `name` (the page's tag by default).
  function handle.add(child, name, title, icon_name)
    local p = getmetatable(child) == PAGE and child or M.page { child = child, title = title, icon_name = icon_name }
    name = name or p.tag or p.name or ("page" .. (#full.pages + 1))
    builders[name], info[name] = p.child, p
    rawset(p, "_changed", function() apply(name) end)
    records[name] = { title = get(p.title) or name, can_pop = p.can_pop ~= false, visible = get(p.visible) ~= false }
    local known = false
    for _, n in ipairs(full.pages) do if n == name then known = true end end
    if not known then full.pages[#full.pages + 1] = name end
    ctl.configure("records", records)
    ctl.configure("pages", full.pages)
    pages_changed()
    return record(name)
  end
  function handle.add_named(child, name) return handle.add(child, name) end
  function handle.add_titled(child, name, title) return handle.add(child, name, title) end
  function handle.add_titled_with_icon(child, name, title, icon_name) return handle.add(child, name, title, icon_name) end
  --- Takes a page out; the one shown gives way to the first left.
  function handle.remove(name)
    name = tag_of(name)
    if not builders[name] then return false end
    for i, n in ipairs(full.pages) do if n == name then table.remove(full.pages, i) break end end
    if t.current == name and full.pages[1] and full.mode ~= "stack" then ctl.send("go", full.pages[1]) end
    builders[name], info[name], records[name] = nil, nil, nil
    if built[name] then
      if shown == built[name] then shown, shown_name = nil, nil end
      ui.destroy(built[name], true)
      built[name] = nil
    end
    ctl.configure("records", records)
    ctl.configure("pages", full.pages)
    pages_changed()
    return true
  end
  function handle.get_child_by_name(name) return builders[name] and page(name) or nil end
  handle.get_page = handle.find_page
  function handle.visible_page_tag() return t.current end
  function handle.visible_child() return built[t.current] end
  handle.visible_child_name = handle.visible_page_tag
  function handle.transition_running() return running:get() end
  for _, k in ipairs { "navigation_stack", "previous_page", "visible_page", "visible_page_tag", "pages",
    "transition_running", "visible_child", "visible_child_name" } do
    handle["get_" .. k] = handle[k]
  end
  -- Adw's settings, read and set again: each read where it is used.
  for _, k in ipairs { "animate_transitions", "enable_transitions", "pop_on_escape", "hhomogeneous", "vhomogeneous",
    "transition_duration" } do
    handle["get_" .. k] = function()
      if k == "hhomogeneous" or k == "vhomogeneous" then return homogeneous(k) end
      local v = get(spec[k])
      if v == nil and k ~= "transition_duration" then return true end
      return v
    end
    handle["set_" .. k] = function(v)
      spec[k] = v
      if k == "transition_duration" then full[k] = v end
      settings_revs = settings_revs + 1
      settings_rev:set(settings_revs)
    end
  end
  handle.set_visible_child_name = handle.go
  function handle.set_visible_child(node)
    for name, b in pairs(builders) do
      if b == node or built[name] == node then handle.go(name) return end
    end
  end
  function handle.next() ctl.send("next") end
  function handle.previous() ctl.send("previous") end
  return root, handle
end


--- AdwCarousel (lib.kit.archetypes.carousel).
function M.carousel(spec) return require("lib.kit.archetypes.carousel").make(spec) end

--- AdwTabView (lib.kit.archetypes.tabs).
function M.tab_view(spec) return require("lib.kit.archetypes.tabs").tab_view(spec) end

return M
