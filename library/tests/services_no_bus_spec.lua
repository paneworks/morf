-- The bus services where there is no bus to serve on (the spec runner
-- points both buses nowhere): each returns nil and why rather than raising.
--
--     MORF_SPEC_FILTER=services_no_bus_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [==[
  local ui = require("morf.ui")
  ui.Item { width = 10, height = 10 }
  morf.ipc.serve = function(name)
    local server, why = require("lib.services." .. name).serve {}
    return server == nil, why
  end
]==]

test.it("the notification server, the tray watcher and the polkit agent say why they cannot serve", function()
  test.load { source = HOST, size = { 10, 10 } }
  for _, case in ipairs { { "notifications", "session" }, { "tray", "session" }, { "polkit_agent", "system" } } do
    local missing, why = test.ipc("serve", case[1])
    test.eq(missing, true, case[1])
    test.matches(why, "^the " .. case[2] .. " bus cannot be reached", case[1])
  end
  test.eq(test.logs("error"), {})
end)
