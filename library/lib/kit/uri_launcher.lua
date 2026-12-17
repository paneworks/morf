-- GtkUriLauncher: opens a URI in the application the desktop chooses,
-- through the OpenURI portal on the session bus.
--
--     require("lib.kit.uri_launcher").launch("https://morf.dev", function(ok, err) end)
--
-- `done(true)` once the portal has taken it, `done(false, why)` when it
-- could not be asked (no session bus, no portal).
local M = {}

local client
function M.launch(uri, done)
  done = done or function() end
  if type(uri) ~= "string" or uri == "" then return done(false, "no uri") end
  local dbus = require("lib.services.dbus")
  local ok, made = pcall(function() client = client or dbus.new { bus = "session" } return client end)
  if not ok or not made then return done(false, tostring(made)) end
  local sent, err = made.call_async("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
    "org.freedesktop.portal.OpenURI", "OpenURI", { "", uri, dbus.typed("a{sv}", {}) }, 5000,
    function(reply, why) done(reply ~= nil, why) end)
  if not sent then done(false, err) end
end

return M
