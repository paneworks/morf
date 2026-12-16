-- Two tab views in one window, a bar over each, for a tab dragged from one
-- bar to the other under a live compositor (tabdrag.steps). The window is
-- the configuration's, so `morf ipc call tabs` reaches it: it reports both
-- views and how many windows were asked for.
local morf = require("morf")
local ui = require("morf.ui")
local app = require("lib.kit.app")
app.kit()
local composites = require("lib.kit.composites")
local widgets = require("lib.kit.widgets")

local W, BAR, PANE = 600, 40, 300
local asked = 0

local function pane(name, titles, y)
  local tabs = {}
  for i, title in ipairs(titles) do
    tabs[i] = { title = title, content = function()
      return ui.Rect { width = W, height = PANE - BAR - 20, color = "#80808040" }
    end }
  end
  local pages, view = widgets.tab_view { id = name, width = W, height = PANE - BAR - 20, tabs = tabs,
    on_create_window = function() asked = asked + 1 end }
  local bar = composites.tab_bar { id = name .. "-bar", view = view, width = W, height = BAR,
    expand_tabs = true, autohide = false }
  bar.y, pages.y = y, y + BAR
  return view, { bar, pages }
end

local top, top_nodes = pane("top", { "One", "Two", "Three" }, 0)
local bottom, bottom_nodes = pane("bottom", { "Four", "Five" }, PANE)

morf.ipc.tabs = function()
  return ("top %s [%d] | bottom %s [%d] | windows %d"):format(top.titles(), top.current() or 0,
    bottom.titles(), bottom.current() or 0, asked)
end

morf.surface.layer = "background"
morf.surface.width, morf.surface.height = 1, 1
morf.surface.exclusive_zone = 0
morf.surface.keyboard_focus = "none"
ui.Item { width = 1, height = 1 }

app.window {
  title = "tabdrag", app_id = "morf-tabdrag", width = W, height = 2 * PANE, decorated = false,
  build = function(win)
    return ui.Item { width = function() return win.width end, height = function() return win.height end,
      top_nodes[1], top_nodes[2], bottom_nodes[1], bottom_nodes[2] }
  end,
}
