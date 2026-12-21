-- The adwaita kit (lib.kit.skins.adwaita): libadwaita 1.10's stylesheet
-- values as its tokens, its standalone tones derived in Oklab, its inks
-- mixed as GTK mixes them (`blend = "srgb"`), the default kit's skins
-- fading those inks by their own alpha, and AdwAvatar's colour classes
-- and initials.
--
--     MORF_SPEC_FILTER=kit_adwaita_skin_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  morf.surface.width, morf.surface.height = 600, 400
  local adwaita = require("lib.kit.skins.adwaita")
  local kit = adwaita.make { variant = "light" }
  package.loaded.kit = kit
  morf.surface.blend = kit.blend
  local w = require("lib.kit.widgets")
  local P = kit.theme.P
  local function hex(c) return c:hex() end
  morf.ipc.color = function(variant, name) return hex(adwaita.palette(variant)[name]) end
  morf.ipc.alpha = function(variant, name) return adwaita.palette(variant)[name].a end
  morf.ipc.standalone = function(variant, name)
    local p = adwaita.palette(variant)
    return p[name]:hex() == require("lib.kit.style").rgba_to_standalone(p[name .. "_bg"], p.dark):hex()
  end
  morf.ipc.brighter = function(variant, name)
    local p = adwaita.palette(variant)
    return p[name]:luminance() > p[name .. "_bg"]:luminance()
  end
  morf.ipc.radius = function(name) return kit.theme.radius[name] end
  morf.ipc.type = function(name) return kit.tokens.type[name].size end
  morf.ipc.blend = function() return kit.blend end
  morf.ipc.teal = function() return hex(adwaita.palette("light", "teal").accent_bg) end
  local avatars, names = {}, { "Ada Lovelace", "Grace Hopper", "Linus", "John Ronald Tolkien", "" }
  for i, name in ipairs(names) do
    avatars[#avatars + 1] = w.avatar { id = "av" .. i, x = 20 + (i - 1) * 60, y = 300, size = 48, text = name }
  end
  local loading = w.status_page { id = "status", x = 300, y = 80, width = 260, height = 200, title = "Loading",
    paintable = w.spinner_paintable { id = "paintable", size = 48 } }
  local function stop_hex(s)
    if type(s) == "table" and s.hex == nil then s = s.color or s[1] end
    if type(s) == "string" then s = morf.color(s) end
    return s:hex()
  end
  morf.ipc.stops = function(i)
    local c = kit.draw.avatar_colors[kit.draw.avatar_color(names[i])]
    return stop_hex(c[1]) .. " " .. stop_hex(c[2])
  end
  return ui.Rect { width = 600, height = 400, color = function() return P().window_bg end,
    ui.Rect { x = 10, y = 10, width = 100, height = 60, color = function() return P().window_fg end },
    loading, table.unpack(avatars) }
]]

local function load() test.load { source = HOST, size = { 600, 400 } } test.settle(100) end

test.it("holds the stylesheet's colours, radii and type scale", function()
  load()
  test.eq(test.ipc("color", "light", "window_bg"), "#fafafb")
  test.eq(test.ipc("color", "light", "view_fg"), "#000006cc")
  test.eq(test.ipc("color", "dark", "window_bg"), "#222226")
  test.eq(test.ipc("color", "dark", "card_bg"), "#ffffff14")
  test.eq(test.ipc("color", "dark", "destructive_bg"), "#c01c28")
  test.eq(test.ipc("radius", "small"), 9)
  test.eq(test.ipc("radius", "large"), 12)
  test.eq(test.ipc("radius", "popover"), 15)
  test.eq(test.ipc("radius", "alert"), 18)
  test.eq(test.ipc("type", "title_1"), 26.55)
  test.eq(test.ipc("type", "caption"), 12.03)
end)

test.it("derives each standalone tone from its ground, and takes a named accent", function()
  load()
  for _, name in ipairs { "accent", "destructive", "success", "warning", "error" } do
    test.truthy(test.ipc("standalone", "light", name), name .. " in light")
    test.truthy(test.ipc("standalone", "dark", name), name .. " in dark")
  end
  test.falsy(test.ipc("brighter", "light", "accent"), "light: darker than its ground")
  test.truthy(test.ipc("brighter", "dark", "accent"), "dark: lighter than its ground")
  test.eq(test.ipc("alpha", "light", "focus"), 0.5, "the focus ring is the accent at half alpha")
  test.eq(test.ipc("alpha", "high_contrast", "focus"), 0.8)
  test.truthy(test.ipc("teal") ~= test.ipc("color", "light", "accent_bg"), "a named accent's ground")
end)

test.it("mixes its translucent inks as GTK does", function()
  load()
  test.eq(test.ipc("blend"), "srgb")
  local frame, why = test.frame()
  if not frame then test.note("no GPU: " .. tostring(why)) return end
  test.eq(frame.pixel(40, 40), "#323237ff", "80% ink over #fafafb, mixed in sRGB")
end)

test.it("gives an avatar AdwAvatar's colour class and initials", function()
  load()
  test.eq(test.ipc("stops", 1), "#9e91e8 #7a59ca", "Ada Lovelace: class 11")
  test.eq(test.ipc("stops", 2), "#ffcb62 #d68400", "Grace Hopper: class 6")
  test.eq(test.ipc("stops", 3), "#be916d #785336", "Linus: class 13")
  test.contains(test.text_of(test.get("av1")), "AL")
  test.contains(test.text_of(test.get("av4")), "JT", "the first letter and the one after the last space")
  test.contains(test.text_of(test.get("av5")), "person", "no name: the icon")
end)

test.it("draws a spinner as a picture in a status page", function()
  load()
  local status, paintable = test.get("status"), test.get("paintable")
  test.truthy(paintable.y > status.y and paintable.y < status.y + status.height / 2, "where the icon goes")
end)

-- Counts the fields that blend and the shapes that join smoothly: liquid.
local LIQUID = [[
    local liquid, Sdf, SdfShape = 0, ui.Sdf, ui.SdfShape
    ui.Sdf = function(props)
      if props.blend ~= nil and props.blend ~= 0 then liquid = liquid + 1 end
      return Sdf(props)
    end
    ui.SdfShape = function(props)
      if tostring(props.operation or ""):find("^smooth") then liquid = liquid + 1 end
      return SdfShape(props)
    end
    morf.ipc.liquid = function() return liquid end
]]

test.it("runs a clean pill pulse along a busy progress bar without liquid and fills an idle one", function()
  test.load { size = { 400, 100 }, source = [[
    local ui = require("morf.ui")
  ]] .. LIQUID .. [[
    package.loaded.kit = require("lib.kit.skins.adwaita").make { variant = "light" }
    local w = require("lib.kit.widgets")
    local busy = morf.signal("busy", true)
    morf.ipc.busy = function(v) busy:set(v == "1") end
    return ui.Item { width = 400, height = 100,
      w.progress_bar { id = "bar", x = 20, y = 40, width = 300, fraction = 0.5, pulse = function() return busy:get() end } }
  ]] }
  test.settle(400)
  test.truthy(test.get({ id = "bar-pulse" }).visible, "the pulse lane shows")
  test.eq(test.ipc("liquid"), 0, "adwaita progress pulse avoids liquid SDF")
  test.near(test.get({ id = "bar-fill" }).width, 0, 0.5, "no fraction while busy")
  test.ipc("busy", "0") test.settle(400)
  test.eq(test.get({ id = "bar-pulse" }).visible, false)
  test.near(test.get({ id = "bar-fill" }).width, 150, 1)
end)

test.it("uses subtle non-liquid motion across core adwaita controls", function()
  test.load { size = { 500, 260 }, source = [[
    local ui = require("morf.ui")
  ]] .. LIQUID .. [[
    package.loaded.kit = require("lib.kit.skins.adwaita").make { variant = "dark" }
    local w = require("lib.kit.widgets")
    local checked = morf.signal("checked", false)
    return ui.Column { x = 16, y = 16, gap = 12,
      w.button { id = "btn", label = "Save", variant = "suggested" },
      w.switch { id = "sw", checked = function() return checked:get() end, on_toggled = function(v) checked:set(v) end },
      w.check_button { id = "chk", label = "Remember", checked = function() return checked:get() end,
        on_toggled = function(v) checked:set(v) end },
      w.entry { id = "ent", width = 220, height = 36, placeholder = "Name" },
      w.spinner { id = "sp", size = 24 },
      (w.toggle_group { id = "tg", toggles = { w.toggle { name = "a", label = "A" }, w.toggle { name = "b", label = "B" } } }),
    }
  ]] }
  test.settle(200)
  test.click("btn")
  test.click("sw")
  test.click("chk")
  test.click("ent")
  test.settle(250)
  test.eq(test.ipc("liquid"), 0, "adwaita controls should not blend liquid SDF")
end)

test.it("cuts a closing revealer's content away from below, and pours a banner", function()
  test.load { size = { 300, 200 }, source = [[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.adwaita").make { variant = "light" }
    local w = require("lib.kit.widgets")
    local composites = require("lib.kit.composites")
    local open = morf.signal("open", true)
    morf.ipc.open = function(v) open:set(v == "1") end
    local banner = composites.banner { id = "bn", width = 280, title = "Offline",
      revealed = function() return open:get() end }
    banner.x, banner.y = 10, 120
    return ui.Rect { width = 300, height = 200, color = "#ffffff",
      w.revealer { id = "rv", x = 10, y = 10, width = 280, expanded = function() return open:get() end,
        content = ui.Rect { width = 280, height = 80, color = "#ff0000" } },
      banner }
  ]] }
  test.settle(400)
  test.ipc("open", "0") test.advance(48)
  local box = test.get({ id = "rv" })
  test.truthy(box.height > 10 and box.height < 79, "still closing")
  local frame = test.frame()
  if frame then
    local red = frame.region { x = 20, y = 12, width = 40, height = 4 }.mean
    test.truthy(red:sub(2, 3) ~= "ff" or red:sub(4, 5) ~= "ff", "the top of the content still shows")
  end
  test.settle(600)
  test.truthy(test.get({ id = "bn" }).height < 1, "the banner has gone")
  test.ipc("open", "1") test.settle(600)
  test.near(test.get({ id = "bn" }).height, 46, 0.5)
end)
