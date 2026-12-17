-- GAction by name for the kit: what AdwToast's `action_name`,
-- AdwShortcutsItem's `action_name` and a button's `action_name`
-- (GtkActionable) reach.
--
--     local actions = require("lib.kit.actions")
--     actions.add("app.quit", function() morf.quit() end)
--     actions.add("win.open", function(target) open(target) end)    -- a target, as GVariant's
--     actions.set_accels_for_action("app.quit", { "<Control>q" })
--     actions.activate("win.open", "notes.txt")
--     actions.set_enabled("app.quit", false)
--     actions.parse_detailed_name("win.open::notes.txt")          -- "win.open", "notes.txt"
--
-- An action's `enabled` is a signal a button follows; activating a
-- disabled or unknown action does nothing and says false.

local M = {}

local registry = {}
local changes = morf.signal("kit.actions.changes", 0)
local count = 0
local function changed() count = count + 1 changes:set(count) end

--- Adds (or replaces) the action `name`: `activate(target)` runs it.
function M.add(name, activate, options)
  options = options or {}
  registry[name] = { activate = activate, enabled = options.enabled ~= false, accels = options.accels or {},
    state = options.state }
  changed()
end
function M.remove(name) registry[name] = nil changed() end
function M.has(name) changes:get() return registry[name] ~= nil end
function M.list() changes:get() local out = {} for name in pairs(registry) do out[#out + 1] = name end table.sort(out) return out end

--- Whether `name` may be activated (a binding).
function M.is_enabled(name) changes:get() local a = registry[name] return a ~= nil and a.enabled end
function M.set_enabled(name, on) local a = registry[name] if a then a.enabled = on ~= false changed() end end

--- Runs `name` with `target`; false when it is unknown or disabled.
function M.activate(name, target)
  if type(name) == "string" and target == nil then name, target = M.parse_detailed_name(name) end
  local a = registry[name]
  if not a or not a.enabled then return false end
  a.activate(target)
  return true
end

--- A stateful action's state, and changing it.
function M.get_state(name) changes:get() local a = registry[name] return a and a.state end
function M.change_state(name, value) local a = registry[name] if a then a.state = value changed() end end

--- GtkApplication's accelerators for an action.
function M.set_accels_for_action(name, accels)
  local a = registry[name]
  if not a then a = { activate = function() end, enabled = true } registry[name] = a end
  a.accels = accels or {}
  changed()
end
function M.get_accels_for_action(name) changes:get() local a = registry[name] return a and a.accels or {} end

--- `"win.open::notes.txt"` or `"win.open('notes.txt')"`: the name, then the target.
function M.parse_detailed_name(detailed)
  local name, target = tostring(detailed):match("^([%w%._%-]+)::(.*)$")
  if name then return name, target end
  name, target = tostring(detailed):match("^([%w%._%-]+)%((.*)%)$")
  if name then
    local quoted = target:match("^'(.*)'$") or target:match('^"(.*)"$')
    return name, quoted or tonumber(target) or (target == "true" and true) or (target == "false" and false) or target
  end
  return detailed, nil
end

--- A keyboard shortcut of the kit's form (`ctrl+q`) from a GTK accelerator (`<Control>q`).
function M.shortcut_of(accel)
  local mods, key = {}, tostring(accel):gsub("<(%a+)>", function(m)
    local map = { control = "ctrl", primary = "ctrl", ctrl = "ctrl", shift = "shift", alt = "alt", super = "super", meta = "alt" }
    mods[#mods + 1] = map[m:lower()] or m:lower()
    return ""
  end)
  mods[#mods + 1] = key
  return table.concat(mods, "+")
end

--- Shortcuts for a node: every action's accelerators, each activating it.
function M.shortcuts()
  local out = {}
  for name, a in pairs(registry) do
    for _, accel in ipairs(a.accels or {}) do out[M.shortcut_of(accel)] = function() return M.activate(name) end end
  end
  return out
end

return M
