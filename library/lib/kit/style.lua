-- AdwStyleManager: the colour scheme and the accent every skin draws in,
-- decided in Rust (morf-kit's style.rs) from the desktop's preferences
-- (`morf.prefers`) and the application's override.
--
--     local style = require("lib.kit.style")
--     style.set_color_scheme("prefer_dark")   -- default, force_light, prefer_light, prefer_dark, force_dark
--     style.dark()                            -- read in a binding, it is followed
--     style.high_contrast()
--     style.set_accent("teal")                -- nil: the desktop's accent
--     style.accent()                          -- "teal"
--     style.accent_color()                    -- the accent's background colour
--     style.standalone_accent()               -- the accent for text on the window
--
-- `color_schemes` and `accent_colors` list the names each takes.
local native = require("morf.kit.native")

local M = {}

M.color_schemes = { "default", "force_light", "prefer_light", "prefer_dark", "force_dark" }
M.accent_colors = native.style_accents()

local scheme = morf.signal("kit.style.color_scheme", "default")
local chosen = morf.signal("kit.style.accent", "")

local function prefers(field)
  local ok, value = pcall(function() return morf.prefers and morf.prefers[field] end)
  if ok then return value end
end

local function one_of(list, name)
  for _, each in ipairs(list) do if each == name then return true end end
  return false
end

--- The scheme the application asked for.
function M.color_scheme() return scheme:get() end

--- Asks for a scheme (`color_schemes`).
function M.set_color_scheme(name)
  name = name or "default"
  if not one_of(M.color_schemes, name) then error("no colour scheme `" .. tostring(name) .. "`", 2) end
  scheme:set(name)
end

--- Whether the dark style applies.
function M.dark() return native.style_dark(scheme:get(), prefers("color_scheme") or "none") end

--- Whether the desktop asks for high contrast.
function M.high_contrast() return prefers("contrast") == "high" end

--- Whether the desktop states a colour scheme at all.
function M.system_supports_color_schemes()
  local said = prefers("color_scheme")
  return said == "dark" or said == "light"
end

--- The variant a skin draws: "high_contrast", "dark" or "light".
function M.variant()
  if M.high_contrast() then return "high_contrast" end
  return M.dark() and "dark" or "light"
end

local last_color, last_name
--- The accent's name: the application's, else the named accent nearest
--- the desktop's, else blue.
function M.accent()
  local own = chosen:get()
  if own ~= "" then return own end
  local desktop = prefers("accent_color")
  if desktop == nil then return "blue" end
  local key = tostring(desktop)
  if key ~= last_color then last_color, last_name = key, native.accent_nearest(desktop) end
  return last_name
end

--- Sets the accent by name (`accent_colors`); nil follows the desktop.
function M.set_accent(name)
  if name ~= nil and not one_of(M.accent_colors, name) then error("no accent colour `" .. tostring(name) .. "`", 2) end
  chosen:set(name or "")
end

--- A named accent's background colour (default: the current one).
function M.accent_color(name) return native.accent_rgba(name or M.accent()) end

--- A colour made legible as text on the window, dark or light.
function M.rgba_to_standalone(color, dark) return native.rgba_to_standalone(color, dark == true) end

--- The current accent for text, on the current style.
function M.standalone_accent() return M.rgba_to_standalone(M.accent_color(), M.dark()) end

--- Whether animations play (AdwStyleManager's `get_enable_animations`).
function M.enable_animations() return prefers("reduced_motion") ~= true end

return M
