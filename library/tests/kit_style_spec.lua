-- The style manager (lib.kit.style, morf-kit's style.rs): the scheme an
-- application asks for against the desktop's, the named accents and their
-- standalone form, and the default kit's skins following both live.
--
--     morf test --no-dbus library/tests/kit_style_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local style = require("lib.kit.style")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local hex = function(c) return c:hex() end
  ui.Item { width = 400, height = 200,
    ui.Rect { id = "ground", width = 100, height = 100, color = kit.tokens.colors.window_bg },
    w.button { id = "go", x = 120, label = "Go", variant = "suggested" } }
  morf.ipc.scheme = function(name) style.set_color_scheme(name) return style.dark(), style.variant() end
  morf.ipc.ground = function() return hex(kit.tokens.colors.window_bg()) end
  morf.ipc.luma = function() return kit.tokens.colors.window_bg():luminance() end
  morf.ipc.hue = function() return (kit.tokens.colors.accent_bg():hct()) end
  morf.ipc.legible = function() return kit.tokens.colors.accent():contrast(kit.tokens.colors.window_bg()) >= 4.5 end
  morf.ipc.accent = function() return style.accent(), hex(kit.tokens.colors.accent_bg()), hex(kit.tokens.colors.accent()) end
  morf.ipc.choose = function(name) style.set_accent(name ~= "" and name or nil) return style.accent() end
  morf.ipc.standalone = function(name, dark) return hex(style.rgba_to_standalone(style.accent_color(name), dark)) end
  morf.ipc.bad = function() return pcall(style.set_color_scheme, "sepia") end
  morf.ipc.animations = function() return style.enable_animations() end
]]

local function load() test.load { source = HOST, size = { 400, 200 } } test.settle(50) end

test.it("resolves each scheme against the desktop's preference", function()
  load()
  test.prefer("color_scheme", "dark")
  test.eq(test.ipc("scheme", "default"), true)
  test.eq(test.ipc("scheme", "force_light"), false)
  test.prefer("color_scheme", "light")
  test.eq(test.ipc("scheme", "prefer_dark"), false)
  test.eq(test.ipc("scheme", "force_dark"), true)
  test.prefer("color_scheme", "none")
  test.eq(test.ipc("scheme", "prefer_dark"), true)
  test.prefer("contrast", "high")
  test.eq(select(2, test.ipc("scheme", "default")), "high_contrast")
  test.eq(test.ipc("bad"), false)
end)

test.it("rebuilds the default kit's skins when the desktop turns dark", function()
  load()
  local light = test.ipc("ground")
  test.eq(test.ipc("luma") > 0.5, true)
  test.prefer("color_scheme", "dark")
  test.settle(50)
  test.eq(test.ipc("luma") < 0.1, true)
  test.ipc("scheme", "force_light")
  test.settle(50)
  test.eq(test.ipc("ground"), light)
end)

test.it("takes the desktop's accent as the nearest named one, unless one is chosen", function()
  load()
  test.eq(test.ipc("accent"), "blue")
  test.prefer("accent_color", "#2ec27e")
  local name, bg, fg = test.ipc("accent")
  test.eq(name, "green")
  local hue = test.ipc("hue")
  test.eq(hue > 100 and hue < 160, true)
  test.eq(type(fg) == "string" and type(bg) == "string", true)
  test.eq(test.ipc("legible"), true)
  test.eq(test.ipc("choose", "purple"), "purple")
  hue = test.ipc("hue")
  test.eq(hue > 280 and hue < 340, true)
  test.eq(test.ipc("choose", ""), "green")
end)

test.it("gives libadwaita's standalone accent on light and dark", function()
  load()
  test.eq(test.ipc("standalone", "blue", false), "#0461be")
  test.eq(test.ipc("standalone", "blue", true), "#81d0ff")
end)

test.it("reports animations off when motion is reduced", function()
  load()
  test.eq(test.ipc("animations"), true)
  test.prefer("reduced_motion", true)
  test.eq(test.ipc("animations"), false)
end)
