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

--- A copy of `spec` with each of `fields` a binding of its cell, and the
--- accessors over the cells (added to `api` when given, never over one
--- it has).
function M.settable(spec, fields, api)
  local out = {}
  for k, v in pairs(spec or {}) do out[k] = v end
  api = api or {}
  serial = serial + 1
  local id = serial
  for _, f in ipairs(fields) do
    local kept, n = out[f], 0
    local rev = morf.signal("kit.props." .. id .. "." .. f, 0)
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

--- Fills `holder` with what `build()` returns (a list of nodes), again
--- whenever what it reads changes. Nodes `keep(n)` holds true for are the
--- caller's: taken out, never destroyed; so are those `rescue()` lists,
--- from deeper in what was made.
function M.fill(holder, key, build, keep, rescue)
  local made, shelf = {}, nil
  morf.effect(key, function()
    local out = {}
    for _, n in ipairs(rescue and made[1] and rescue() or {}) do
      shelf = shelf or ui.Item { visible = false, width = 0, height = 0 }
      ui.reparent(shelf, holder)
      ui.reparent(n, shelf)
      out[n] = true
    end
    for _, n in ipairs(made) do
      if keep and keep(n) then
        shelf = shelf or ui.Item { visible = false, width = 0, height = 0 }
        ui.reparent(shelf, holder)
        ui.reparent(n, shelf)
        out[n] = true
      else
        ui.destroy(n, true)
      end
    end
    made = {}
    for _, n in ipairs(build() or {}) do
      made[#made + 1] = n
      out[n] = nil
      ui.reparent(n, holder)
    end
    -- The shelf stays only while it holds a node no longer shown.
    if shelf and next(out) == nil then ui.destroy(shelf, true) shelf = nil end
  end, { owner = holder })
  return holder
end

return M
