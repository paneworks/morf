-- The Adwaita gallery (examples/apps/adwaita/app.lua) on the adwaita kit:
-- every page opens without an error in light, dark and high contrast, and
-- is drawn to a snapshot of each (`--snapshots DIR`; skipped without a
-- GPU); its pages answer as the demo's do.
--
--     morf test --no-dbus examples/apps/adwaita/tests/gallery_spec.lua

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

test.it("pushes the navigation view's pages", function()
  load()
  test.ipc("gallery-page", "navigation_view") test.settle(800)
  test.click("gallery-nav-second") test.settle(800)
  test.truthy(test.find { id = "gallery-nav-third", visible = true }, "the second page did not open")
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
  test.truthy(test.find { text = "A simple toast", visible = true }, "no toast")
end)
