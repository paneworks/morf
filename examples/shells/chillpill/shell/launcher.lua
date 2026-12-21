-- The app launcher: the desktop entries, found as they are typed for, in a
-- Launcher on a layer surface of its own that takes the keyboard. Return
-- or a press starts the current one; Escape clears the query, then closes.

local morf = require("morf")
local widgets = require("lib.kit.widgets")
local config = require("config")
local services = require("services")
local keyboard = require("keyboard")

local launcher = {}

local W, ROWS = 560, 8
local H = 2 * 12 + 44 + 8 + ROWS * 52

local results = morf.signal("chillpill.launcher.results", {})
local entries, shown = {}, {}
local input, surface

-- A symbol for an entry, by the first category that has one.
local CATEGORIES = {
  WebBrowser = "public", Network = "public", Development = "code", TerminalEmulator = "terminal",
  Graphics = "palette", AudioVideo = "movie", Audio = "music_note", Video = "movie", Game = "sports_esports",
  Office = "description", Settings = "tune", System = "settings", Utility = "build", Education = "school",
  Science = "science", FileManager = "folder",
}

local function icon_of(entry)
  for _, category in ipairs(entry.categories or {}) do
    if CATEGORIES[category] then return CATEGORIES[category] end
  end
  return "apps"
end

local function entry_paths()
  local paths, seen = {}, {}
  local function add(path)
    if path ~= "" and not seen[path] then
      seen[path] = true
      paths[#paths + 1] = path
    end
  end
  add((morf.env("XDG_DATA_HOME") or (config.home .. "/.local/share")) .. "/applications")
  for directory in (morf.env("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"):gmatch("[^:]+") do
    add(directory:gsub("/$", "") .. "/applications")
  end
  add("/var/lib/flatpak/exports/share/applications")
  add(config.home .. "/.local/share/flatpak/exports/share/applications")
  return paths
end

--- Reads the desktop entries again.
function launcher.load()
  entries = {}
  local ok, list = pcall(function() return morf.apps.entries(entry_paths()):applications() end)
  if not ok or type(list) ~= "table" then return end
  local seen = {}
  for _, entry in ipairs(list) do
    if not entry.no_display and entry.name ~= "" and not seen[entry.name] then
      seen[entry.name] = true
      entries[#entries + 1] = { name = entry.name, comment = entry.comment or "", icon = icon_of(entry),
        command = entry.command or {}, terminal = entry.run_in_terminal == true,
        keywords = table.concat(entry.keywords or {}, " "):lower(), lower = entry.name:lower() }
    end
  end
  table.sort(entries, function(a, b) return a.lower < b.lower end)
end

--- Entries matching `query`, best first: a name that starts with it, then
--- a name that holds it, then a description or keyword that does.
local function matching(query)
  query = query:lower()
  if query == "" then return entries end
  local ranked = {}
  for _, entry in ipairs(entries) do
    local rank
    if entry.lower:sub(1, #query) == query then rank = 0
    elseif entry.lower:find(query, 1, true) then rank = 1
    elseif entry.comment:lower():find(query, 1, true) or entry.keywords:find(query, 1, true) then rank = 2 end
    if rank then ranked[#ranked + 1] = { rank = rank, entry = entry } end
  end
  table.sort(ranked, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.entry.lower < b.entry.lower
  end)
  local out = {}
  for index, item in ipairs(ranked) do out[index] = item.entry end
  return out
end

local function search(query)
  shown = matching(query or "")
  local rows = {}
  for index, entry in ipairs(shown) do rows[index] = { title = entry.name, subtitle = entry.comment, icon = entry.icon } end
  results:set(rows)
end

local function launch(index)
  local entry = shown[index]
  if not entry or #entry.command == 0 then return end
  services.launch(entry.command, entry.terminal)
  launcher.close()
end

function launcher.build()
  local node
  node, input = widgets.launcher { id = "chillpill-launcher", width = W, rows = ROWS, row_height = 52,
    placeholder = "Search apps", results = function() return results:get() end,
    on_query_changed = search, on_activated = launch, on_dismissed = function() launcher.close() end }
  return node
end

--- Makes its surface; `mount` as keyboard.surface's.
function launcher.surface(mount)
  surface = keyboard.surface({ name = "launcher", width = W, height = H, build = launcher.build,
    on_open = function()
      launcher.load()
      if input then input.text = "" end
      search("")
    end }, mount)
end

function launcher.open() if surface then surface.open() end end
function launcher.close() if surface then surface.close() end end
function launcher.toggle() return surface and surface.toggle() end
function launcher.is_open() return surface ~= nil and surface.is_open() end

return launcher
