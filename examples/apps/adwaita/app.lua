-- Adwaita: a gallery of the widget kit's libadwaita widgets, page for page
-- after libadwaita's own demo (adwaita-1-demo), drawn by the appearance's
-- skin (lib.kit.live).
--
--     morf app examples/apps/adwaita/app.lua
--     MORF_SKIN=adwaita MORF_KIT_VARIANT=dark morf app examples/apps/adwaita/app.lua
--
-- A sidebar of pages beside the page, each with its own flat header: the
-- sidebar's holds the title and the style menu, the page's its name, a
-- switch between the pixel, tsugumori and material skins, and the window
-- controls. Narrow, the sidebar is a drawer the page header's
-- button opens. The style menu picks light, dark or high contrast, and
-- previews each installed skin in this window only.
local morf = require("morf")
local ui = require("morf.ui")
local app = require("lib.kit.app")
app.kit()
local appearance = require("lib.kit.appearance")
local packages = require("lib.kit.skin_package")
local style = require("lib.kit.style")
local composites = require("lib.kit.composites")
local widgets = require("lib.kit.widgets")
local pages = require("pages")

local SIDEBAR, HEADER = 240, 47
local state = morf.state { page = "welcome" }
local area = morf.state { width = 980, height = 600 }

local NAMES, ORDER, ITEMS = {}, {}, {}
for _, p in ipairs(pages.PAGES) do
  NAMES[p.key] = p.title
  ORDER[#ORDER + 1] = p.key
  ITEMS[#ITEMS + 1] = { key = p.key, label = p.title, icon = p.icon }
end

-- A page as the stack holds it: rebuilt when the page area's width moves by
-- a step, not on every pixel; its height follows the area's.
local function holder_of(build)
  return function()
    local holder = ui.Item { width = function() return area.width end, height = function() return area.height end }
    local built, built_w
    morf.effect("gallery.page." .. tostring(holder), function()
      local w = math.floor(area.width / 16) * 16
      if w == built_w and built then return end
      if built then ui.destroy(built, true) end
      built_w = w
      built = build(w, function() return area.height end)
      ui.reparent(built, holder)
    end, { owner = holder })
    return holder
  end
end

-- The style the header's menu sets: the desktop's, or one of the kit's.
local SCHEMES = { { "Follow the system", "default" }, { "Light", "force_light" }, { "Dark", "force_dark" } }
-- The skins the page header switches between, for this window.
local SHOWN = { "pixel", "tsugumori", "material" }

app.application {
  title = "Adwaita Gallery", app_id = "dev.morf.AdwaitaGallery",
  width = 1100, height = 760, minimum_width = 360, minimum_height = 480,
  rebuild_on_switch = true,
  build = function(win)
    local function W() return win.width end
    local function H() return win.height end
    local layout_node, layout, nav
    local toggle = widgets.button { id = "gallery-show-pages", width = 34, height = 34, icon = "side_navigation",
      variant = "flat circular", accessible_name = "Show pages", on_clicked = function() layout.toggle_sidebar() end }
    local items = {}
    for _, s in ipairs(SCHEMES) do
      items[#items + 1] = { label = s[1], on_clicked = function() style.set_color_scheme(s[2]) end }
    end
    for _, p in ipairs(packages.list()) do
      if not p.problem then
        items[#items + 1] = { label = p.name .. " (this window)", group = "gallery-skin",
          checked = function() return appearance.get("skin") == p.id end,
          on_toggled = function(on) if on then appearance.override { skin = p.id } end end }
      end
    end
    local scheme = composites.menu_button { id = "gallery-style", icon = "contrast", variant = "flat", width = 34,
      accessible_name = "Style", items = items }
    local installed, toggles = {}, {}
    for _, p in ipairs(packages.list()) do if not p.problem then installed[p.id] = p end end
    for _, id in ipairs(SHOWN) do
      if installed[id] then toggles[#toggles + 1] = widgets.toggle { name = id, label = installed[id].name } end
    end
    local skins = #toggles > 0 and widgets.toggle_group { id = "gallery-skins", height = 34, homogeneous = false,
      toggles = toggles, item_id = function(i) return "gallery-skin-" .. toggles[i].name end,
      accessible_name = "Skin", active_name = function() return appearance.get("skin") end,
      on_active_changed = function(_, name)
        if name and name ~= appearance.get("skin") then appearance.override { skin = name } end
      end } or nil
    local side_header = widgets.header_bar { id = "gallery-sidebar-header", width = SIDEBAR, height = HEADER,
      window = win, variant = "flat", title = "Adwaita Gallery", controls = false, ["end"] = { scheme } }
    local page_header = widgets.header_bar { id = "gallery-header", width = function() return area.width end,
      height = HEADER, window = win, variant = "flat", title = function() return NAMES[state.page] end,
      start = { toggle }, ["end"] = skins and { skins } or nil }
    local side = composites.sidebar { id = "gallery-sidebar", y = HEADER, width = SIDEBAR, toggle = false,
      height = function() return H() - HEADER end, sections = { { items = ITEMS } },
      current = function() return state.page end,
      on_changed = function(key)
        state.page = key
        if nav then nav.go(key) end
        if layout and layout.t.collapsed then layout.dismiss() end
      end }
    local builders = {}
    for _, p in ipairs(pages.PAGES) do builders[p.key] = holder_of(p.build) end
    local stack
    stack, nav = widgets.view_stack { id = "gallery-pages", y = HEADER,
      width = function() return area.width end, height = function() return area.height end,
      current = state.page or "welcome", order = ORDER, pages = builders }
    local sidebar = ui.Item { width = SIDEBAR, height = H, side_header, side }
    local content = ui.Item { width = function() return area.width end, height = H, page_header, stack }
    layout_node, layout = widgets.overlay_split_view { id = "gallery-layout", width = W, height = H,
      sidebar = sidebar, sidebar_width = SIDEBAR, content = content,
      breakpoints = { 640, 960 }, title = "Adwaita Gallery", sidebar_name = "Pages", content_name = "Page" }
    pages.overlay(layout_node)
    morf.effect("gallery.area", function()
      area.width = W() - (layout.t.collapsed and 0 or SIDEBAR)
      area.height = H() - HEADER
    end, { owner = layout_node })
    toggle.visible = function() return layout.t.collapsed end
    -- For tests and scripting: the page shown, and going to one.
    morf.ipc["gallery-page"] = function(key)
      if key then state.page = key nav.go(key) end
      return state.page
    end
    morf.ipc["gallery-pages"] = function() return table.concat(ORDER, " ") end
    morf.ipc["gallery-skin"] = function() return appearance.get("skin") end
    return layout_node
  end,
}
