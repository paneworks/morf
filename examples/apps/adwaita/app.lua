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
local tokens = require("lib.kit.tokens")
local composites = require("lib.kit.composites")
local widgets = require("lib.kit.widgets")
local props = require("lib.kit.props")
local pages = require("pages")

local SIDEBAR = 275
local state = morf.state { page = "welcome" }
local area = morf.state { width = 980, height = 600 }

local NAMES, ORDER, SECTIONS = {}, {}, {}
for i, title in ipairs(pages.SECTIONS) do SECTIONS[i] = { title = title, items = {} } end
for _, p in ipairs(pages.PAGES) do
  NAMES[p.key] = p.title
  ORDER[#ORDER + 1] = p.key
  local items = SECTIONS[p.section or 1].items
  items[#items + 1] = { key = p.key, title = p.title, icon_name = p.icon }
end

local function area_w() return area.width end
local function area_h() return area.height end

local function run_batch(fn)
  if morf.batch then morf.batch(fn) else fn() end
end

-- Builds each page once with reactive area dimensions.
local function holder_of(build)
  return function()
    local holder = ui.Item { width = area_w, height = area_h }
    local ok, made
    run_batch(function()
      ok, made = props.untracked(function()
        return pcall(build, area_w, area_h)
      end)
      if not ok then
        morf.log.error("gallery: page failed: " .. tostring(made))
        made = widgets.status_page { width = area_w, height = area_h, icon_name = "error", title = "This page failed",
          description = tostring(made) }
      end
      ui.reparent(made, holder)
    end)
    return holder
  end
end

-- The style the header's menu sets: the desktop's, or one of the kit's.
local SCHEMES = { { "Follow the system", "default" }, { "Light", "force_light" }, { "Dark", "force_dark" } }
-- The skins the page header switches between, for this window.
local SHOWN = { "adwaita", "pixel", "tsugumori", "material" }

app.application {
  title = "Adwaita Gallery", app_id = "dev.morf.AdwaitaGallery",
  width = 1100, height = 760, minimum_width = 360, minimum_height = 480,
  rebuild_on_switch = true,
  build = function(win)
    local HEADER = tokens.space("header_height") or 47
    local function W() return win.width end
    local function H() return win.height end
    local layout_node, layout, nav
    local toggle = widgets.button { id = "gallery-show-pages", width = 34, height = 34, icon = "side_navigation",
      variant = "flat circular", accessible_name = "Show pages", on_clicked = function() layout.toggle_sidebar() end }
    local MW = 256
    local IW = MW - 12
    local function style_menu()
      local rows = { gap = 0 }
      local idx = 0
      for _, s in ipairs(SCHEMES) do
        idx = idx + 1
        rows[#rows + 1] = widgets.menu_item { id = "gallery-style-item-" .. idx, width = IW, height = 36,
          label = s[1], kind = "radio", group = "gallery-scheme",
          checked = function() return style.color_scheme() == s[2] end,
          on_toggled = function(on) if on then style.set_color_scheme(s[2]) end end }
      end
      rows[#rows + 1] = ui.Item { width = IW, height = 9,
        ui.Rect { x = 8, y = 4, width = IW - 16, height = 1, color = tokens.color("border") } }
      for _, p in ipairs(packages.list()) do
        if not p.problem then
          idx = idx + 1
          rows[#rows + 1] = widgets.menu_item { id = "gallery-style-item-" .. idx, width = IW, height = 36,
            label = p.name .. " (this window)", kind = "radio", group = "gallery-skin",
            checked = function() return appearance.get("skin") == p.id end,
            on_toggled = function(on) if on then appearance.override { skin = p.id } end end }
        end
      end
      return ui.Column(rows)
    end
    local scheme = composites.menu_button { id = "gallery-style", icon = "menu", variant = "flat", width = 34,
      menu_width = MW, accessible_name = "Main Menu", popover = style_menu }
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
    -- Search over the pages, under the sidebar's header.
    local query = morf.signal("gallery.query", "")
    local search_node, search = composites.search_bar { id = "gallery-search", y = HEADER, width = SIDEBAR,
      placeholder = "Search pages", on_search = function(text) query:set(text or "") end }
    local find = widgets.toggle_button { id = "gallery-search-toggle", width = 34, height = 34, icon = "search",
      variant = "flat", accessible_name = "Search", checked = function() return search.revealed() end,
      on_clicked = function() if search.revealed() then search.hide() else search.reveal() end end }
    local side_header = widgets.header_bar { id = "gallery-sidebar-header", width = SIDEBAR, height = HEADER,
      window = win, variant = "flat", title = "Adwaita Gallery", controls = false, start = { find }, ["end"] = { scheme } }
    local page_header = widgets.header_bar { id = "gallery-header", width = function() return area.width end,
      height = HEADER, window = win, variant = "flat", title = function() return NAMES[state.page] end,
      show_title = function() return (layout and layout.t.collapsed) == true end,
      start = { toggle }, ["end"] = skins and { skins } or nil }
    local function top() return HEADER + (search_node.layout_height or 0) end
    local side = composites.sidebar { id = "gallery-sidebar", y = top, width = SIDEBAR, toggle = false,
      height = function() return H() - top() end, sections = SECTIONS,
      filter = function(item)
        local q = query:get():lower()
        return q == "" or item.title:lower():find(q, 1, true) ~= nil
      end,
      placeholder = widgets.status_page { width = SIDEBAR, icon_name = "search_off", title = "No Results Found",
        variant = "compact" },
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
    local sidebar = ui.Item { width = SIDEBAR, height = H, side_header, search_node, side }
    local content = ui.Item { width = function() return area.width end, height = H, page_header, stack }
    layout_node, layout = widgets.overlay_split_view { id = "gallery-layout", width = W, height = H,
      sidebar = sidebar, sidebar_width = SIDEBAR, content = content,
      breakpoints = { 640, 960 }, title = "Adwaita Gallery", sidebar_name = "Pages", content_name = "Page" }
    local palette
    local function open_palette()
      if not palette then
        local cmds = {}
        for _, p in ipairs(pages.PAGES) do
          cmds[#cmds + 1] = { title = "Go to " .. p.title, icon = p.icon,
            on_run = function() state.page = p.key if nav then nav.go(p.key) end end }
        end
        for _, id in ipairs(SHOWN) do
          if installed[id] then
            cmds[#cmds + 1] = { title = "Switch Skin: " .. installed[id].name, icon = "palette",
              on_run = function() appearance.override { skin = id } end }
          end
        end
        cmds[#cmds + 1] = { title = "Theme: Light Mode", icon = "light_mode",
          on_run = function() style.set_color_scheme("force_light") end }
        cmds[#cmds + 1] = { title = "Theme: Dark Mode", icon = "dark_mode",
          on_run = function() style.set_color_scheme("force_dark") end }
        _, palette = composites.command_palette { id = "gallery-command-palette", root = layout_node,
          placeholder = "Jump to page or switch skin…", commands = cmds }
      end
      palette.open()
    end
    layout_node.shortcuts = { scope = "surface", ["ctrl+k"] = function() open_palette() return true end }
    pages.overlay(layout_node, open_palette)
    morf.effect("gallery.area", function()
      area.width = W() - (layout.t.collapsed and 0 or SIDEBAR)
      area.height = H() - HEADER
    end, { owner = layout_node })
    morf.effect("gallery.page.active", function()
      if pages.on_page then pages.on_page(state.page) end
    end, { owner = layout_node })
    toggle.visible = function() return layout.t.collapsed end
    if skins then skins.visible = function() return not layout.t.collapsed and area.width >= 420 end end
    -- For tests and scripting: the page shown, and going to one.
    morf.ipc["gallery-page"] = function(key)
      if key then state.page = key nav.go(key) end
      return state.page
    end
    morf.ipc["gallery-pages"] = function() return table.concat(ORDER, " ") end
    morf.ipc["gallery-skin"] = function() return appearance.get("skin") end
    morf.ipc["gallery-palette"] = function() open_palette() return true end
    return layout_node
  end,
}
