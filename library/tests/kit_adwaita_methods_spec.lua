-- Every non-deprecated method of libadwaita 1.10 and 1.11 (by class in
-- library/tests/adwaita_classes.lua), looked for on what the kit's
-- constructor for its class returns: a handle's function, or the plain
-- name a getter goes by. Fails naming what is missing.
--
--     MORF_SPEC_FILTER=kit_adwaita_methods cargo test -p morf --test lua_specs

local test = morf.test
local LIMIT = 0

local HOST = [==[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local classes = require("adwaita_classes")
  local make = classes.maker(ui.Item { width = 900, height = 700 })
  local has
  has = function(obj, m)
    if type(obj) == "table" then
      return type(obj[m]) == "function"
    end
    if type(obj) == "userdata" then
      local kept = w.handle(obj)
      if kept and has(kept, m) then return true end
      local ok, v = pcall(function() return obj[m] end)
      return ok and type(v) == "function"
    end
    return false
  end
  local report, failed, count = {}, {}, 0
  for _, entry in ipairs(classes.classes()) do
    local name, row = entry[1], entry[2]
    local want = classes.METHODS[name]
    local out = table.pack(pcall(make, name, row))
    if not out[1] then
      failed[#failed + 1] = name .. ": " .. tostring(out[2])
    else
      local missing = {}
      for _, m in ipairs(want) do
        local found = false
        for i = 2, out.n do if has(out[i], m) then found = true break end end
        if not found then missing[#missing + 1] = m end
      end
      count = count + #missing
      if #missing > 0 then report[#report + 1] = name .. " (" .. #missing .. "/" .. #want .. "): " .. table.concat(missing, " ") end
    end
  end
  morf.ipc.report = function() return table.concat(report, "\n"), table.concat(failed, "\n"), count end
]==]

test.it("every method is on its class's handle", function()
  test.load { source = HOST, size = { 900, 700 } }
  test.settle(30)
  local report, failed, count = test.ipc("report")
  test.note("MISSING " .. count .. "\n" .. report)
  test.note("FAILED\n" .. failed)
  test.eq(failed, "")
  for _, line in ipairs(test.logs()) do
    local s = type(line) == "table" and (line.message or line.text) or line
    if tostring(s):match("error") then test.note("LOG " .. tostring(s)) end
  end
  -- Lowered as methods come; never raised.
  test.truthy(count <= LIMIT, count .. " methods missing, more than " .. LIMIT .. ":\n" .. report)
end)
