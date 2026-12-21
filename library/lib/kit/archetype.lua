-- Archetypes written in Lua (docs/UI.md, "Archetypes in Lua"):
-- `kit.archetype(name, impl)` registers one that answers the kit's events
-- as morf-kit's archetypes do -- an event in, changed state and signals
-- out -- and is built (lib.kit.control), drawn (lib.kit.skin), checked
-- (lib.kit.check) and typed (lib.kit.luals) like them.
--
--     local kit = require("kit")
--     kit.archetype("Knob", { settings = { "value" }, signals = { "moved" }, slots = { "dial" },
--       state = { value = 0 }, key = function(a, name) return false end })
--
-- A name morf-kit has is replaced, for the controls made after, by one
-- that takes at least its settings, signals, keys and slots; a new name
-- joins its contract section with the widgets it lists. `M.native` is
-- `morf.kit.native` with the Lua archetypes in it.
local real = require("morf.kit.native")
local contract = require("lib.kit.contract")

local M = {}

local BASE_SETTINGS, BASE_SIGNALS, AUDITS = real.base()
-- The state every control starts with, as a bare Control has it.
local BASE_STATE = {}
do
  local id, state = real.new("Control", {})
  real.drop(id)
  for field, v in pairs(state) do BASE_STATE[field] = v end
end
local BASE_SETTING = {}
for _, field in ipairs(BASE_SETTINGS) do BASE_SETTING[field] = true end

--- What an `impl` may hold, in order: each field, the kind `define`
--- holds it to, and its LuaLS type.
M.IMPL = {
  { "settings", "names", "string[]" },
  { "signals", "names", "string[]" },
  { "keys", "names", "string[]" },
  { "slots", "names", "string[]" },
  { "role", "role", "string|Kit.ArchetypeRoles" },
  { "state", "table", "table<string, any>" },
  { "widgets", "widgets", "(string|Kit.ArchetypeWidget)[]" },
  { "section", "section", '"widgets"|"windows"|"editor"' },
  { "adw", "string", "string" },
  { "focus_policy", "policy", '"auto"|"tab"|"click"|"strong"|"none"' },
  { "axis", "axis", '"x"|"y"|"both"|fun(spec: table): string' },
  { "press", "handler",
    "fun(a: Kit.ArchetypeContext, x: number, y: number, width: number, height: number, button: string, modifiers: string)" },
  { "drag", "handler", "fun(a: Kit.ArchetypeContext, x: number, y: number, width: number, height: number, modifiers: string)" },
  { "release", "handler", "fun(a: Kit.ArchetypeContext, canceled: boolean)" },
  { "click", "handler", "fun(a: Kit.ArchetypeContext)" },
  { "key", "handler", "fun(a: Kit.ArchetypeContext, name: string, modifiers: string, text: string): boolean?" },
  { "focus", "handler", "fun(a: Kit.ArchetypeContext, focused: boolean, visual: boolean)" },
  { "pointer", "handler", 'fun(a: Kit.ArchetypeContext, kind: "entered"|"exited"|"wheel", dx?: number, dy?: number)' },
  { "tick", "handler", "fun(a: Kit.ArchetypeContext, ms: number): boolean?" },
  { "configure", "handler", "fun(a: Kit.ArchetypeContext, field: string, value: any)" },
  { "accessible", "handler", "fun(a: Kit.ArchetypeContext, role: string): table?" },
  { "actions", "handlers", "table<string, fun(a: Kit.ArchetypeContext, value: any): boolean?>" },
  { "events", "handlers", "table<string, fun(a: Kit.ArchetypeContext, ...: any)>" },
}
local KIND, FIELD_NAMES = {}, {}
for i, entry in ipairs(M.IMPL) do KIND[entry[1]], FIELD_NAMES[i] = entry[2], entry[1] end
FIELD_NAMES = table.concat(FIELD_NAMES, ", ")

-- The archetypes table of a contract section, nil for none.
local function section_table(section)
  if section == "editor" then return contract.widgets.editor end
  local found = type(section) == "string" and contract[section]
  return type(found) == "table" and type(found.archetypes) == "table" and found.archetypes or nil
end

local function is_names(v)
  if type(v) ~= "table" then return false end
  for k, x in pairs(v) do
    if type(k) ~= "number" or type(x) ~= "string" or x == "" then return false end
  end
  return true
end
local function is_handlers(v)
  if type(v) ~= "table" then return false end
  for k, f in pairs(v) do
    if type(k) ~= "string" or type(f) ~= "function" then return false end
  end
  return true
end
local function widget_name(w) return type(w) == "table" and w.name or w end
local function is_widgets(v)
  if type(v) ~= "table" then return false end
  for _, w in ipairs(v) do
    local name = widget_name(w)
    if type(name) ~= "string" or not name:match("^%l[%w_]*$") then return false end
  end
  return true
end
local function is_role(v)
  if type(v) == "string" then return true end
  return type(v) == "table" and type(v.default or v[1]) == "string"
    and (v.widgets == nil or type(v.widgets) == "table")
end
local POLICIES = { auto = true, tab = true, click = true, strong = true, none = true }
local AXES = { x = true, y = true, both = true }

-- Each kind: whether a value is one, and what one is.
local KINDS = {
  names = { is_names, "a list of names" },
  role = { is_role, "a role, or { default, checkable, widgets, item }" },
  table = { function(v) return type(v) == "table" end, "a table" },
  string = { function(v) return type(v) == "string" end, "a string" },
  widgets = { is_widgets, "a list of widget names in snake case (or { name, adw, variants })" },
  section = { function(v) return section_table(v) ~= nil end, "widgets, windows or editor" },
  policy = { function(v) return POLICIES[v] == true end, "auto, tab, click, strong or none" },
  axis = { function(v) return AXES[v] == true or type(v) == "function" end, "x, y, both or a function of the spec" },
  handler = { function(v) return type(v) == "function" end, "a function" },
  handlers = { is_handlers, "a table of functions by name" },
}

-- `first` then `rest`, each name once, and the set of them.
local function joined(first, rest)
  local out, seen = {}, {}
  for _, list in ipairs { first, rest } do
    for _, v in ipairs(list) do
      if not seen[v] then seen[v], out[#out + 1] = true, v end
    end
  end
  return out, seen
end

local function native_list(read, name)
  local ok, list = pcall(read, name)
  return ok and list or {}
end

-- The Lua archetypes by name, and the live Lua controls by id.
local defined, controls, made = {}, {}, 0

-- Why `impl` cannot replace morf-kit's `name`, or nil when it can.
local function short_of(name, record)
  local missing = {}
  for _, part in ipairs { { "settings", real.settings }, { "signals", real.signals }, { "keys", real.keys },
    { "slots", real.slots } } do
    local _, have = joined(record[part[1]], {})
    local lacks = {}
    for _, v in ipairs(native_list(part[2], name)) do
      if not have[v] then lacks[#lacks + 1] = v end
    end
    if #lacks > 0 then missing[#missing + 1] = part[1] .. " " .. table.concat(lacks, ", ") end
  end
  if #missing == 0 then return nil end
  return ("it replaces morf-kit's %s, so it takes at least its settings, signals, keys and slots; it lacks %s")
    :format(name, table.concat(missing, "; "))
end

-- The registration of `name` from `impl`, or nil and why not.
local function record_of(name, impl)
  if type(name) ~= "string" or not name:match("^%u%w*$") then
    return nil, "an archetype's name is one capitalised word, as Press or Knob"
  end
  if type(impl) ~= "table" then return nil, "its impl is a table, not " .. type(impl) end
  for field, v in pairs(impl) do
    local kind = KIND[field]
    if not kind then return nil, ("%s is no field of an archetype (%s)"):format(tostring(field), FIELD_NAMES) end
    if not KINDS[kind][1](v) then return nil, ("its %s must be %s"):format(field, KINDS[kind][2]) end
  end
  local replaces = pcall(real.settings, name)
  if replaces and impl.section then return nil, "a replacement keeps its archetype's section; leave out section" end
  local r = { name = name, impl = impl, replaces = replaces, section = impl.section or "widgets" }
  r.settings, r.setting_set = joined(BASE_SETTINGS, impl.settings or {})
  r.signals, r.signal_set = joined(BASE_SIGNALS, impl.signals or {})
  r.keys = joined({}, impl.keys or {})
  local own = impl.slots or {}
  local _, listed = joined(own, {})
  r.slots = joined(listed.background and {} or { "background" }, own)
  if not listed.content then r.slots[#r.slots + 1] = "content" end
  if replaces then
    local why = short_of(name, r)
    if why then return nil, why end
  end
  r.state = {}
  for field, v in pairs(BASE_STATE) do r.state[field] = v end
  for field, v in pairs(impl.state or {}) do
    if type(field) ~= "string" then return nil, "its state is keyed by field names" end
    r.state[field] = v
  end
  r.widgets = {}
  for i, w in ipairs(impl.widgets or {}) do
    local entry = type(w) == "table" and w or { name = w }
    local group, _, owner = contract.locate(entry.name)
    if group and owner ~= name then
      return nil, ("widget %s is already %s"):format(entry.name, owner and (owner .. "'s") or ("a " .. group .. " entry"))
    end
    r.widgets[i] = { name = entry.name, adw = entry.adw, variants = entry.variants }
  end
  local role = impl.role
  if type(role) == "string" then
    r.roles = { default = role, widgets = {} }
  elseif role then
    r.roles = { default = role.default or role[1], checkable = role.checkable, widgets = role.widgets or {},
      item = role.item }
  elseif not replaces then
    r.roles = { default = "group", widgets = {} }
  end
  local axis = impl.axis
  r.traits = {
    keys = impl.key ~= nil, drag = impl.drag ~= nil, wheel = impl.pointer ~= nil, actions = impl.actions ~= nil,
    policy = impl.focus_policy or (not replaces and (impl.key and "strong" or "none")) or nil,
    axis = type(axis) == "string" and function() return axis end or axis,
  }
  -- The slots a skin is warned of leaving undrawn: its own, past the
  -- ones every control and the native it replaces have.
  local _, skip = joined({ "background", "content" }, replaces and native_list(real.slots, name) or {})
  r.warn_slots = {}
  for _, slot in ipairs(r.slots) do
    if not skip[slot] then r.warn_slots[#r.warn_slots + 1] = slot end
  end
  return r
end

-- Every role `r` gives, its default first.
local function roles_list(r)
  local out, seen = {}, {}
  local function add(role) if role and not seen[role] then seen[role], out[#out + 1] = true, role end end
  add(r.default)
  add(r.checkable)
  for _, role in pairs(r.widgets) do add(role) end
  return out
end

-- Writes registration `r` into the contract: a replacement over its
-- native's entry, a new archetype into its section.
local function enter_contract(r, old)
  local entry
  if r.replaces then
    entry = contract.archetypes()[r.name] or contract.widgets.editor[r.name]
    if not entry then return end
  else
    if old and not old.replaces then section_table(old.section)[r.name] = nil end
    entry = { name = r.name, adw = r.impl.adw, widgets = {} }
    section_table(r.section)[r.name] = entry
  end
  local state = {}
  for field in pairs(r.state) do state[#state + 1] = field end
  table.sort(state)
  local lists = { settings = r.settings, signals = r.signals, keys = r.keys, slots = r.slots, state = state,
    roles = r.roles and roles_list(r.roles) or native_list(real.roles, r.name) }
  for field, list in pairs(lists) do rawset(entry, field, list) end
  local have = {}
  for _, w in ipairs(entry.widgets) do have[w.name] = true end
  for _, w in ipairs(r.widgets) do
    if not have[w.name] then entry.widgets[#entry.widgets + 1] = w end
  end
  entry.lua, entry.replaces, entry.warn_slots = true, r.replaces, r.warn_slots
end

--- Registers `impl` as archetype `name` for this process (see the head
--- of this file); fails, changing nothing, on an impl it cannot take.
function M.define(name, impl)
  local r, why = record_of(name, impl)
  if not r then error(("kit.archetype(%s): %s"):format(tostring(name), why), 2) end
  local old = defined[name]
  defined[name] = r
  enter_contract(r, old)
end

--- Whether `name` is an archetype written in Lua.
function M.is_lua(name) return defined[name] ~= nil end

--- How lib.kit.control wires a Lua archetype's node: `keys`, `drag`,
--- `wheel`, `actions` (it has those handlers), `policy` and `axis`;
--- nil for a native one.
function M.traits(name)
  local r = defined[name]
  return r and r.traits
end

--- The constructor of a Lua archetype's widget `widget`, or nil.
function M.widget(widget)
  for name, r in pairs(defined) do
    for _, w in ipairs(r.widgets) do
      if w.name == widget then
        return function(spec) return require("lib.kit.control").make(name, widget, spec) end
      end
    end
  end
end

-- ---------------------------------------------------------------- controls --

local inner = setmetatable({}, { __mode = "k" })
local methods = {}

--- Raises `signal` with its arguments, after the event.
function methods:raise(signal, ...)
  local control = inner[self]
  if AUDITS and not control.record.signal_set[signal] then
    error(("%s raised `%s`, which its contract does not list"):format(control.record.name, tostring(signal)), 2)
  end
  local list = control.signals
  if not list then error(control.record.name .. " raises signals only inside its handlers", 2) end
  list[#list + 1] = { signal, ... }
end

--- Has the engine's ticker call `tick` on every frame until it returns false.
function methods:animate()
  local control = inner[self]
  local tick = control.record.impl.tick
  if not tick then error(control.record.name .. " has no tick to animate", 2) end
  if control.ticker and control.ticker:active() then return end
  control.ticker = morf.animation.ticker(function(ms)
    if controls[control.id] ~= control then control.ticker:stop() return end
    local effects, more = M.dispatch(control, "tick", ms)
    if not more then control.ticker:stop() end
    if control.listener and (next(effects.state) or #effects.signals > 0) then control.listener(effects) end
  end)
end

-- A control's handle for its handlers: `state` (written fields are what
-- the event changed), `settings` (as last configured) and the methods.
local function context_of(control)
  local values, r = control.values, control.record
  local state = setmetatable({}, {
    __index = values,
    __newindex = function(_, field, v)
      if r.state[field] == nil then error(("%s has no state field `%s`"):format(r.name, tostring(field)), 2) end
      if v == nil then error(("%s's state field `%s` takes a value, not nil"):format(r.name, field), 2) end
      local changed = control.changed
      if not changed then error(r.name .. " changes its state only inside its handlers", 2) end
      if values[field] ~= v or type(v) == "table" then values[field], changed[field] = v, v end
    end,
  })
  local a = setmetatable({ state = state, settings = {} }, { __index = methods })
  inner[a] = control
  return a
end

-- Runs `fn` as one event of `control`: the effects it made, and what it returned.
local function run(control, fn, ...)
  local outer_changed, outer_signals = control.changed, control.signals
  local changed, signals = {}, {}
  control.changed, control.signals = changed, signals
  local ok, result = pcall(fn, ...)
  control.changed, control.signals = outer_changed, outer_signals
  if not ok then error(result, 0) end
  return { state = changed, signals = signals, handled = false, others = {} }, result
end

local function merge(into, effects)
  for field, v in pairs(effects.state) do into.state[field] = v end
  for _, signal in ipairs(effects.signals) do into.signals[#into.signals + 1] = signal end
end

-- Whether `keys` lists the key `name` with `modifiers`, or typed text.
local function lists_key(keys, name, modifiers, typed)
  for _, entry in ipairs(keys) do
    if entry == "any" or (entry == "text" and typed ~= nil and typed ~= "") then return true end
    local parts = {}
    for part in entry:gmatch("[^+]+") do parts[#parts + 1] = part end
    local key, held = table.remove(parts), true
    for _, m in ipairs(parts) do held = held and tostring(modifiers):find(m, 1, true) ~= nil end
    if held and key and key:lower() == tostring(name):lower() then return true end
  end
  return false
end

-- One event to `control`'s base and then its handler; what the handler
-- returned.
local function handle(control, event, ...)
  local a, impl, s = control.context, control.record.impl, control.context.state
  local enabled = control.values.enabled ~= false
  if event == "entered" or event == "exited" then
    s.hovered = event == "entered"
    if impl.pointer then impl.pointer(a, event) end
  elseif event == "wheel" then
    if enabled and impl.pointer then impl.pointer(a, event, ...) end
  elseif event == "pressed" then
    if not enabled then return end
    local x, y = ...
    s.down, s.pressed_x, s.pressed_y = true, tonumber(x) or 0, tonumber(y) or 0
    a:raise("pressed", ...)
    if impl.press then impl.press(a, ...) end
  elseif event == "dragged" then
    if enabled and impl.drag then impl.drag(a, ...) end
  elseif event == "released" or event == "canceled" then
    if not control.values.down then return end
    s.down = false
    if event == "released" then a:raise("released", ...) end
    if impl.release then impl.release(a, event == "canceled") end
  elseif event == "focus" then
    local on, visual = ...
    s.focused, s.visual_focus = on == true, on == true and visual == true
    if impl.focus then impl.focus(a, on == true, on == true and visual == true) end
  elseif event == "key" then
    return enabled and impl.key ~= nil and impl.key(a, ...) and true or false
  elseif event == "action" then
    local name, v = ...
    local act = impl.actions and impl.actions[name]
    return enabled and act ~= nil and act(a, v) and true or false
  elseif event == "tick" then
    return impl.tick(a, ...)
  elseif event == "clicked" and impl.click then
    if enabled then impl.click(a, ...) end
  elseif impl.events and impl.events[event] then
    if enabled then return impl.events[event](a, ...) end
  elseif enabled and control.record.signal_set[event] then
    a:raise(event, ...)
  end
end

--- Sends `event` to a Lua control; its effects, as morf-kit answers.
function M.dispatch(control, event, ...)
  local effects, result = run(control, handle, control, event, ...)
  if event == "key" or event == "action" then effects.handled = result == true end
  if AUDITS and event == "key" and effects.handled then
    local name, modifiers, typed = ...
    if not lists_key(control.record.keys, name, modifiers, typed) then
      error(("%s used the key %s%s, which its contract does not list"):format(control.record.name,
        modifiers ~= nil and modifiers ~= "" and (modifiers .. "+") or "", tostring(name)), 0)
    end
  end
  return effects, result
end

local function configure(control, field, v)
  local r = control.record
  if not r.setting_set[field] then error(("%s has no setting `%s`"):format(r.name, tostring(field)), 0) end
  control.context.settings[field] = v
  return run(control, function()
    local a, s = control.context, control.context.state
    if BASE_SETTING[field] then
      if type(v) ~= "boolean" then error(("%s must be true or false"):format(field), 0) end
      s[field] = v
      if field == "enabled" and not v and control.values.down then s.down = false end
    elseif r.impl.configure then
      r.impl.configure(a, field, v)
    elseif r.state[field] ~= nil then
      s[field] = v
    end
  end)
end

local function copy(t)
  local out = {}
  for k, v in pairs(t) do
    if type(v) == "table" then
      local inner_copy = {}
      for ik, iv in pairs(v) do inner_copy[ik] = iv end
      v = inner_copy
    end
    out[k] = v
  end
  return out
end

local CHECKABLE = { switch = true, check_box = true, radio_button = true, toggle_button = true,
  menu_item_check = true, menu_item_radio = true }

-- A Lua control's accessible states, read off its live state as
-- morf-kit reads a native's, then its own `accessible`'s over them.
local function accessible(control, role)
  local v = control.values
  local out = { disabled = v.enabled == false }
  if (v.checkable == true or CHECKABLE[role]) and type(v.checked) == "boolean" then
    out.checked = v.partial == true and "mixed" or v.checked
  end
  if role == "button" and v.down then out.pressed = true end
  if type(v.value) == "number" then out.value = v.value end
  if type(v.from) == "number" and type(v.to) == "number" then
    out.minimum, out.maximum = math.min(v.from, v.to), math.max(v.from, v.to)
  end
  if type(v.step) == "number" and v.step > 0 then out.step = v.step end
  for _, field in ipairs { "orientation", "expanded", "modal", "read_only", "placeholder" } do
    if v[field] ~= nil then out[field] = v[field] end
  end
  local own = control.record.impl.accessible
  for k, x in pairs(own and own(control.context, role) or {}) do out[k] = x end
  return out
end

-- ------------------------------------------------------------------ native --

-- A list by archetype name: a Lua one's, else morf-kit's, read once.
local function listed(what, read)
  local cached = {}
  return function(name)
    local r = defined[name]
    if r then return r[what] end
    if cached[name] == nil then cached[name] = read(name) end
    return cached[name]
  end
end

--- `morf.kit.native` with the Lua archetypes in it: their lists, and
--- their controls (negative ids) made, sent events, configured and
--- dropped; `listen(id, fn)` hears what a Lua control's ticks change.
M.native = setmetatable({
  settings = listed("settings", real.settings),
  signals = listed("signals", real.signals),
  keys = listed("keys", real.keys),
  slots = listed("slots", real.slots),
}, { __index = real })
local N = M.native

function N.roles(name)
  local r = defined[name]
  if r and r.roles then return roles_list(r.roles) end
  return real.roles(name)
end

function N.role(name, widget, checkable)
  local r = defined[name]
  if r and r.roles then
    local roles = r.roles
    return roles.widgets[widget] or (checkable and roles.checkable) or roles.default, roles.item
  end
  return real.role(name, widget, checkable)
end

function N.new(name, settings)
  local r = defined[name]
  if not r then return real.new(name, settings) end
  settings = settings or {}
  for field in pairs(settings) do
    if not r.setting_set[field] then error(("%s has no setting `%s`"):format(name, tostring(field)), 2) end
  end
  made = made + 1
  local control = { id = -made, record = r, values = copy(r.state) }
  control.context = context_of(control)
  controls[control.id] = control
  local effects = { state = {}, signals = {}, handled = false, others = {} }
  local ok, problem = pcall(function()
    for _, field in ipairs(r.settings) do
      if settings[field] ~= nil then merge(effects, (configure(control, field, settings[field]))) end
    end
  end)
  if not ok then
    controls[control.id] = nil
    error(problem, 0)
  end
  return control.id, copy(control.values), effects
end

local function lua_control(id)
  local control = controls[id]
  if control then return control end
  if type(id) == "number" and id < 0 then error("no such control", 3) end
end

function N.send(id, event, ...)
  local control = lua_control(id)
  if not control then return real.send(id, event, ...) end
  return (M.dispatch(control, event, ...))
end

function N.configure(id, field, v)
  local control = lua_control(id)
  if not control then return real.configure(id, field, v) end
  return (configure(control, field, v))
end

function N.state(id)
  local control = lua_control(id)
  if not control then return real.state(id) end
  return copy(control.values)
end

function N.accessible(id, role)
  local control = lua_control(id)
  if not control then return real.accessible(id, role) end
  return accessible(control, role or "group")
end

function N.drop(id)
  local control = controls[id]
  if not control then return real.drop(id) end
  if control.ticker then control.ticker:stop() end
  controls[id] = nil
end

function N.own(id, node)
  if controls[id] == nil and real.own then real.own(id, node) end
end

function N.listen(id, fn)
  local control = controls[id]
  if control then control.listener = fn end
end

function N.count()
  local n = 0
  for _ in pairs(controls) do n = n + 1 end
  return real.count() + n
end


--- `keys`, a node's `shortcuts` that a control of `archetype` answers
--- itself; in a build that audits, each one its contract lists (a single
--- character as typed text). Returns `keys`.
function M.own_keys(archetype, keys)
  if not AUDITS then return keys end
  local listed = N.keys(archetype)
  for chord in pairs(keys) do
    local key = tostring(chord):match("[^+]+$") or ""
    local modifiers = tostring(chord):sub(1, -#key - 2)
    if not lists_key(listed, key, modifiers, #key == 1 and key or nil) then
      error(("%s answers the key %s, which its contract does not list"):format(archetype, tostring(chord)), 2)
    end
  end
  return keys
end

return M
