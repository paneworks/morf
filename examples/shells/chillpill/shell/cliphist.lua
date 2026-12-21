-- The clipboard history, over cliphist: `cliphist list` is one line per
-- entry, its id and a preview split by a tab, found as they are typed for
-- in a Launcher on a surface of its own. Return or a press puts the entry
-- back on the clipboard (`cliphist decode` into `wl-copy`).

local morf = require("morf")
local widgets = require("lib.kit.widgets")
local services = require("services")
local keyboard = require("keyboard")

local cliphist = {}

local W, ROWS = 560, 8
local H = 2 * 12 + 44 + 8 + ROWS * 52

local results = morf.signal("chillpill.cliphist.results", {})
local entries, shown = {}, {}
local input, surface

local function is_image(preview) return preview:match("^%[%[ binary data") ~= nil end

local function search(query)
  query = (query or ""):lower()
  shown = {}
  for _, entry in ipairs(entries) do
    if query == "" or entry.preview:lower():find(query, 1, true) then shown[#shown + 1] = entry end
  end
  local rows = {}
  for index, entry in ipairs(shown) do
    rows[index] = { title = entry.preview, icon = entry.image and "image" or "content_paste",
      subtitle = entry.image and "Image" or nil }
  end
  results:set(rows)
end

--- Reads the history again.
function cliphist.load()
  services.run({ "cliphist", "list" }, function(result)
    entries = {}
    for line in (result.ok and result.stdout or ""):gmatch("[^\n]+") do
      local id, preview = line:match("^(%d+)\t(.*)$")
      if id then entries[#entries + 1] = { id = id, preview = preview, image = is_image(preview) } end
    end
    search(input and input.text or "")
  end)
end

local function copy(index)
  local entry = shown[index]
  if not entry then return end
  services.run { "sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", entry.id }
  cliphist.close()
end

function cliphist.build()
  local node
  node, input = widgets.launcher { id = "chillpill-cliphist", width = W, rows = ROWS, row_height = 52,
    placeholder = "Search clips", results = function() return results:get() end,
    on_query_changed = search, on_activated = copy, on_dismissed = function() cliphist.close() end }
  return node
end

--- Makes its surface; `mount` as keyboard.surface's.
function cliphist.surface(mount)
  surface = keyboard.surface({ name = "cliphist", width = W, height = H, build = cliphist.build,
    on_open = function()
      if input then input.text = "" end
      search("")
      cliphist.load()
    end }, mount)
end

function cliphist.open() if surface then surface.open() end end
function cliphist.close() if surface then surface.close() end end
function cliphist.toggle() return surface and surface.toggle() end

return cliphist
