-- The appearance: which skin draws everything, and how, chosen once for
-- every morf process -- the desktop, each application window, a greeter --
-- in a file each one watches, so a change reaches them all as it is made.
--
--     local appearance = require("lib.kit.appearance")
--     appearance.get("skin")                    -- read in a binding, it is followed
--     appearance.scheme()                       -- "light" or "dark", `auto` resolved
--     appearance.override { skin = "probe" }    -- this process only
--     appearance.save { skin = "adwaita" }      -- the user's file: every process
--     appearance.on_change(function(changed) end)
--
-- A field is the first of: this process's override, which starts as what
-- the program fixed in `morf.appearance` (`skin`, and `variant` as a
-- scheme and contrast; Rust's `App::skin`, `App::variant`); `MORF_SKIN`,
-- `MORF_SCHEME`, `MORF_CONTRAST`; the user's file
-- (`$XDG_CONFIG_HOME/morf/appearance.json`, or the file `MORF_APPEARANCE`
-- names, for a greeter with no home of its own); each
-- `$XDG_CONFIG_DIRS/morf/appearance.json`, the first named first; `DEFAULTS`.
-- Every file is watched, and may appear, change or go at any time. A value
-- of the wrong kind is ignored with a warning.
local morf = require("morf")

local M = {}

M.DEFAULTS = {
  skin = "adwaita", scheme = "auto", contrast = "auto",
  seed = "", palette_variant = "tonal_spot", accent = "auto",
  density = "normal", corners = 1, text_scale = 1,
  font = "", font_file = "", mono = "",
  motion = "balanced", speed = 1, deform = 1, reduce_motion = "auto",
}

local function one_of(...)
  local set = {}
  for _, value in ipairs { ... } do set[value] = true end
  return function(v) return set[v] == true end
end
local function between(lo, hi) return function(v) return type(v) == "number" and v >= lo and v <= hi end end
local function text(v) return type(v) == "string" end

-- What each field may hold.
local VALID = {
  skin = function(v) return type(v) == "string" and v:match("^[a-z][a-z0-9_%-]*$") ~= nil end,
  scheme = one_of("auto", "light", "dark"),
  contrast = one_of("auto", "normal", "high"),
  seed = function(v) return v == "" or (type(v) == "string" and (pcall(morf.color, v))) end,
  palette_variant = text, accent = text,
  density = one_of("compact", "normal", "roomy"),
  corners = between(0, 4), text_scale = between(0.5, 3),
  font = text, font_file = text, mono = text, motion = one_of("calm", "balanced", "playful"),
  speed = between(0.1, 10), deform = between(0, 4),
  reduce_motion = function(v) return v == "auto" or type(v) == "boolean" end,
}

--- The fields, in a fixed order.
M.FIELDS = {}
for name in pairs(M.DEFAULTS) do M.FIELDS[#M.FIELDS + 1] = name end
table.sort(M.FIELDS)

local ENV = { skin = "MORF_SKIN", scheme = "MORF_SCHEME", contrast = "MORF_CONTRAST" }

local signals = {}
for _, name in ipairs(M.FIELDS) do signals[name] = morf.signal("kit.appearance." .. name, M.DEFAULTS[name]) end
local overrides, listeners, stated = {}, {}, {}

local function env(name)
  local value = morf.env(name)
  if value == false or value == "" then return nil end
  return value
end

local function home() return env("HOME") or morf.fs.home() end

--- The files read: `{ user = path, system = { path, ... } }`.
function M.files()
  local user = env("MORF_APPEARANCE")
    or ((env("XDG_CONFIG_HOME") or (home() .. "/.config")) .. "/morf/appearance.json")
  local system = {}
  for dir in (env("XDG_CONFIG_DIRS") or "/etc/xdg"):gmatch("[^:]+") do
    if dir:sub(1, 1) == "/" then system[#system + 1] = dir .. "/morf/appearance.json" end
  end
  return { user = user, system = system }
end

local function valid(name, value, where)
  local check = VALID[name]
  if not check then return false end
  if check(value) then return true end
  morf.log("warn", ("appearance: %s in %s is not a value it takes"):format(name, where))
  return false
end

-- A file's fields, or none when it is missing or not a JSON object.
local function read(path)
  if not morf.fs.exists(path) then return {} end
  local ok, value = pcall(function() return morf.json.decode(morf.fs.read(path)) end)
  if not ok or type(value) ~= "table" then
    morf.log("warn", "appearance: " .. path .. " is not a JSON object")
    return {}
  end
  local out = {}
  for name, v in pairs(value) do
    if valid(name, v, path) then out[name] = v end
  end
  return out
end

--- Reads every file again and sets what changed; returns the changed
--- fields' names.
function M.reload()
  local merged, said = {}, {}
  for name, value in pairs(M.DEFAULTS) do merged[name] = value end
  local files = M.files()
  for i = #files.system, 1, -1 do
    for name, value in pairs(read(files.system[i])) do merged[name], said[name] = value, true end
  end
  for name, value in pairs(read(files.user)) do merged[name], said[name] = value, true end
  for name, var in pairs(ENV) do
    local value = env(var)
    if value and valid(name, value, var) then merged[name], said[name] = value, true end
  end
  for name, value in pairs(overrides) do merged[name], said[name] = value, true end
  stated = said
  local changed = {}
  for _, name in ipairs(M.FIELDS) do
    if signals[name]:get() ~= merged[name] then
      signals[name]:set(merged[name])
      changed[#changed + 1] = name
    end
  end
  if #changed > 0 then
    for _, listener in ipairs(listeners) do
      local ok, problem = pcall(listener, changed)
      if not ok then morf.log("warn", "appearance: a listener failed: " .. tostring(problem)) end
    end
  end
  return changed
end

-- The watch on every file the appearance comes from, held by the module.
M.watches = {}
local function watch()
  for _, handle in ipairs(M.watches) do handle:close() end
  local watches = {}
  M.watches = watches
  local files = M.files()
  local paths = { files.user }
  for _, path in ipairs(files.system) do paths[#paths + 1] = path end
  for _, path in ipairs(paths) do
    local handle = morf.fs.watch(path, function() M.reload() end)
    if handle then watches[#watches + 1] = handle end
  end
end

--- Whether a file, the environment or an override gives field `name`,
--- rather than its default standing.
function M.stated(name) return stated[name] == true end

--- A field's value; read in a binding, it is followed.
function M.get(name)
  local signal = signals[name]
  if not signal then error("no appearance field `" .. tostring(name) .. "`", 2) end
  return signal:get()
end

--- Every field, as a table.
function M.all()
  local out = {}
  for _, name in ipairs(M.FIELDS) do out[name] = signals[name]:get() end
  return out
end

local function set_override(name, value)
  if not VALID[name] then error("no appearance field `" .. tostring(name) .. "`", 3) end
  if value == nil then overrides[name] = nil return end
  if not VALID[name](value) then error("appearance field `" .. name .. "` does not take " .. tostring(value), 3) end
  overrides[name] = value
end

--- Sets fields for this process only, over every file: `override(fields)`
--- or `override(name, value)`; a nil value clears that field's override.
function M.override(fields, value)
  if type(fields) == "string" then
    set_override(fields, value)
  else
    for name, v in pairs(fields) do set_override(name, v) end
  end
  return M.reload()
end

--- Clears this process's overrides: one field's, or with no name, all.
function M.clear(name)
  if name then overrides[name] = nil else overrides = {} end
  return M.reload()
end

--- Writes fields into the user's file, keeping what else it holds, so
--- every process watching it follows.
function M.save(fields)
  local path = M.files().user
  local current = {}
  if morf.fs.exists(path) then
    local ok, value = pcall(function() return morf.json.decode(morf.fs.read(path)) end)
    if ok and type(value) == "table" then current = value end
  end
  for name, v in pairs(fields) do
    if not VALID[name] then error("no appearance field `" .. tostring(name) .. "`", 2) end
    if not VALID[name](v) then error("appearance field `" .. name .. "` does not take " .. tostring(v), 2) end
    current[name] = v
  end
  local ok, problem = morf.fs.write(path, morf.json.encode(current))
  if not ok then return nil, problem end
  M.reload()
  return true
end

--- Calls `fn(changed)` after each change, with the changed fields' names;
--- returns a function that stops it.
function M.on_change(fn)
  listeners[#listeners + 1] = fn
  return function()
    for i, each in ipairs(listeners) do
      if each == fn then table.remove(listeners, i) return end
    end
  end
end

local function prefers(field)
  local ok, value = pcall(function() return morf.prefers and morf.prefers[field] end)
  if ok then return value end
end

--- The scheme the desktop is taken to ask for: "dark", "light", or
--- "none" when the field is `auto` and the desktop says nothing.
function M.system_scheme()
  local scheme = M.get("scheme")
  if scheme ~= "auto" then return scheme end
  local said = prefers("color_scheme")
  if said == "dark" or said == "light" then return said end
  return "none"
end

--- "dark" or "light", with `auto` and a silent desktop taken as light.
function M.scheme() return M.system_scheme() == "dark" and "dark" or "light" end

--- Whether high contrast is asked for.
function M.high_contrast()
  local contrast = M.get("contrast")
  if contrast ~= "auto" then return contrast == "high" end
  return prefers("contrast") == "high"
end

--- Whether motion is to be reduced.
function M.reduced()
  local reduce = M.get("reduce_motion")
  if reduce ~= "auto" then return reduce == true end
  return prefers("reduced_motion") == true
end

-- A variant the program fixed, as the fields it stands for.
local VARIANT = {
  light = { scheme = "light", contrast = "normal" },
  dark = { scheme = "dark", contrast = "normal" },
  high_contrast = { contrast = "high" },
}
for name, value in pairs(morf.appearance or {}) do
  local fields = { [name] = value }
  if name == "variant" then
    fields = VARIANT[value] or {}
    if not VARIANT[value] then morf.log("warn", "appearance: morf.appearance has no variant " .. tostring(value)) end
  end
  for field, v in pairs(fields) do
    if valid(field, v, "morf.appearance") then overrides[field] = v end
  end
end

watch()
M.reload()

return M
