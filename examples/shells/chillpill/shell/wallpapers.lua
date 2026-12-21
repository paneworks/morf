-- The wallpaper switcher: the pictures in `wallpapersDir`, found as they
-- are typed for in a Launcher, beside a backdrop showing the current one.
-- Return or a press hands it to hyprpaper for every output.

local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local config = require("config")
local services = require("services")
local notify = require("notify")
local keyboard = require("keyboard")

local wallpapers = {}

local LIST, PREVIEW, ROWS = 420, 480, 7
local H = 2 * 12 + 44 + 8 + ROWS * 52
local PICTURES = { png = true, jpg = true, jpeg = true, webp = true }

local results = morf.signal("chillpill.wallpapers.results", {})
local files, shown = {}, {}
local input, surface, t

local function search(query)
  query = (query or ""):lower()
  shown = {}
  for _, file in ipairs(files) do
    if query == "" or file.name:lower():find(query, 1, true) then shown[#shown + 1] = file end
  end
  local rows = {}
  for index, file in ipairs(shown) do rows[index] = { title = file.name, icon = "wallpaper" } end
  results:set(rows)
end

--- Reads the folder again.
function wallpapers.load()
  files = {}
  local ok, list = pcall(morf.fs.list, config.wallpapersDir)
  for _, entry in ipairs(ok and type(list) == "table" and list or {}) do
    if entry.is_file and PICTURES[(entry.extension or ""):lower()] then
      files[#files + 1] = { name = entry.name, path = entry.path }
    end
  end
  table.sort(files, function(a, b) return a.name < b.name end)
  search(input and input.text or "")
end

local function apply(index)
  local file = shown[index]
  if not file then return end
  services.run({ "hyprctl", "hyprpaper", "reload", "," .. file.path }, function(result)
    if result.ok then notify.local_notice("Wallpaper", "Wallpaper changed", file.name, "wallpaper")
    else notify.local_notice("Wallpaper", "hyprpaper did not answer", "Is it running?", "wallpaper") end
  end)
  wallpapers.close()
end

local function current()
  local file = t and shown[t.current]
  return file and file.path or ""
end

function wallpapers.build()
  local list
  list, input, t = widgets.launcher { id = "chillpill-wallpapers", width = LIST, rows = ROWS, row_height = 52,
    placeholder = "Search " .. config.wallpapersDir, results = function() return results:get() end,
    on_query_changed = search, on_activated = apply, on_dismissed = function() wallpapers.close() end }
  return ui.Row { gap = 0, list,
    ui.Item { width = PREVIEW, height = H, clip = true,
      (widgets.wallpaper { id = "chillpill-wallpaper-preview", fit = "fill", source = current }) } }
end

--- Makes its surface; `mount` as keyboard.surface's.
function wallpapers.surface(mount)
  surface = keyboard.surface({ name = "wallpapers", width = LIST + PREVIEW, height = H, build = wallpapers.build,
    on_open = function()
      if input then input.text = "" end
      wallpapers.load()
    end }, mount)
end

function wallpapers.open() if surface then surface.open() end end
function wallpapers.close() if surface then surface.close() end end
function wallpapers.toggle() return surface and surface.toggle() end

return wallpapers
