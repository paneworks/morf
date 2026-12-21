-- GTK's getters and setters over a widget's spec. Each field named is kept
-- in a cell its widget reads as a binding, so a set shows wherever the
-- widget reads it, and `get_<field>()` reads it back. A widget that returns
-- only its node keeps its accessors by it: `props.handle(node)`.
--
--     local s, api = props.settable(spec, { "title", "subtitle" })
--     local node = build(s)          -- reads get(s.title) in its bindings
--     props.keep(node, api)          -- widgets.handle(node).set_title("New")
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

local handles = setmetatable({}, { __mode = "k" })
local serial = 0

local function read(v) if type(v) == "function" then return v() end return v end
M.read = read

--- The handler `spec` gives for `name` (`"on_value_changed"`), else
--- for the first of `...`, the older names it answers to; nil for none.
function M.handler(spec, name, ...)
  if spec[name] ~= nil then return spec[name] end
  for i = 1, select("#", ...) do
    local found = spec[select(i, ...)]
    if found ~= nil then return found end
  end
end

--- A copy of `spec` with each of `fields` a binding of its cell, and the
--- accessors over the cells (added to `api` when given, never over one
--- it has).
function M.settable(spec, fields, api)
  local out = {}
  for k, v in pairs(spec or {}) do out[k] = v end
  api = api or {}
  serial = serial + 1
  local rev = morf.signal("kit.props." .. serial, 0)
  local n = 0
  for _, f in ipairs(fields) do
    local kept = out[f]
    out[f] = function() rev:get() return read(kept) end
    if api["get_" .. f] == nil then api["get_" .. f] = function() return read(kept) end end
    if api["set_" .. f] == nil then
      api["set_" .. f] = function(v)
        kept = v
        n = n + 1
        rev:set(n)
      end
    end
  end
  return out, api
end

--- Keeps `api` as `node`'s accessors; returns the node.
function M.keep(node, api)
  if node ~= nil and api ~= nil then
    local had = handles[node]
    if had then for k, v in pairs(api) do if had[k] == nil then had[k] = v end end
    else handles[node] = api end
  end
  return node
end

--- The accessors kept for `node`, or nil.
function M.handle(node) return handles[node] end

-- Each holder's hidden shelf.
local shelves = setmetatable({}, { __mode = "k" })
--- Takes `node` out of sight into `holder`'s hidden shelf, kept for
--- whoever owns it.
function M.shelve(holder, node)
  local shelf = shelves[holder]
  if not shelf then
    shelf = ui.Item { visible = false, width = 0, height = 0 }
    ui.reparent(shelf, holder)
    shelves[holder] = shelf
  end
  ui.reparent(node, shelf)
end

-- Whether two of `watch`'s results are the same values.
local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  for k, v in pairs(b) do if a[k] ~= v then return false end end
  return true
end

--- Calls `fn(...)` with what it reads not kept by the effect running it.
function M.untracked(fn, ...)
  local begin, finish = morf.untrack_begin, morf.untrack_end
  if not begin then return fn(...) end
  begin()
  local out = table.pack(pcall(fn, ...))
  finish()
  if not out[1] then error(out[2], 0) end
  return table.unpack(out, 2, out.n)
end

--- Fills `holder` with what `build(watch())` returns (a list of nodes),
--- again whenever what `watch` reads changes; what `build` reads is not
--- followed. The first fill is made at once. Nodes `opts.keep(n)` holds true for are the caller's: taken
--- out, never destroyed; so are those `opts.rescue()` lists, from deeper in
--- what was made.
function M.fill(holder, key, watch, build, opts)
  opts = opts or {}
  local keep, rescue = opts.keep, opts.rescue
  local made, shelf = {}, nil
  local function shelve(n, out)
    shelf = shelf or ui.Item { visible = false, width = 0, height = 0 }
    ui.reparent(shelf, holder)
    ui.reparent(n, shelf)
    out[n] = true
  end
  local function rebuild(now)
    local out = {}
    for _, n in ipairs(rescue and made[1] and rescue() or {}) do shelve(n, out) end
    for _, n in ipairs(made) do
      if keep and keep(n) then shelve(n, out) else ui.destroy(n, true) end
    end
    made = {}
    for _, n in ipairs(build(now) or {}) do
      made[#made + 1] = n
      out[n] = nil
      ui.reparent(n, holder)
    end
    -- The shelf stays only while it holds a node no longer shown.
    if shelf and next(out) == nil then ui.destroy(shelf, true) shelf = nil end
  end
  -- The first fill at once; the effect's first run, which may wait for
  -- one running now, only learns what to follow unless that has moved.
  local first = M.untracked(watch)
  M.untracked(rebuild, first)
  local started = false
  morf.effect(key, function()
    local now = watch()
    if not started then
      started = true
      if same(now, first) then return end
    end
    M.untracked(rebuild, now)
  end, { owner = holder })
  return holder
end

return M
