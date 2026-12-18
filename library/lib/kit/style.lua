-- AdwStyleManager: the colour scheme and the accent every skin draws in,
-- decided in Rust (morf-kit's style.rs) from the appearance
-- (lib.kit.appearance: the person's choice, else the desktop's preferences)
-- and the application's override.
--
--     local style = require("lib.kit.style")
--     style.set_color_scheme("prefer_dark")   -- default, force_light, prefer_light, prefer_dark, force_dark
--     style.dark()                            -- read in a binding, it is followed
--     style.high_contrast()
--     style.set_accent("teal")                -- nil: the desktop's accent
--     style.accent()                          -- "teal"
--     style.accent_color()                    -- the accent's background colour
--     style.standalone_accent()               -- the accent for text on the window
--     style.document_font_name()              -- "Adwaita Sans 11" unless the desktop says
--     style.monospace_font_name()             -- "Adwaita Mono 11" unless the desktop says
--     style.parse_font("Fira Code Bold 12")   -- "Fira Code", 12, 700
--     style.system_supports_accent_colors()
--
-- `color_schemes` and `accent_colors` list the names each takes.
local native = require("morf.kit.native")
local appearance = require("lib.kit.appearance")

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
function M.dark()
  local s = scheme:get()
  if s == "force_light" then return false end
  if s == "force_dark" then return true end
  local sys = appearance.system_scheme()
  if s == "prefer_dark" then return sys ~= "light" end
  return sys == "dark"
end

--- Whether high contrast is asked for (the appearance, else the desktop).
function M.high_contrast() return appearance.high_contrast() end

--- Whether a colour scheme is stated at all: by the appearance, else by
--- the desktop.
function M.system_supports_color_schemes() return appearance.system_scheme() ~= "none" end

--- The variant a skin draws: "high_contrast", "dark" or "light".
function M.variant()
  if M.high_contrast() then return "high_contrast" end
  return M.dark() and "dark" or "light"
end

local last_color, last_name
--- The accent's name when one is asked for: the application's, else the
--- appearance's, else the named accent nearest the desktop's; nil if none.
function M.accent_asked()
  local own = chosen:get()
  if own ~= "" then return own end
  local asked = appearance.get("accent")
  if asked ~= "auto" and one_of(M.accent_colors, asked) then return asked end
  local desktop = prefers("accent_color")
  if desktop == nil then return nil end
  local key = tostring(desktop)
  if key ~= last_color then last_color, last_name = key, native.accent_nearest(desktop) end
  return last_name
end

--- The accent's name: the one asked for, else blue.
function M.accent() return M.accent_asked() or "blue" end

--- Sets the accent by name (`accent_colors`); nil follows the desktop.
function M.set_accent(name)
  if name ~= nil and not one_of(M.accent_colors, name) then error("no accent colour `" .. tostring(name) .. "`", 2) end
  chosen:set(name or "")
end

--- A named accent's background colour (default: the current one).
function M.accent_color(name) return native.accent_rgba(name or M.accent()) end
--- AdwStyleManager's accent_color_rgba: the accent in use as a colour.
function M.accent_color_rgba() return M.accent_color() end
--- AdwStyleManager's display: the Wayland display it styles, and the
--- manager for one (there is one, this).
function M.display() return morf.env("WAYLAND_DISPLAY") or "wayland-0" end
function M.get_default() return M end
function M.get_for_display() return M end

--- A colour made legible as text on the window, dark or light.
function M.rgba_to_standalone(color, dark) return native.rgba_to_standalone(color, dark == true) end

--- The current accent for text, on the current style.
function M.standalone_accent() return M.rgba_to_standalone(M.accent_color(), M.dark()) end

--- Whether the desktop offers an accent colour at all.
function M.system_supports_accent_colors() return prefers("accent_color") ~= nil end

local function font_pref(field, fallback)
  local name = prefers(field)
  if type(name) == "string" and name ~= "" then return name end
  return fallback
end

--- The desktop's document font, a Pango name with its size.
function M.document_font_name() return font_pref("document_font", "Adwaita Sans 11") end

--- The desktop's monospace font, a Pango name with its size.
function M.monospace_font_name() return font_pref("monospace_font", "Adwaita Mono 11") end
for _, k in ipairs { "accent_color", "accent_color_rgba", "color_scheme", "dark", "display", "document_font_name",
  "high_contrast", "monospace_font_name", "system_supports_accent_colors", "system_supports_color_schemes" } do
  M["get_" .. k] = M["get_" .. k] or function(...) return M[k](...) end
end

local WEIGHTS = { thin = 100, ultralight = 200, light = 300, book = 380, regular = 400, medium = 500,
  semibold = 600, bold = 700, ultrabold = 800, heavy = 900 }
--- A Pango font name's family, size in points and weight: "Fira Code Bold
--- 12" is "Fira Code", 12, 700.
function M.parse_font(name)
  local words = {}
  for word in tostring(name or ""):gmatch("%S+") do words[#words + 1] = word end
  local size = tonumber(words[#words])
  if size then words[#words] = nil end
  local weight = 400
  while #words > 1 and (WEIGHTS[words[#words]:lower()] or words[#words]:lower() == "italic") do
    weight = WEIGHTS[words[#words]:lower()] or weight
    words[#words] = nil
  end
  return table.concat(words, " "), size, weight
end

--- Whether animations play (AdwStyleManager's `get_enable_animations`).
function M.enable_animations() return not appearance.reduced() end

return M
