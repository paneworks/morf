-- Skins: the shipped skins side by side, after halo's Theme page -- pick
-- one and everything restyles live; pick a scheme or an accent hue.
--
--     morf::App::new().ui_file("examples/apps/skins/app.lua").run()
local ui = require("morf.ui")
local app = require("lib.kit.app")
app.kit()
local tokens = require("lib.kit.tokens")
local page = require("page")

app.application {
  title = "Skins", app_id = "dev.morf.Skins", width = 1320, height = 860, minimum_width = 720, minimum_height = 480,
  rebuild_on_switch = true,
  build = function(win)
    local header = require("lib.kit.widgets").header_bar { id = "skins-header", width = function() return win.width end,
      height = 51, window = win, title = "Skins" }
    local body, height = page.build(1320)
    local scroll = require("lib.kit.widgets").scrolled_window { y = 51, width = function() return win.width end,
      height = function() return win.height - 51 end, clip = true, ui.Item { width = 1320, height = height + 40, body } }
    body.y = 20
    page.ipc()
    return ui.Rect { width = function() return win.width end, height = function() return win.height end,
      color = tokens.role("surface"), header, scroll }
  end,
}
