-- Adaptive layout by libadwaita's names: AdwBreakpoint on any container or
-- window, AdwBreakpointBin, AdwClamp with its layout and scrollable form,
-- AdwWrapBox with its layout, and AdwMultiLayoutView with AdwLayout and
-- AdwLayoutSlot. morf-kit's breakpoint.rs parses and matches the
-- conditions; its flow.rs sizes the clamp and the wrap box.
--
--     local adaptive = require("lib.kit.archetypes.adaptive")
--     local node, bin = adaptive.breakpoint_bin {
--       width = 600, height = 400, child = page,
--       breakpoints = {
--         { condition = "max-width: 500sp", set = { { sidebar, "visible", false } },
--           on_apply = function() end, on_unapply = function() end },
--       },
--     }
--     bin.current()                         -- the breakpoint that applies, or nil
--     adaptive.breakpoints(owner, { size = function() return w, h end, breakpoints = { ... } })
--
--     adaptive.clamp { maximum_size = 600, tightening_threshold = 400, unit = "sp", child = form }
--     adaptive.clamp_scrollable { width = 400, height = 300, maximum_size = 600, child = form }
--     adaptive.wrap_box { child_spacing = 6, line_spacing = 6, justify = "fill", a, b, c }
--     adaptive.multi_layout_view {
--       layouts = {
--         adaptive.layout("wide", function(slot) return ui.Row { slot("list"), slot("detail") } end),
--         adaptive.layout("narrow", function(slot) return ui.Column { slot("list"), slot("detail") } end),
--       },
--       children = { list = list, detail = detail }, layout_name = "wide",
--       breakpoints = { { condition = "max-width: 500px", layout_name = "narrow" } },
--     }
--
-- A setter is `{ target, property, value }`: applied, the value is assigned
-- (a function is a binding), and unapplied, the value read before goes
-- back. The last breakpoint whose condition matches applies; none applies
-- before the container has a size.
local ui = require("morf.ui")
local native = require("morf.kit.native")
local control = require("lib.kit.control")

local M = {}

local function get(v) if type(v) == "function" then return v() end return v end

M.length_units = { "px", "pt", "sp" }
M.justify_modes = { "none", "fill", "spread" }
M.pack_directions = { "start_to_end", "end_to_start" }
M.wrap_policies = { "minimum", "natural" }
M.condition_length_types = { "min-width", "max-width", "min-height", "max-height" }
M.condition_ratio_types = { "min-aspect-ratio", "max-aspect-ratio" }

--- AdwLengthUnit's conversions.
function M.to_px(value, unit, text_scale) return native.length_to_px(value, unit or "px", text_scale or 1) end
function M.from_px(px, unit, text_scale) return native.length_from_px(px, unit or "px", text_scale or 1) end

--- AdwBreakpointCondition: `source` checked and written back as Adw would.
function M.condition(source) return native.breakpoint_condition(source) end
M.condition_parse = M.condition
--- A condition as text (`adw_breakpoint_condition_to_string`).
function M.condition_to_string(c) return M.condition(c) end
--- `adw_breakpoint_condition_new_length`: `"max-width"`, 500, `"sp"`.
function M.condition_length(kind, value, unit) return M.condition(("%s: %s%s"):format(kind, value, unit or "px")) end
--- `adw_breakpoint_condition_new_ratio`: `"min-aspect-ratio"`, 4, 3.
function M.condition_ratio(kind, width, height) return M.condition(("%s: %d/%d"):format(kind, width, height or 1)) end
local function grouped(c) c = M.condition(c) return c:find(" or ", 1, true) and ("(" .. c .. ")") or c end
--- `adw_breakpoint_condition_new_and` and `_or`: both, or either.
function M.condition_and(a, b) return M.condition(grouped(a) .. " and " .. grouped(b)) end
function M.condition_or(a, b) return M.condition(M.condition(a) .. " or " .. M.condition(b)) end
--- A condition is its text: a copy is the same text, and nothing is freed.
function M.condition_copy(c) return M.condition(c) end
function M.condition_free() end

--- AdwBreakpoint: `condition` (a condition's text) and its setters, given
--- or added with `add_setter(target, property, value)` and
--- `add_setters(list)`; `on_apply` and `on_unapply` hear it.
function M.breakpoint(spec)
  if type(spec) == "string" then spec = { condition = spec } end
  local b = { condition = spec.condition, set = spec.set or {}, on_apply = spec.on_apply, on_unapply = spec.on_unapply }
  function b.add_setter(target, property, value) b.set[#b.set + 1] = { target, property, value } end
  function b.add_setters(list, ...)
    -- (Also the C form: objects, names and values as three lists.)
    local names, values = ...
    if names then
      for i, target in ipairs(list) do b.add_setter(target, names[i], values[i]) end
      return
    end
    for _, s in ipairs(list) do b.add_setter(s[1], s[2], s[3]) end
  end
  b.add_settersv, b.add_setters_valist = b.add_setters, b.add_setters
  function b.get_condition() return b.condition end
  function b.set_condition(c) b.condition = c if b.changed then b.changed() end end
  return b
end

--- Breakpoints on `owner`, a node, matched against `spec.size()`
--- (width, height). Returns `{ t, current }`.
function M.breakpoints(owner, spec)
  local list = spec.breakpoints or {}
  local conditions = {}
  for i, b in ipairs(list) do conditions[i] = b.condition end
  local saved, applied = {}, nil
  local function apply(i)
    local b = list[i]
    if not b then return end
    if applied then
      for k = #saved, 1, -1 do saved[k][1][saved[k][2]] = saved[k][3] end
    end
    applied = b
    saved = {}
    for k, s in ipairs(b.set or {}) do
      saved[k] = { s[1], s[2], s[1][s[2]] }
      s[1][s[2]] = s[3]
    end
    if b.on_apply then b.on_apply() end
    if spec.on_apply then spec.on_apply(i, b) end
  end
  local function unapply(i)
    local b = applied
    if not b then return end
    applied = nil
    for k = #saved, 1, -1 do saved[k][1][saved[k][2]] = saved[k][3] end
    saved = {}
    if b.on_unapply then b.on_unapply() end
    if spec.on_unapply then spec.on_unapply(i, b) end
  end
  local h = control.headless("Breakpoint", { owner = owner, conditions = conditions,
    text_scale = spec.text_scale, on_apply = apply, on_unapply = unapply })
  local function resize()
    local w, height = spec.size()
    if w and w > 0 then h.send("resize", w, height or 0) end
  end
  morf.effect("kit.breakpoints." .. tostring(h), resize, { owner = owner })
  local handle = { t = h.t }
  function handle.current() local _ = h.t.current return applied end
  handle.current_breakpoint = handle.current
  handle.get_current_breakpoint = handle.current
  -- Breakpoints added or taken away after: matched again at once.
  local function again()
    unapply()
    local now = {}
    for i, b in ipairs(list) do now[i] = b.condition b.changed = again end
    h.configure("conditions", now)
    local w, height = spec.size()
    if w and w > 0 then h.send("resize", w + 1, height or 0) h.send("resize", w, height or 0) end
  end
  for _, b in ipairs(list) do b.changed = again end
  function handle.add_breakpoint(b)
    if type(b) == "string" then b = M.breakpoint(b) end
    list[#list + 1] = b
    again()
    return b
  end
  function handle.remove_breakpoint(b)
    for i, x in ipairs(list) do if x == b then table.remove(list, i) break end end
    again()
  end
  return handle
end

local function holder(spec, extra)
  local props = extra or {}
  for _, k in ipairs { "id", "x", "y", "anchors", "visible", "z", "width", "height" } do
    if props[k] == nil then props[k] = spec[k] end
  end
  return props
end

--- AdwBreakpointBin: its child, and breakpoints matched against the bin's
--- own size. Returns the node and `{ node, t, current }`.
function M.breakpoint_bin(spec)
  spec = spec or {}
  local node = ui.Item(holder(spec, { clip = true }))
  local child = spec.child or spec.content
  if child then ui.reparent(child, node) end
  local handle = M.breakpoints(node, { breakpoints = spec.breakpoints, text_scale = spec.text_scale,
    on_apply = spec.on_apply, on_unapply = spec.on_unapply,
    size = function() return node.layout_width, node.layout_height end })
  handle.node = node
  handle.get_child = function() return child end
  --- The child in place of the one before, which is taken out.
  function handle.set_child(c)
    if child and child ~= c then require("lib.kit.props").shelve(node, child) end
    child = c
    if c then ui.reparent(c, node) end
  end
  return node, handle
end

local function limits_of(spec)
  local unit, scale = get(spec.unit) or "px", get(spec.text_scale) or 1
  return native.length_to_px(get(spec.maximum_size) or 600, unit, scale),
    native.length_to_px(get(spec.tightening_threshold) or 400, unit, scale)
end

--- The size AdwClamp gives its child out of `room`, from `spec`'s
--- `maximum_size`, `tightening_threshold`, `unit` and `text_scale`
--- (each a value or a binding).
function M.clamp_size(spec, room)
  local max, threshold = limits_of(spec)
  return native.clamp_child(max, threshold, 0, room)
end

--- AdwClampLayout: `measure` and `place` for a `ui.Layout` holding one
--- child, from `maximum_size` (600), `tightening_threshold` (400), `unit`,
--- `text_scale` (each a value or a binding) and `orientation`; a `get_`
--- and `set_` for each, and `on_changed(f)`, called after a set.
function M.clamp_layout(spec)
  spec = spec or {}
  local options = {}
  local KEYS = { "maximum_size", "tightening_threshold", "unit", "text_scale", "orientation" }
  for _, k in ipairs(KEYS) do options[k] = spec[k] end
  local function limits() return limits_of(options) end
  local function vertical() return options.orientation == "vertical" end
  local l, changed = { options = options }, {}
  function l.measure(available, children)
    local c = children[1] or { width = 0, height = 0 }
    local max, threshold = limits()
    local room = vertical() and available.height or available.width
    local along = room < math.huge and room or native.clamp_natural(max, threshold, 0, vertical() and c.height or c.width)
    if vertical() then return c.width, along end
    return along, c.height
  end
  function l.place(bounds, children)
    if not children[1] then return {} end
    local max, threshold = limits()
    if vertical() then
      local h = native.clamp_child(max, threshold, 0, bounds.height)
      return { { x = 0, y = (bounds.height - h) / 2, width = bounds.width, height = h } }
    end
    local w = native.clamp_child(max, threshold, 0, bounds.width)
    return { { x = (bounds.width - w) / 2, y = 0, width = w, height = bounds.height } }
  end
  local DEFAULTS = { maximum_size = 600, tightening_threshold = 400, unit = "px", text_scale = 1,
    orientation = "horizontal" }
  for _, k in ipairs(KEYS) do
    l["get_" .. k] = function() local v = get(options[k]) if v == nil then v = DEFAULTS[k] end return v end
    l["set_" .. k] = function(v)
      options[k] = v
      for _, f in ipairs(changed) do f() end
    end
  end
  function l.on_changed(f) changed[#changed + 1] = f end
  return l
end

--- AdwClamp: its child no wider than `maximum_size`, easing to it past the
--- `tightening_threshold`, centred. Returns the node and its handle: the
--- clamp layout's getters and setters, `get_child` and `set_child`.
function M.clamp(spec)
  spec = spec or {}
  local l = M.clamp_layout(spec)
  local child = spec.child or spec.content
  local node = ui.Layout(holder(spec, { measure = l.measure, place = l.place, child }))
  local handle = { node = node, layout = l }
  for k, f in pairs(l) do if k:match("^[gs]et_") then handle[k] = f end end
  -- A setting set again: the child placed again, so the clamp is laid out again.
  l.on_changed(function() if child then ui.reparent(child, node) end end)
  function handle.get_child() return child end
  function handle.set_child(c)
    if child and child ~= c then require("lib.kit.props").shelve(node, child) end
    child = c
    if c then ui.reparent(c, node) end
  end
  require("lib.kit.props").keep(node, handle)
  return node, handle
end

--- AdwClampScrollable: a clamp that scrolls. Returns the node and `{ node,
--- clamp }` with the clamp's getters and setters.
function M.clamp_scrollable(spec)
  spec = spec or {}
  local inner = {}
  for k, v in pairs(spec) do inner[k] = v end
  inner.id, inner.x, inner.y, inner.anchors, inner.height = nil, nil, nil, nil, nil
  local flick
  inner.width = function() return flick and flick.layout_width or get(spec.width) or 0 end
  local clamp, clamped = M.clamp(inner)
  flick = ui.Flickable(holder(spec, { clamp }))
  local handle = { node = flick, clamp = clamp }
  for k, f in pairs(clamped) do if k:match("^[gs]et_") then handle[k] = f end end
  require("lib.kit.props").keep(flick, handle)
  return flick, handle
end

--- AdwWrapLayout: `measure` and `place` for a `ui.Layout` (see flow.rs for
--- the settings), `options`, the settings they read, a `get_` and `set_`
--- for each (lengths' `_unit` too), and `on_changed(f)`, called after a set. `minimum_child_size`
--- is how far a child may shrink under the minimum policy.
function M.wrap_layout(spec)
  spec = spec or {}
  local options = {}
  local KEYS = { "child_spacing", "line_spacing", "justify", "justify_last_line", "line_homogeneous",
    "natural_line_length", "orientation", "pack_direction", "align", "wrap_reverse", "wrap_policy", "mirrored" }
  local LENGTHS = { child_spacing = true, line_spacing = true, natural_line_length = true }
  for _, k in ipairs(KEYS) do options[k] = spec[k] end
  -- Lengths in their AdwLengthUnit (`child_spacing_unit`, ...), laid out in pixels.
  local given, units = {}, {}
  local function convert(k)
    local unit = units[k]
    options[k] = (unit and unit ~= "px" and type(given[k]) == "number") and M.to_px(given[k], unit, spec.text_scale)
      or given[k]
  end
  for k in pairs(LENGTHS) do given[k], units[k] = spec[k], spec[k .. "_unit"] convert(k) end
  local function settings() return options end
  -- Who lays it out again after a setter (a wrap box gives its layout new functions).
  local listeners = {}
  local function changed() for _, f in ipairs(listeners) do f() end end
  local function sizes(children)
    local least = spec.minimum_child_size
    if not least then return children end
    local out = {}
    for i, c in ipairs(children) do
      out[i] = { width = c.width, height = c.height, min_width = math.min(least, c.width),
        min_height = math.min(least, c.height) }
    end
    return out
  end
  local l = { options = options }
  function l.on_changed(f) listeners[#listeners + 1] = f end
  for _, k in ipairs(KEYS) do
    l["get_" .. k] = function() if LENGTHS[k] then return given[k] end return options[k] end
    l["set_" .. k] = function(v)
      if LENGTHS[k] then given[k] = v convert(k) else options[k] = v end
      changed()
    end
    if LENGTHS[k] then
      l["get_" .. k .. "_unit"] = function() return units[k] or "px" end
      l["set_" .. k .. "_unit"] = function(u) units[k] = u convert(k) changed() end
    end
  end
  local function room(v) return v < math.huge and v or -1 end
  function l.measure(available, children)
    return native.wrap_measure(settings(), room(available.width), room(available.height), sizes(children))
  end
  function l.place(bounds, children)
    return native.wrap_place(settings(), bounds.width, bounds.height, sizes(children))
  end
  return l
end

--- AdwWrapBox: its children in lines that wrap. Returns the node and
--- `{ node }`.
function M.wrap_box(spec)
  spec = spec or {}
  local l = M.wrap_layout(spec)
  local props = holder(spec, { measure = l.measure, place = l.place })
  for _, child in ipairs(spec) do props[#props + 1] = child end
  local node = ui.Layout(props)
  if spec.mirrored == nil then
    -- Right to left, read outside the layout pass.
    morf.effect("kit.wrap_box.direction." .. tostring(node), function()
      l.options.mirrored = node.effective_direction == "rtl"
    end, { owner = node })
  end
  -- The children in order, changed in place: placed again in the new order.
  local kids, shelf = {}, ui.Item { visible = false }
  for _, child in ipairs(spec) do kids[#kids + 1] = child end
  local function place() for _, c in ipairs(kids) do ui.reparent(c, node) end end
  local function index_of(child) for i, c in ipairs(kids) do if c == child then return i end end end
  local function take(child) local i = index_of(child) if i then table.remove(kids, i) end end
  local handle = { node = node }
  for k, f in pairs(l) do if k:match("^[gs]et_") then handle[k] = f end end
  -- A setting set again: the children placed again, so the box is laid out again.
  l.on_changed(place)
  function handle.append(child) take(child) kids[#kids + 1] = child place() end
  function handle.prepend(child) take(child) table.insert(kids, 1, child) place() end
  --- After `sibling`, or first when it is nil.
  function handle.insert_child_after(child, sibling)
    take(child)
    table.insert(kids, sibling and ((index_of(sibling) or #kids) + 1) or 1, child)
    place()
  end
  handle.reorder_child_after = handle.insert_child_after
  function handle.remove(child) take(child) ui.reparent(child, shelf) end
  function handle.remove_all() for i = #kids, 1, -1 do ui.reparent(kids[i], shelf) kids[i] = nil end end
  function handle.children() return kids end
  return node, handle
end

--- AdwLayout: a named arrangement, built with `slot(id, props)`.
function M.layout(name, build)
  local l = { name = name, build = build }
  function l.get_name() return l.name end
  function l.set_name(n) l.name = n end
  --- What the layout is made of: its build, called with the slot maker.
  function l.get_content() return l.build end
  return l
end

--- AdwLayoutSlot: where a layout puts the child `id`; sized as `props`
--- say, else as the child is (`fill = true` stretches the child over it).
--- The info's `get_slot_id()` names the child.
function M.layout_slot(id, props)
  props = props or {}
  local item = {}
  for k, v in pairs(props) do if k ~= "fill" then item[k] = v end end
  local slot = ui.Item(item)
  return slot, { id = id, fill = props.fill == true, sized = props.width ~= nil or props.height ~= nil,
    get_slot_id = function() return id end }
end

--- AdwMultiLayoutView: one layout shown at a time, its slots holding the
--- children by id. Returns the node and a handle whose `layout_name`
--- may be read, assigned, or a breakpoint's setter.
function M.multi_layout_view(spec)
  spec = spec or {}
  local root = ui.Item(holder(spec, { clip = true }))
  local parked = ui.Item { visible = false }
  ui.reparent(parked, root)
  local children = {}
  for id, child in pairs(spec.children or {}) do children[id] = child ui.reparent(child, parked) end
  local trees, slots, order = {}, {}, {}
  for _, layout in ipairs(spec.layouts or {}) do
    local name = layout.name
    order[#order + 1] = name
    slots[name] = {}
    local tree = layout.build(function(id, props)
      local slot, info = M.layout_slot(id, props)
      slots[name][id] = { node = slot, info = info }
      if not info.sized then
        slot.width = function() local c = children[id] return c and c.layout_width or 0 end
        slot.height = function() local c = children[id] return c and c.layout_height or 0 end
      end
      return slot
    end)
    tree.visible = false
    ui.reparent(tree, root)
    trees[name] = tree
  end
  local current = morf.signal("kit.multi_layout." .. tostring(root), "")
  local function show(name)
    if not trees[name] or current:get() == name then return end
    for n, tree in pairs(trees) do tree.visible = n == name end
    for id, child in pairs(children) do
      local slot = slots[name][id]
      if slot then
        ui.reparent(child, slot.node)
        if slot.info.fill then child.anchors = { fill = true } end
      else
        ui.reparent(child, parked)
      end
    end
    current:set(name)
    if spec.on_layout_changed then spec.on_layout_changed(name) end
  end
  local handle = { node = root }
  function handle.layout_names() return order end
  --- The layout shown, as `get_layout_by_name` gives it; with a name, that layout's tree.
  function handle.get_layout(name)
    if name == nil then return handle.get_layout_by_name(current:get()) end
    return trees[name]
  end
  function handle.get_child(id) return children[id] end
  --- A layout added after: `adaptive.layout(name, build)`.
  function handle.add_layout(layout)
    local name = layout.name
    if trees[name] then handle.remove_layout(name) end
    order[#order + 1] = name
    slots[name] = {}
    local tree = layout.build(function(id, props)
      local slot, info = M.layout_slot(id, props)
      slots[name][id] = { node = slot, info = info }
      if not info.sized then
        slot.width = function() local c = children[id] return c and c.layout_width or 0 end
        slot.height = function() local c = children[id] return c and c.layout_height or 0 end
      end
      return slot
    end)
    tree.visible = false
    ui.reparent(tree, root)
    trees[name] = tree
  end
  function handle.remove_layout(layout)
    local name = type(layout) == "table" and layout.name or layout
    if not trees[name] then return end
    for id, child in pairs(children) do
      local slot = slots[name][id]
      if slot and child then ui.reparent(child, parked) end
    end
    ui.destroy(trees[name], true)
    trees[name], slots[name] = nil, nil
    for i, n in ipairs(order) do if n == name then table.remove(order, i) break end end
    if current:get() == name then current:set("") if order[1] then show(order[1]) end end
  end
  function handle.get_layout_by_name(name) return trees[name] and { name = name, content = trees[name] } or nil end
  function handle.set_child(id, child)
    if children[id] then ui.reparent(children[id], parked) end
    children[id] = child
    local name, slot = current:get(), nil
    slot = slots[name] and slots[name][id]
    ui.reparent(child, slot and slot.node or parked)
  end
  setmetatable(handle, {
    __index = function(_, k) if k == "layout_name" then return current:get() end end,
    __newindex = function(t, k, v)
      if k == "layout_name" then
        if type(v) == "function" then
          morf.effect("kit.multi_layout.name." .. tostring(root), function() show(v()) end, { owner = root })
        else
          show(v)
        end
      else
        rawset(t, k, v)
      end
    end,
  })
  handle.layout_name = spec.layout_name or order[1]
  function handle.get_layout_name() return current:get() end
  function handle.set_layout_name(name) handle.layout_name = name end
  --- The layout shown, by its record (`adaptive.layout`) or its name.
  function handle.set_layout(layout) show(type(layout) == "table" and layout.name or layout) end
  if spec.breakpoints then
    local list = {}
    for i, b in ipairs(spec.breakpoints) do
      local set = { { handle, "layout_name", b.layout_name } }
      for _, s in ipairs(b.set or {}) do set[#set + 1] = s end
      list[i] = { condition = b.condition, set = set, on_apply = b.on_apply, on_unapply = b.on_unapply }
    end
    handle.breakpoints = M.breakpoints(root, { breakpoints = list, text_scale = spec.text_scale,
      size = function() return root.layout_width, root.layout_height end })
  end
  return root, handle
end

return M
