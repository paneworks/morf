-- Shell control skins (card, tile, state ink, tabs, button, switch, slider,
-- icon) across every shipped skin package.
--
--     MORF_SPEC_FILTER=shell_controls_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local skin_pkg = require("lib.kit.skin_package")
  local base_kit = require("skins.base.kit")

  morf.ipc.check = function(id)
    local pkg = assert(skin_pkg.load(id), "missing skin " .. tostring(id))
    local kit = base_kit.make {
      variant = "dark",
      tokens = pkg.tokens,
      blend = pkg.blend,
      names = pkg.names,
      motion = next(pkg.motion or {}) and pkg.motion or nil,
      extend = pkg.draw,
      reduced_motion = true,
      name = "shell_test_" .. id,
      use = false,
    }
    local S = kit.skins
    local card = S.shell_card {}
    local tile = S.shell_tile { on = function() return true end }
    local ink_fn = S.shell_state_ink { on = function() return true end }
    local ink = ink_fn()
    local icon = S.shell_icon("wifi", 16, ink_fn)
    local fake_t = {
      width = 140, height = 36, current = 1, position = 0.65, visual_position = 0.65,
      checked = true, hovered = false, down = false, visual_focus = false, enabled = true,
    }
    local tabs = S.shell_tabs(fake_t, {
      width_of = 360, height = 54,
      items = {
        { key = "a", name = "Overview", icon = "dashboard" },
        { key = "b", name = "Sound", icon = "volume_up" },
      },
    })
    local btn = S.shell_button(fake_t, { label = "Primary", tone = "primary", width = 120, height = 36 })
    local sw = S.shell_switch(fake_t, { checked = true })
    local sl = S.shell_slider(fake_t, { width = 300, height = 38, icon = "volume_up" })
    assert(card and tile and icon and ink, "shell primitives")
    assert(tabs and tabs.indicator and tabs.item, "shell_tabs")
    assert(btn and btn.background and btn.content, "shell_button")
    assert(sw and sw.background, "shell_switch")
    assert(sl and sl.background and sl.fill and sl.handle, "shell_slider")
    local tab_item = tabs.item(1, { key = "a", name = "Overview", icon = "dashboard" }, {
      current = function() return true end,
      hovered = function() return false end,
    })
    assert(tab_item, "shell_tabs item")
    local function destroy_slots(slots)
      for _, v in pairs(slots) do
        if type(v) == "userdata" then ui.destroy(v, true) end
      end
    end
    for _, node in ipairs { card, tile, icon, tab_item } do
      if node then ui.destroy(node, true) end
    end
    destroy_slots(tabs)
    destroy_slots(btn)
    destroy_slots(sw)
    destroy_slots(sl)
    return id .. ":" .. tostring(ink:hex())
  end
]]

test.it("builds every shell control across all four shipped skins", function()
  test.load { source = HOST }
  test.settle(30)
  for _, id in ipairs { "adwaita", "pixel", "material", "tsugumori" } do
    local res = test.ipc("check", id)
    test.truthy(res:match("^" .. id .. ":#"), id .. " returned " .. tostring(res))
  end
end)
