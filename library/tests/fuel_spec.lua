-- `morf.fuel()`: the instructions this process has run, counted through
-- a loop in a spec and through an IPC verb that builds a node.
--
--     MORF_SPEC_FILTER=fuel_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  ui.Item { width = 10, height = 10 }
  morf.ipc.cost = function(n)
    local before = morf.fuel()
    local sum = 0
    for i = 1, n do sum = sum + i end
    return morf.fuel() - before
  end
]]

test.it("counts a loop's instructions in a spec", function()
  local before = morf.fuel()
  local sum = 0
  for i = 1, 10000 do sum = sum + i end
  local spent = morf.fuel() - before
  test.truthy(spent >= 10000 and spent < 200000, "spent: " .. spent)
end)

test.it("counts more for more work inside a handler", function()
  test.load { source = HOST, size = { 10, 10 } }
  local small, large = test.ipc("cost", 100), test.ipc("cost", 10000)
  test.truthy(small > 0, "small: " .. small)
  test.truthy(large > 50 * small, "large: " .. large .. " small: " .. small)
end)
