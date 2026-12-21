-- Selections (the Selection archetype): toggle groups, view switchers,
-- carousel indicators, and the grids and lists composites choose in (a
-- calendar's days, a colour chooser's swatches, an emoji chooser's grid, a
-- sidebar's rows). The archetype keeps the current item and the selected
-- set and answers the keys; this lays out an item per entry of
-- `spec.items` with the skin's `item` delegate and keeps the current
-- item's box in the live state, so a skin's `indicator` can travel to it.
--
--     selection.make("toggle_group", {
--       items = { "Overview", "Media", "Weather" },     -- or a function
--       current = function() return tab:get() end,
--       on_current_changed = function(i) tab:set(i) end,
--       orientation = "horizontal",                     -- vertical, grid
--       columns = 4, gap = 0, item_width = 80, item_height = 36,
--     })
--
-- A skin's `item(index, value, s)` builds one entry; `s` reads its state:
-- `s.current()`, `s.selected()`, `s.hovered()`, `s.down()`, `s.area`
-- (the entry's MouseArea) and `s.state` (the selection's live state). After the node it may return `moved(index)`,
-- called with the entry's new index when a reorder drag moves the entry
-- in place. A skin may also give `place(index, value)`, the
-- entry area's own properties (`x`, `width`, `layout`, ...), and
-- `container()`, the node the entries go in (a Row, a Column or a Grid by
-- `orientation` otherwise). An entry given as a table may carry its own
-- `width` and `height`. `spec.item_id(index, value)` names each
-- entry's area; `spec.delegate(index, value, s)`, when given, draws the
-- entries instead of the skin (a layout's own swatches); and
-- `spec.press_activates` makes one tap activate an entry, not only
-- choose it. An entry is chosen by a completed click or tap: a press only
-- shows it down, and a press that becomes a drag or a pan chooses
-- nothing. A reorderable entry dragged past a neighbour is chosen as it
-- moves; `spec.on_item_dragged(index, surface_x, surface_y, delta_x,
-- delta_y, local_x, local_y)` hears each step of the drag. A second press
-- on the entry a drag holds (another finger, a touch while the mouse
-- drags) is no part of that drag and chooses nothing. A table entry's
-- `accessible_role` overrides the role its area takes (a padding cell's
-- "generic"). The live state adds `current_x`,
-- `current_y`, `current_width`, `current_height`: the current entry's box
-- within the control; and `hover` (the index of the entry under the
-- pointer, 0 for none) with `hover_x`, `hover_y`, `hover_width`,
-- `hover_height`, its box, for a skin that draws one hover for them all.
--
-- A toggle group (AdwToggleGroup) takes `toggles` (records from
-- `widgets.toggle { name, label, icon_name, tooltip, enabled }`), chosen by
-- `active` (an index) or `active_name`, told with
-- `on_active_changed(index, name)`. As AdwToggleGroup, each toggle is as
-- wide as what it shows unless `homogeneous = true` or an `item_width`
-- says otherwise; `can_shrink = false` keeps labels whole. A
-- disabled toggle cannot be chosen; a toggle's tooltip shows on hover.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local feedback = require("lib.kit.feedback")
-- Entries too small to wear the skin's feedback.
local BARE = { carousel_indicator_dots = true, carousel_indicator_lines = true }

local M = {}

M.view_switcher_policies = { "narrow", "wide" }
M.inline_display_modes = { "labels", "icons", "both" }

-- What each widget sets unless its spec says otherwise. (Entry sizes are a
-- fallback for a configuration that names none.)
local DEFAULTS = {
  toggle_group = { orientation = "horizontal", item_width = 80, item_height = 34 },
  view_switcher = { orientation = "horizontal", item_width = 96, item_height = 52 },
  inline_view_switcher = { orientation = "horizontal", item_width = 96, item_height = 34 },
  view_switcher_bar = { orientation = "horizontal", item_width = 96, item_height = 52 },
  view_switcher_sidebar = { orientation = "vertical", item_width = 220, item_height = 40 },
  stack_switcher = { orientation = "horizontal", item_width = 96, item_height = 34 },
  carousel_indicator_dots = { orientation = "horizontal", item_width = 16, item_height = 16 },
  carousel_indicator_lines = { orientation = "horizontal", item_width = 24, item_height = 12 },
  sidebar_list = { orientation = "vertical", item_width = 220, item_height = 40 },
  day_grid = { orientation = "grid", columns = 7, item_width = 40, item_height = 36 },
  swatch_grid = { orientation = "grid", item_width = 32, item_height = 32 },
  emoji_grid = { orientation = "grid", item_width = 40, item_height = 40 },
}

local function label_of(item)
  if type(item) == "table" then return tostring(item.label or item.name or item.text or item.caption or item.title or "") end
  return tostring(item)
end

--- A view switcher's entries from a view stack's handle (`spec.stack`):
--- its visible pages, the shown one current, a choice showing it.
local function follow_stack(full)
  local given = full.on_current_changed
  -- The stack it follows, swapped by `set_stack`; with none, the entries given.
  local held = (function()
    local kept, rev, n = full.stack or false, morf.signal("kit.selection.stack." .. tostring(full), 0), 0
    return { get = function() rev:get() return kept end, set = function(_, v) kept = v n = n + 1 rev:set(n) end }
  end)()
  local own_items, own_current = full.items, full.current
  full.stack = nil
  full.stack_api = { get_stack = function() return held:get() or nil end, set_stack = function(s) held:set(s or false) end }
  local stack = setmetatable({}, { __index = function(_, k) return held:get()[k] end })
  local function shown()
    local out = {}
    local s = held:get()
    if not s then return out end
    for _, page in ipairs(s.pages()) do if page.visible then out[#out + 1] = page end end
    return out
  end
  full.items = function()
    local out = {}
    if not held:get() then
      if type(own_items) == "function" then return own_items() end
      return own_items or out
    end
    for i, page in ipairs(shown()) do
      local function live(field) return function() local p = stack.find_page(page.name) return p and p[field] end end
      out[i] = { name = page.name, label = page.title, icon = page.icon_name,
        badge = live("badge_number"), needs_attention = live("needs_attention") }
    end
    return out
  end
  full.current = function()
    local s = held:get()
    if not s then
      if type(own_current) == "function" then return own_current() end
      return own_current or 1
    end
    for i, page in ipairs(shown()) do if page.name == s.t.current then return i end end
    return 1
  end
  full.on_current_changed = function(i)
    local page = held:get() and shown()[i]
    if page and page.name ~= stack.t.current then stack.go(page.name) end
    if given then given(i) end
  end
end

--- A carousel indicator's dots from a carousel's handle (`spec.carousel`):
--- one per page, the current one lit, the position followed, a press
--- scrolling to its page.
local function follow_carousel(full)
  local held = (function()
    local kept, rev, n = full.carousel or false, morf.signal("kit.selection.carousel." .. tostring(full), 0), 0
    return { get = function() rev:get() return kept end, set = function(_, v) kept = v n = n + 1 rev:set(n) end }
  end)()
  full.carousel = nil
  full.carousel_api = { get_carousel = function() return held:get() or nil end,
    set_carousel = function(c) held:set(c or false) end }
  local given = full.on_current_changed
  full.items = function()
    local c, out = held:get(), {}
    for i = 1, (c and c.n_pages() or 0) do out[i] = { label = "Page " .. i } end
    return out
  end
  full.current = function() local c = held:get() return c and c.current() or 0 end
  full.position = function() local c = held:get() return c and c.position() or 0 end
  full.on_current_changed = function(i)
    local c = held:get()
    if c and i ~= c.current() then c.scroll_to(i, true) end
    if given then given(i) end
  end
end

--- AdwToggleGroup's names: `toggles` (records with `name`), `active` (an
--- index) or `active_name` (values or bindings), `on_active_changed(index,
--- name)`.
local function toggle_names(full)
  if full.toggles then full.items, full.toggles = full.toggles, nil end
  -- Toggles given as a list are kept in a signal, so they can come and go.
  local store
  if full.items == nil or type(full.items) == "table" then
    -- The list stays in Lua (toggles carry functions); a count says it changed.
    local kept, rev, n = full.items or {}, morf.signal("kit.selection.toggles." .. tostring(full), 0), 0
    store = { get = function() rev:get() return kept end, set = function(_, v) kept = v n = n + 1 rev:set(n) end }
    full.items = function() return store:get() end
  end
  local api = {}
  full.toggle_api = api
  local function list()
    local v = full.items
    if type(v) == "function" then v = v() end
    return v or {}
  end
  local function name_at(i) local item = list()[i] return type(item) == "table" and item.name or nil end
  if full.current == nil and full.active_name ~= nil then
    local given = full.active_name
    full.current = function()
      local name = given
      if type(given) == "function" then name = given() end
      if name == nil or name == "" then return 0 end
      for i in ipairs(list()) do if name_at(i) == name then return i end end
      return 0
    end
  elseif full.current == nil and full.active ~= nil then
    full.current = full.active
  end
  full.active, full.active_name = nil, nil
  -- Each toggle knows its group: where it is, and how to be drawn again.
  local function attach(toggle)
    if type(toggle) ~= "table" then return end
    toggle.index_of = function(t) for i, v in ipairs(list()) do if v == t then return i end end return 0 end
    toggle.group_changed = function()
      if not store then return end
      local fresh = {}
      for i, v in ipairs(list()) do fresh[i] = v end
      store:set(fresh)
    end
  end
  for _, toggle in ipairs(list()) do attach(toggle) end
  function api.n_toggles() return #list() end
  api.get_n_toggles = api.n_toggles
  function api.get_toggle(i) return list()[i] end
  function api.get_toggle_by_name(name) for i in ipairs(list()) do if name_at(i) == name then return list()[i] end end end
  function api.get_toggles() return list() end
  local function put(fresh) assert(store, "toggle_group: toggles given as a binding change with it") store:set(fresh) end
  function api.add(toggle)
    attach(toggle)
    local fresh = {}
    for i, v in ipairs(list()) do fresh[i] = v end
    fresh[#fresh + 1] = toggle
    put(fresh)
  end
  function api.remove(toggle)
    local fresh = {}
    for _, v in ipairs(list()) do if v ~= toggle then fresh[#fresh + 1] = v end end
    put(fresh)
  end
  function api.remove_all() put({}) end
  local changed, told = full.on_current_changed, full.on_active_changed
  full.on_active_changed = nil
  if told then
    full.on_current_changed = function(i)
      told(i, name_at(i))
      if changed then changed(i) end
    end
  end
end

--- An AdwToggle for a toggle group: `name`, `label`, `icon_name`,
--- `tooltip`, `enabled`, `description` (what a screen reader adds),
--- `use_underline` and `child` (a node in place of the icon and label).
--- Each has a `get_` and a `set_`; a set draws the group again.
function M.toggle(spec)
  local out = {}
  for k, v in pairs(spec or {}) do out[k] = v end
  out.icon = out.icon or out.icon_name
  out.label = out.label or ""
  local function shown(label)
    if out.use_underline and type(label) == "string" then return (label:gsub("_(.)", "%1")) end
    return label
  end
  out.raw_label = out.label
  out.label = shown(out.label)
  for _, field in ipairs { "label", "icon_name", "tooltip", "enabled", "name", "description", "use_underline", "child" } do
    out["get_" .. field] = function()
      if field == "icon_name" then return out.icon end
      if field == "label" then return out.raw_label end
      return out[field]
    end
    out["set_" .. field] = function(v)
      if field == "icon_name" then out.icon = v
      elseif field == "label" then out.raw_label = v
      else out[field] = v end
      out.label = shown(out.raw_label)
      if out.group_changed then out.group_changed() end
    end
  end
  function out.get_index() return out.index_of and out.index_of(out) or 0 end
  return out
end

function M.make(widget, spec)
  local full = {}
  for k, v in pairs(DEFAULTS[widget] or {}) do full[k] = v end
  for k, v in pairs(spec or {}) do full[k] = v end
  if full.stack ~= nil or (widget:match("view_switcher") and widget ~= "view_switcher_sidebar") then follow_stack(full) end
  if full.carousel ~= nil or widget:match("^carousel_indicator") and full.items == nil then follow_carousel(full) end
  local stack_api, carousel_api = full.stack_api, full.carousel_api
  full.stack_api, full.carousel_api = nil, nil
  -- The widget's libadwaita properties, each with a getter and a setter.
  local settable_api = {}
  local SETTABLE = { toggle_group = { "homogeneous", "can_shrink" },
    inline_view_switcher = { "homogeneous", "can_shrink", "display_mode" },
    view_switcher = { "policy" }, view_switcher_bar = { "reveal" } }
  local toggle_api
  if widget == "toggle_group" then
    toggle_names(full)
    toggle_api, full.toggle_api = full.toggle_api, nil
    if spec and spec.homogeneous == nil then full.homogeneous = spec.item_width ~= nil end
  end
  if widget == "view_switcher_bar" and full.reveal == nil then full.reveal = true end
  if SETTABLE[widget] then full = require("lib.kit.props").settable(full, SETTABLE[widget], settable_api) end
  local reveal = full.reveal
  full.reveal = nil
  spec = full
  local function items()
    local v = spec.items
    if type(v) == "function" then v = v() end
    return v or {}
  end
  full.widget = widget
  full.count = function() return #items() end
  full.labels = function()
    local out = {}
    for i, item in ipairs(items()) do out[i] = label_of(item) end
    return out
  end
  local orientation = spec.orientation or "horizontal"
  local function default_container()
    if orientation == "vertical" then return ui.Column { gap = spec.gap or 0 } end
    if orientation == "grid" then return ui.Grid { columns = spec.columns or 4, gap = spec.gap or 0 } end
    return ui.Row { gap = spec.gap or 0 }
  end
  local container
  local areas, slots, idents, root = {}, {}, {}, nil
  local stash
  local live, deliver = nil, nil
  -- The entry a reorder drag holds, the presses on it, and whether a rebuild
  -- waits for their release.
  local holding, held, waiting, builders_of = nil, 0, false, nil
  -- The presses on the held entry after the one holding it, by who made
  -- them, and the touch contact a touch handler last named, with where.
  local strays, contact = {}, nil
  local function touched(id, sx, sy) contact = { id = id, x = sx, y = sy } end
  -- Who made a pointer event at (sx, sy): the contact last named there, or
  -- the pointer.
  local function who(sx, sy)
    if contact and contact.x == sx and contact.y == sy then return contact.id end
    return "pointer"
  end
  local function stray(slot, sx, sy) return strays[who(sx, sy)] == slot end
  local function ident(value) return type(value) == "table" and value.key or label_of(value) end
  local rebuilt = 0
  local function build_items(builders, t, send, fresh)
    live, deliver = t, send
    -- (A toggle's own `child` outlives the entries drawn around it.)
    for _, v in ipairs(items()) do
      if type(v) == "table" and v.child then
        stash = stash or ui.Item { visible = false }
        ui.reparent(v.child, stash)
      end
    end
    for _, area in ipairs(areas) do ui.destroy(area, true) end
    areas, slots, idents, holding, held, waiting = {}, {}, {}, nil, 0, false
    -- On a theme switch the entries' container is the new skin's too.
    if fresh or not container then
      if container then ui.destroy(container, true) end
      container = builders.container and builders.container() or default_container()
      if root then ui.reparent(container, root) end
    end
    local make_item = spec.delegate or builders.item
    -- Each entry is a tab, an option, a cell to a screen reader.
    local _, item_role = control.roles("Selection", widget)
    for index, value in ipairs(items()) do
      local area
      local slot = { index = index }
      local s = {
        index = function() return slot.index end,
        current = function() return live.current == slot.index end,
        selected = function() return control.has(live.selected, slot.index) end,
        hovered = function() return area and area.hovered or false end,
        down = function() return area and area.pressed or false end,
        state = t,
      }
      -- A reorderable entry (a tab bar's tab) drags along the row (a
      -- headless Drag): past a neighbour, it asks to swap with it.
      local dragging
      if spec.reorderable then
        local axis = orientation == "vertical" and "y" or "x"
        dragging = control.headless("Drag", { mode = "reorder", axis = axis,
          extent = axis == "y" and (spec.item_height or 36) or (spec.item_width or 80),
          on_reorder = function(step)
            if live.current ~= slot.index then deliver("item_pressed", slot.index, "") end
            if spec.on_reorder then spec.on_reorder(slot.index, step) end
          end })
      end
      local own = type(value) == "table" and value or {}
      local props = { width = own.width or spec.item_width, height = own.height or spec.item_height, cursor = "pointer",
        id = spec.item_id and spec.item_id(index, value) or nil,
        on_touch_pressed = dragging and touched or nil,
        on_touch_moved = dragging and touched or nil,
        on_touch_released = dragging and touched or nil,
        on_touch_canceled = dragging and touched or nil,
        on_pressed = dragging and function(sx, sy)
          if holding == nil then holding, held, strays = slot, 0, {} end
          if holding == slot then
            held = held + 1
            if held > 1 then strays[who(sx, sy)] = slot return end
          end
          dragging.send("pressed", sx, sy)
        end or nil,
        on_clicked = function(sx, sy)
          if stray(slot, sx, sy) then return end
          deliver("item_pressed", slot.index, "")
          if spec.press_activates then deliver("item_activated", slot.index) end
        end,
        on_dragged = dragging and function(sx, sy, ...)
          if stray(slot, sx, sy) then return end
          dragging.send("dragged", sx, sy)
          if spec.on_item_dragged then spec.on_item_dragged(slot.index, sx, sy, ...) end
        end or nil,
        drag_axis = dragging and (orientation == "vertical" and "y" or "x") or nil,
        on_released = dragging and function(sx, sy)
          if not stray(slot, sx, sy) then dragging.send("released", 0, 0) end
          if holding ~= slot then return end
          held = held - 1
          if held > 0 then return end
          holding = nil
          if waiting then build_items(builders_of(), live, deliver) end
        end or nil,
        on_double_clicked = function(sx, sy)
          if not stray(slot, sx, sy) then deliver("item_activated", slot.index) end
        end,
        accessible_role = (type(value) == "table" and value.accessible_role) or item_role or "list_box_option",
        accessible_name = label_of(value),
        accessible_description = type(value) == "table" and value.description or nil,
        accessible = function() return { selected = s.current() or s.selected() } end,
        -- A screen reader's press is the pointer's.
        on_accessible_action = function(action)
          if action ~= "click" and action ~= "focus" then return false end
          if root then morf.focus.set(root, true) end
          deliver("item_pressed", slot.index, "")
          if action == "click" then deliver("item_activated", slot.index) end
          return true
        end,
      }
      for k, v in pairs(builders.place and builders.place(index, value) or {}) do props[k] = v end
      if type(value) == "table" and value.enabled == false then props.enabled = false end
      local pointer = not BARE[widget] and feedback.track(props) or nil
      area = ui.MouseArea(props)
      s.area = area
      if pointer then feedback.attach(area, pointer) end
      if type(value) == "table" and value.tooltip then require("lib.kit.archetypes.popup").tooltip(area, value.tooltip) end
      local look, moved = nil, nil
      if make_item then look, moved = make_item(index, value, s) end
      if look then ui.reparent(look, area) end
      if type(moved) == "function" then slot.moved = moved end
      areas[index], slots[index], idents[index] = area, slot, ident(value)
      ui.reparent(area, container)
    end
    rebuilt = rebuilt + 1
    t.built = rebuilt
  end
  local state = { current_x = 0, current_y = 0, current_width = 0, current_height = 0, following = false,
    hover = 0, hover_x = 0, hover_y = 0, hover_width = 0, hover_height = 0, built = 0 }
  local node, t, ctl = control.make("Selection", widget, full, {
    builders = { item = true, place = true, container = true },
    state = state,
    on_rebuild = function(builders, t, send) build_items(builders, t, send, true) end,
  })
  root, builders_of = node, ctl.builders
  ui.reparent(container, root)
  -- AdwViewSwitcherBar's `reveal`: shown unless explicitly false.
  if reveal ~= nil then
    node.visible = function()
      local v = reveal
      if type(v) == "function" then v = v() end
      return v ~= false
    end
  end
  -- Mid-drag, a reorder moves and renames the entries' areas rather than
  -- making them again: the one under the press has to outlive it. Made again
  -- on release.
  local function moved_in_place(list)
    if #list ~= #areas then return false end
    local free, order = {}, {}
    for i, id in ipairs(idents) do free[id] = free[id] or {} table.insert(free[id], i) end
    for i, value in ipairs(list) do
      local left = free[ident(value)]
      if not left or #left == 0 then return false end
      order[i] = table.remove(left, 1)
    end
    local a, s, d = {}, {}, {}
    for i, from in ipairs(order) do
      a[i], s[i], d[i] = areas[from], slots[from], idents[from]
      s[i].index = i
      local id = spec.item_id and spec.item_id(i, list[i])
      if id then a[i].id = id end
      if s[i].moved then s[i].moved(i) end
      ui.reparent(a[i], container)
    end
    areas, slots, idents, waiting = a, s, d, true
    rebuilt = rebuilt + 1
    live.built = rebuilt
    return true
  end
  -- A new list of entries: new delegates.
  local seen
  morf.effect("kit.selection.items." .. ctl.id, function()
    local list = items()
    local key = #list .. ":" .. table.concat(full.labels(), "\0")
    if seen ~= nil and key ~= seen and not (holding and moved_in_place(list)) then
      build_items(ctl.builders(), t, ctl.send)
    end
    seen = key
  end, { owner = root })
  -- The current entry's box, for the indicator; with `spec.position` (a
  -- carousel's, 0 the first entry) the box between two entries it is
  -- between, followed as it moves.
  morf.effect("kit.selection.current." .. ctl.id, function()
    local _ = t.built
    local p = spec.position and spec.position()
    local i, f = t.current, 0
    if p then i, f = math.floor(p) + 1, p - math.floor(p) end
    local a = areas[i]
    if not a then return end
    local b = areas[i + 1] or a
    local function at(field) return (a[field] or 0) + ((b[field] or 0) - (a[field] or 0)) * f end
    t.current_x = at("layout_x") - (root.layout_x or 0)
    t.current_y = at("layout_y") - (root.layout_y or 0)
    t.current_width = at("layout_width")
    t.current_height = at("layout_height")
    t.following = p ~= nil
  end, { owner = root })
  -- The entry under the pointer, and its box.
  morf.effect("kit.selection.hover." .. ctl.id, function()
    local _ = t.built
    local found = 0
    for i, a in ipairs(areas) do if a.hovered then found = i break end end
    local a = areas[found]
    if a then
      t.hover_x, t.hover_y = (a.layout_x or 0) - (root.layout_x or 0), (a.layout_y or 0) - (root.layout_y or 0)
      t.hover_width, t.hover_height = a.layout_width or 0, a.layout_height or 0
    end
    t.hover = found
  end, { owner = root })
  for _, api in ipairs { stack_api or {}, carousel_api or {}, settable_api } do for k, f in pairs(api) do ctl[k] = f end end
  if toggle_api then
    for k, f in pairs(toggle_api) do ctl[k] = f end
    function ctl.get_active() return t.current end
    function ctl.set_active(i) ctl.send("item_pressed", i, "") end
    function ctl.get_active_name() local item = items()[t.current] return type(item) == "table" and item.name or nil end
    function ctl.set_active_name(name)
      for i, item in ipairs(items()) do if type(item) == "table" and item.name == name then ctl.send("item_pressed", i, "") end end
    end
  end
  return node, t, ctl
end

return M
