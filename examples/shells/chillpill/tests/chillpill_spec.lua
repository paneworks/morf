-- ChillPill (examples/shells/chillpill), loaded headless: every surface
-- built in its own skin and in pixel, then under a live switch to each
-- shipped skin; the launcher finding and starting an app; an OSD level;
-- a notification coming and going; the quick tiles.
--
--     MORF_SPEC_FILTER=chillpill_spec cargo test -p morf --test example_specs
local test = morf.test

local HERE = morf.paths.shell()
local INIT = HERE .. "/../shell/init.lua"

local APPEARANCE = morf.env("XDG_CONFIG_HOME") .. "/morf/appearance.json"

local function choose(skin)
  morf.fs.mkdir(morf.env("XDG_CONFIG_HOME") .. "/morf", { parents = true })
  morf.fs.write(APPEARANCE, '{ "skin": "' .. skin .. '" }')
end

-- Loads the shell with no appearance stated, so in its own skin, with no
-- Hyprland and (as every spec runs) no bus.
local function load()
  if morf.fs.exists(APPEARANCE) then morf.fs.remove(APPEARANCE) end
  for _, program in ipairs { "curl", "cliphist", "hyprctl", "brightnessctl" } do
    test.stub_run(program, { ok = false, code = 1 })
  end
  test.load(INIT, { size = { 1920, 1080 }, env = { HYPRLAND_INSTANCE_SIGNATURE = "" } })
  test.settle(800)
  test.eq(test.ipc("skin"), "chillpill", "its own skin")
end

local function shown(id)
  local node = test.find(id)
  return node ~= nil and node.visible and node.width > 0
end

local function problems()
  local out = {}
  for _, entry in ipairs(test.logs("warn")) do out[#out + 1] = tostring(entry.message or entry.text or entry) end
  return table.concat(out, "\n")
end

-- Opens each panel and keyboard surface in turn, checking what it shows.
local function every_surface(skin)
  test.truthy(shown("chillpill-pill"), skin .. ": the pill")
  test.truthy(shown("chillpill-workspaces"), skin .. ": the workspaces")
  test.truthy(shown("chillpill-clock"), skin .. ": the clock")
  test.eq(test.ipc("control"), "control", skin)
  test.settle(300)
  for _, id in ipairs { "chillpill-control", "chillpill-tile-wifi", "chillpill-tile-silent", "chillpill-tile-timer",
    "chillpill-tile-bluetooth", "chillpill-volume", "chillpill-history" } do
    test.truthy(shown(id), skin .. ": " .. id)
  end
  test.eq(test.ipc("dashboard"), "dashboard", skin)
  test.settle(300)
  test.truthy(shown("chillpill-dashboard"), skin .. ": the dashboard")
  test.truthy(shown("chillpill-calendar"), skin .. ": the calendar")
  test.falsy(shown("chillpill-control"), skin .. ": one panel at a time")
  test.ipc("close")
  for _, verb in ipairs { "launcher", "cliphist", "wallpapers" } do
    test.ipc(verb)
    test.settle(300)
    test.truthy(shown("chillpill-" .. verb .. "-query"), skin .. ": the " .. verb)
    test.ipc("close")
    test.settle(100)
  end
  test.ipc("osd", "volume", "40")
  test.settle(100)
  test.truthy(shown("chillpill-osd"), skin .. ": the OSD")
  test.settle(1500)
end

test.it("builds every surface in its own skin and in pixel", function()
  load()
  test.eq(test.ipc("skin"), "chillpill")
  every_surface("chillpill")
  choose("pixel")
  test.wait(function() return test.ipc("skin") == "pixel" end, 5000, "pixel")
  test.settle(1500)
  every_surface("pixel")
  test.eq(problems(), "", "warnings or errors were logged")
end)

test.it("follows a live switch to every shipped skin", function()
  load()
  for _, skin in ipairs { "adwaita", "material", "tsugumori", "base" } do
    choose(skin)
    test.wait(function() return test.ipc("skin") == skin end, 5000, skin)
    test.settle(1500)
    every_surface(skin)
  end
  test.eq(problems(), "", "warnings or errors were logged")
end)

test.it("finds an app as it is typed for and starts it", function()
  local apps = morf.env("XDG_DATA_HOME") .. "/applications"
  local marker = morf.env("XDG_DATA_HOME") .. "/chillpill-probe-ran"
  morf.fs.mkdir(apps, { parents = true })
  morf.fs.write(apps .. "/chillpill-probe.desktop", table.concat({ "[Desktop Entry]", "Type=Application",
    "Name=Chillpill Probe", "Comment=Leaves a mark", "Categories=Utility;",
    "Exec=touch " .. marker, "" }, "\n"))
  load()
  test.ipc("launcher")
  test.settle(300)
  local query = test.get("chillpill-launcher-query")
  test.click(query)
  test.type("chillpill pro", { surface = query.surface })
  test.settle(300)
  test.truthy(test.find("chillpill-launcher-result-1"), "the probe found")
  test.falsy(test.find("chillpill-launcher-result-2"), "nothing else found")
  test.key("Return", nil, { surface = query.surface })
  test.wait(function() return morf.fs.exists(marker) end, 5000, "the probe started")
  test.settle(300)
  test.falsy(shown("chillpill-launcher-query"), "the launcher closed")
end)

test.it("shows an OSD level for a moment", function()
  load()
  test.falsy(shown("chillpill-osd"))
  test.eq(test.ipc("osd", "brightness", "60"), "shown")
  test.settle(100)
  test.truthy(shown("chillpill-osd"), "shown")
  test.advance(1200)
  test.settle(300)
  test.falsy(shown("chillpill-osd"), "gone again")
end)

test.it("takes a notification in, lists it, and dismisses it", function()
  load()
  local key = test.ipc("notify", "Hello", "From the spec")
  test.settle(300)
  test.truthy(shown("chillpill-notes-note-" .. key), "the card under the pill")
  test.ipc("control")
  test.settle(300)
  test.truthy(shown("chillpill-history-note-1"), "listed in the control center")
  test.ipc("close")
  test.settle(100)
  test.click("chillpill-notes-close-" .. key)
  test.settle(500)
  test.falsy(test.find("chillpill-notes-note-" .. key), "the card gone")
  test.ipc("control")
  test.settle(300)
  test.falsy(test.find("chillpill-history-note-1"), "gone from the list")
end)

test.it("toggles the quick tiles", function()
  load()
  test.ipc("control")
  test.settle(300)
  test.click("chillpill-tile-silent")
  test.settle(100)
  local key = test.ipc("notify", "Quiet", "Not floated while silent")
  test.settle(300)
  test.falsy(test.find("chillpill-notes-note-" .. key), "silent holds the card back")
  test.truthy(shown("chillpill-history-note-1"), "but lists it")
  test.click("chillpill-tile-silent")
  test.settle(100)
  test.click("chillpill-tile-timer-detail")
  test.settle(300)
  test.truthy(shown("chillpill-timer-list"), "the timer's presets")
  test.click("chillpill-tile-timer")
  test.settle(100)
  test.advance(61000)
  test.settle(300)
  test.truthy(test.find({ text = "Time's up" }), "the timer ran out")
end)
