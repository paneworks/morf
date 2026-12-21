-- Every shipped skin draws a collection's state over its rows: a pinned
-- heading naming the current row's section, a bar counting the rows chosen
-- while more than one is, placeholder rows until a paged list's first come;
-- and the Shell's banner on a ground of its own.
--
--     MORF_SPEC_FILTER=skin_collection_slots cargo test -p morf --test lua_specs

local test = morf.test

local function scene(skin)
  return [==[
local ui = require("morf.ui")
local kit = require("lib.kit.skin_package").make("]==] .. skin .. [==[", { variant = "light", use = false })
kit.use()
package.loaded.kit = kit
local w = require("lib.kit.widgets")
local root = ui.Item { width = 600, height = 420 }
ui.reparent(w.list_view { id = "listed", width = 280, height = 180, mode = "multi", current = 2, selected = { 1, 2 },
  rows = { { label = "Alpha", section = "Today" }, { label = "Beta", section = "Today" } } }, root)
ui.reparent(w.list_view { id = "paged", x = 300, width = 280, height = 180, rows = {},
  on_end_reached = function() end }, root)
ui.reparent((require("lib.kit.archetypes.shell").make("application_window", { id = "framed", y = 200, width = 580,
  height = 200, header_bar = ui.Item { width = 580, height = 46 },
  banner = ui.Item { width = 580, height = 40 }, content = ui.Item { width = 580, height = 100 } })), root)
]==]
end

local function shown()
  local out = {}
  for _, n in ipairs(test.nodes()) do
    if n.id then out[tostring(n.id)] = n.visible and (n.height or 0) > 0 end
  end
  return out
end

for _, skin in ipairs { "base", "adwaita", "pixel", "tsugumori" } do
  test.it(skin .. " draws a collection's state and the shell's banner ground", function()
    test.load { source = scene(skin), size = { 600, 420 } }
    test.settle(300)
    local on = shown()
    test.truthy(on["listed-section_header"], skin .. ": the current row's section heading")
    test.truthy(on["listed-footer"], skin .. ": the count of the chosen rows")
    test.truthy(on["paged-placeholder_row"], skin .. ": placeholder rows before the first page")
    test.falsy(on["listed-placeholder_row"], skin .. ": no placeholder rows on a list not paged")
    test.truthy(on["framed-banner"], skin .. ": the banner's ground")
  end)
end
