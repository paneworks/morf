-- The Adwaita gallery (examples/apps/adwaita/app.lua) on the adwaita kit:
-- every page opens without an error in light, dark and high contrast, and
-- is drawn to a snapshot of each in tests/snapshots (skipped without a
-- GPU); its pages answer as the demo's do.
--
--     MORF_SPEC_FILTER=gallery_spec cargo test -p morf --test example_specs

local test = morf.test

local WINDOW = "toplevel:Adwaita Gallery"

local function load()
  test.load("../app.lua", { size = { 1280, 900 }, env = { MORF_SKIN = "adwaita" } })
  test.settle(1200)
end

local function pages() local out = {} for key in test.ipc("gallery-pages"):gmatch("%S+") do out[#out + 1] = key end return out end

local function errors()
  local out = {}
  for _, line in ipairs(test.logs("error")) do out[#out + 1] = tostring(line.message or line) end
  return table.concat(out, "\n")
end

local SCHEMES = {
  { "light", { color_scheme = "light", contrast = "none" } },
  { "dark", { color_scheme = "dark", contrast = "none" } },
  { "high_contrast", { color_scheme = "light", contrast = "high" } },
}

for _, scheme in ipairs(SCHEMES) do
  test.it("draws every page in " .. scheme[1]:gsub("_", " "), function()
    load()
    for name, value in pairs(scheme[2]) do test.prefer(name, value) end
    test.settle(300)
    for _, key in ipairs(pages()) do
      test.eq(test.ipc("gallery-page", key), key)
      test.settle(700)
      test.truthy(test.find { id = "gallery-" .. key, visible = true }, "the " .. key .. " page did not show")
      test.snapshot("adwaita-" .. scheme[1] .. "-" .. key .. ".png", { surface = WINDOW })
    end
    test.eq(errors(), "")
  end)
end

test.it("lays out every page in each skin with nothing to warn of", function()
  for _, skin in ipairs { "base", "adwaita", "pixel", "tsugumori", "material" } do
    test.load("../app.lua", { size = { 1280, 900 }, env = { MORF_SKIN = skin } })
    test.settle(1200)
    for _, key in ipairs(pages()) do
      test.ipc("gallery-page", key)
      test.settle(500)
    end
    local found = {}
    for _, line in ipairs(test.logs("warn")) do found[#found + 1] = skin .. ": " .. tostring(line.message or line) end
    for _, problem in ipairs(test.problems()) do found[#found + 1] = skin .. ": " .. problem end
    test.eq(table.concat(found, "\n"), "")
  end
end)

test.it("switches this window between the halo skins from the header", function()
  load()
  for _, id in ipairs { "tsugumori", "material", "pixel" } do
    test.click("gallery-skin-" .. id) test.settle(900)
    test.eq(test.ipc("gallery-skin"), id)
    test.truthy(test.find { id = "gallery-skins", visible = true }, "the switch did not come back after " .. id)
  end
  test.eq(errors(), "")
end)

test.it("keeps the page it shows across a skin switch", function()
  load()
  test.ipc("gallery-page", "buttons") test.settle(800)
  for _, id in ipairs { "pixel", "tsugumori", "material" } do
    test.click("gallery-skin-" .. id) test.settle(900)
    test.truthy(test.find { id = "gallery-buttons", visible = true }, "the buttons page went away after " .. id)
    test.falsy(test.find { id = "gallery-welcome", visible = true }, "the welcome page came back after " .. id)
  end
  test.eq(errors(), "")
end)

test.it("goes to a page from the sidebar", function()
  load()
  test.click("gallery-sidebar-item-buttons") test.settle(800)
  test.eq(test.ipc("gallery-page"), "buttons")
end)

test.it("finds a page by the sidebar's search", function()
  load()
  test.click("gallery-search-toggle") test.settle(300)
  test.type("avat") test.settle(400)
  test.eq(test.find { id = "gallery-sidebar-item-buttons", visible = true }, nil, "the filter leaves other pages out")
  test.click("gallery-sidebar-item-avatar") test.settle(800)
  test.eq(test.ipc("gallery-page"), "avatar")
  test.truthy(test.find { id = "gallery-avatar", visible = true })
end)

test.it("sets the banner from the rows under it", function()
  load()
  test.ipc("gallery-page", "banners") test.settle(800)
  test.truthy(test.find { id = "gallery-banner-button", visible = true }, "the banner's button shows")
  test.click("gallery-banner-with-button") test.settle(400)
  test.eq(test.find { id = "gallery-banner-button", visible = true }, nil, "the switch hides the button")
  test.click("gallery-banner-with-button") test.settle(400)
  test.click("gallery-banner-suggested-switch") test.settle(400)
  test.truthy(test.find { id = "gallery-banner-button", visible = true }, "a suggested button shows")
  test.click("gallery-banner-shown-switch") test.settle(900)
  local strip = test.find { id = "gallery-banner" }
  test.truthy(strip == nil or (strip.height or 0) < 2, "the banner folds away")
end)

local function spin_up(id)
  local s = test.get(id)
  test.click(s.x + s.width - 15, s.y + s.height / 2, { surface = "toplevel:Adwaita Gallery" })
end

test.it("clamps its page by the rows on it", function()
  load()
  test.ipc("gallery-page", "clamp") test.settle(800)
  test.near(test.get("gallery-clamp-box").width, 400, 1)
  spin_up("gallery-clamp-max-value") test.settle(600)
  test.near(test.get("gallery-clamp-box").width, 410, 1, "a wider maximum widens the page")
end)

test.it("removes and adds the wrap box's tags", function()
  load()
  test.ipc("gallery-page", "wrap_box") test.settle(800)
  test.truthy(test.find { text = "Lorem", visible = true })
  test.click("gallery-wrap-close-1") test.settle(600)
  test.falsy(test.find { text = "Lorem", visible = true }, "the tag closed")
  test.click("gallery-wrap-add") test.settle(600)
  test.truthy(test.find { text = "Eiusmod", visible = true }, "a tag was added")
end)

test.it("sizes the avatar from its spin row", function()
  load()
  test.ipc("gallery-page", "avatar") test.settle(800)
  test.near(test.get("gallery-avatar-image").width, 128, 0.5)
  spin_up("gallery-avatar-size-value") test.settle(600)
  test.near(test.get("gallery-avatar-image").width, 136, 0.5)
end)

test.it("opens the style classes in a dialog", function()
  load()
  test.ipc("gallery-page", "styles") test.settle(800)
  test.click("gallery-open-styles") test.settle(800)
  test.truthy(test.find { text = "Title 1", visible = true })
  test.click("gallery-styles-close") test.settle(800)
  test.falsy(test.find { text = "Title 1", visible = true })
end)

test.it("pushes the navigation view's pages", function()
  load()
  test.ipc("gallery-page", "navigation_view") test.settle(800)
  test.click("gallery-open-navigation") test.settle(800)
  test.click("gallery-nav-second") test.settle(800)
  test.truthy(test.find { id = "gallery-nav-third", visible = true }, "the second page did not open")
  test.truthy(test.find { text = "Page 2", visible = true }, "the header shows the page's title")
  test.click("gallery-navigation-demo-header-back") test.settle(800)
  test.truthy(test.find { id = "gallery-nav-second", visible = true }, "the back button pops the page")
  test.truthy(test.find { text = "Page 1", visible = true })
end)

test.it("opens the main menu over a plate as large as its rows", function()
  load()
  test.click("gallery-style-button") test.settle(600)
  local popup
  for _, s in ipairs(test.surfaces()) do if s.kind == "popup" and s.visible then popup = s end end
  test.truthy(popup, "the menu did not open")
  local row = test.find("gallery-style-item-1")
  test.truthy(popup.width >= row.width and popup.height >= 5 * row.height, popup.width .. "x" .. popup.height)
  local frame = test.frame { surface = popup.label }
  if not frame then return end
  -- Just inside its left edge, past the room round it for the shadow.
  test.eq(frame.pixel(19, math.floor(popup.height / 2)), "#ffffffff")
end)

test.it("reveals a passphrase, titles a text view, fills the paned view", function()
  test.load("../app.lua", { size = { 1280, 1500 }, env = { MORF_SKIN = "adwaita" } })
  test.settle(1200)
  test.resize_window(WINDOW, 1000, 1400)
  test.ipc("gallery-page", "controls") test.settle(700)
  test.click { text = "visibility" } test.settle(300)
  test.truthy(test.find { text = "visibility_off", visible = true }, "the passphrase was not revealed")
  local title = test.get { text = "Notes" }
  local text = test.get { text = "Multi-line text editor with clean focus ring." }
  test.truthy(title.y + title.height <= text.y, "a text view's title lies over its text")
  test.ipc("gallery-page", "data_views") test.settle(700)
  local tree, paned = test.get("gallery-tree"), test.get("gallery-paned")
  test.truthy(tree.width > 100 and tree.height == paned.height, tree.width .. "x" .. tree.height)
end)

test.it("walks the carousel page to its settings and back", function()
  load()
  test.ipc("gallery-page", "carousel") test.settle(800)
  test.click("gallery-carousel-dot-2") test.settle(900)
  test.click("gallery-carousel-indicator") test.settle(400)
  test.truthy(test.find { id = "gallery-carousel-indicator-drop", visible = true })
end)

test.it("opens the alert and closes it with its close response", function()
  load()
  test.ipc("gallery-page", "alert_dialog") test.settle(800)
  test.click("gallery-open-alert") test.settle(600)
  test.truthy(test.find { id = "gallery-alert-response-save", visible = true }, "the alert did not open")
  test.key("Escape") test.settle(600)
  test.falsy(test.find { id = "gallery-alert-response-save", visible = true })
end)

test.it("shows a toast", function()
  load()
  test.ipc("gallery-page", "toasts") test.settle(800)
  test.click("gallery-toast-simple") test.settle(600)
  test.truthy(test.find { text = "Simple Toast", visible = true, role = "status" }
    or #test.find_all { text = "Simple Toast", visible = true } > 1, "no toast")
  test.click("gallery-toast-undo") test.settle(600)
  test.falsy(test.find { text = "‘Lorem Ipsum’ deleted (1)", visible = true }, "a normal toast waits its turn")
  test.click("gallery-toast-dismiss") test.settle(900)
  test.falsy(test.find { text = "‘Lorem Ipsum’ deleted (1)", visible = true }, "dismiss all left a toast")
  test.click("gallery-toast-undo") test.settle(600)
  test.truthy(test.find { text = "‘Lorem Ipsum’ deleted (2)", visible = true }, "no toast with an action")
end)

test.it("expands the speed dial FAB and switches tools on the floating page", function()
  load()
  test.ipc("gallery-page", "floating") test.settle(600)
  test.click("gallery-speed-dial") test.settle(300)
  test.truthy(test.find { id = "gallery-dial-doc", visible = true }, "speed dial actions did not expand")
  test.snapshot("adwaita-dark-floating-dial.png", { surface = WINDOW })
  test.click("gallery-dial-doc") test.settle(300)
  test.truthy(test.find { text = "Created Document", visible = true })
  test.eq(errors(), "")
end)

test.it("opens the command palette and jumps to infinite canvas", function()
  load()
  test.prefer("color_scheme", "dark") test.settle(200)
  test.ipc("gallery-page", "floating") test.settle(600)
  test.click("gallery-fab-normal") test.settle(200)
  test.key("k", { "ctrl" }) test.settle(400)
  test.truthy(test.find { id = "gallery-command-palette-search", visible = true }, "Ctrl+K did not open command palette")
  test.snapshot("adwaita-dark-command-palette.png", { surface = WINDOW })
  test.key("Escape") test.settle(400)
  test.falsy(test.find { id = "gallery-command-palette-search", visible = true }, "command palette did not close on Escape")
  test.key("k", { "ctrl" }) test.settle(400)
  test.type("Infinite") test.settle(200)
  test.key("Return") test.settle(600)
  test.eq(test.ipc("gallery-page"), "infinite_canvas", "command palette did not jump to infinite_canvas")
  test.truthy(test.find { id = "gallery-infinite-canvas-minimap", visible = true }, "infinite canvas minimap missing")
  test.click("gallery-infinite-canvas-fab") test.settle(300)
  test.snapshot("adwaita-dark-infinite-canvas-fab.png", { surface = WINDOW })
  test.eq(errors(), "")
end)

test.it("opens popover and alert dialog cleanly without SDF artifacts", function()
  load()
  test.prefer("color_scheme", "dark") test.settle(200)
  test.ipc("gallery-page", "alert_dialog") test.settle(600)
  test.click("gallery-open-alert") test.settle(400)
  test.snapshot("adwaita-dark-alert-open.png", { surface = WINDOW })
  test.key("Escape") test.settle(400)
  test.ipc("gallery-page", "popovers") test.settle(600)
  test.click("gallery-popover-demo-button") test.settle(400)
  test.snapshot("adwaita-dark-popover-open.png", { surface = WINDOW })
  test.eq(errors(), "")
end)

test.it("renders canvases and floating UI cleanly across pixel, tsugumori, and material", function()
  load()
  for _, id in ipairs { "pixel", "tsugumori", "material" } do
    test.click("gallery-skin-" .. id) test.settle(800)
    test.ipc("gallery-page", "floating") test.settle(600)
    test.snapshot(id .. "-dark-floating.png", { surface = WINDOW })
    test.ipc("gallery-page", "infinite_canvas") test.settle(600)
    test.snapshot(id .. "-dark-infinite_canvas.png", { surface = WINDOW })
    test.ipc("gallery-page", "charts") test.settle(600)
    test.snapshot(id .. "-dark-charts.png", { surface = WINDOW })
    test.ipc("gallery-page", "dock_kanban") test.settle(600)
    test.snapshot(id .. "-dark-dock_kanban.png", { surface = WINDOW })
  end
  test.eq(errors(), "")
end)

test.it("opens the side sheet, menu bar, and steps through studio canvases and kanban", function()
  load()
  test.prefer("color_scheme", "dark") test.settle(200)
  test.ipc("gallery-page", "menus_sheets") test.settle(500)
  test.click("gallery-open-side-sheet") test.settle(300)
  test.truthy(test.find { id = "gallery-side-sheet-panel", visible = true }, "side sheet did not open")
  test.snapshot("adwaita-dark-side-sheet-open.png", { surface = WINDOW })
  test.key("Escape") test.settle(300)
  test.falsy(test.find { id = "gallery-side-sheet-panel", visible = true }, "side sheet did not close on Escape")

  test.ipc("gallery-page", "studio_canvases") test.settle(500)
  for i, name in ipairs { "whiteboard", "diagram", "image_viewer", "timeline_track", "drawing_board" } do
    test.click("gallery-studio-tab-" .. i) test.settle(400)
    test.snapshot("adwaita-dark-studio-" .. name .. ".png", { surface = WINDOW })
  end

  test.ipc("gallery-page", "dock_kanban") test.settle(500)
  test.click("gallery-workspace-tab-3") test.settle(400)
  test.snapshot("adwaita-dark-kanban.png", { surface = WINDOW })
  test.click("gallery-kanban-right-1-1") test.settle(250)
  test.click("gallery-workspace-tab-2") test.settle(400)
  test.snapshot("adwaita-dark-shelf-dock.png", { surface = WINDOW })
  test.eq(errors(), "")
end)
