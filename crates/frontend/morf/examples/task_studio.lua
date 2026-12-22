-- Declarative Lua UI DSL embedded inside the Rust `task_studio` example.
-- Calls directly into the native Rust `store` module and observes live
-- shared signals pushed from Rust background threads.
local morf = require("morf")
local ui = require("morf.ui")
local app = require("lib.kit.app")
app.kit()
local appearance = require("lib.kit.appearance")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local props = require("lib.kit.props")
local store = require("store")

local uptime = morf.shared("uptime", "0s")
local rev = morf.shared("store.rev", 0)

local SKINS = { "adwaita", "pixel", "tsugumori", "material" }

app.application {
  title = "Morf Rust + Lua Task Studio",
  app_id = "dev.morf.TaskStudio",
  width = 820,
  height = 560,
  rebuild_on_switch = true,
  build = function(win)
    local function W() return win.width end
    local function H() return win.height end
    local HEADER = tokens.space("header_height") or 47
    local skin_toggles = {}
    for _, id in ipairs(SKINS) do
      skin_toggles[#skin_toggles + 1] = widgets.toggle { name = id, label = id:sub(1, 1):upper() .. id:sub(2) }
    end
    local skins = widgets.toggle_group {
      height = 32, homogeneous = false, toggles = skin_toggles,
      active_name = function() return appearance.get("skin") end,
      on_active_changed = function(_, name)
        if name and name ~= appearance.get("skin") then appearance.override { skin = name } end
      end,
    }
    local header = widgets.header_bar {
      width = W, height = HEADER, window = win, variant = "flat", title = "Task Studio",
      start = { widgets.badge { text = function() return "Rust " .. tostring(uptime:get()) end, tone = "accent" } },
      ["end"] = { skins },
    }

    local input_node, input
    local function submit()
      if not input then return end
      local txt = tostring(input.text or ""):gsub("^%s+", ""):gsub("%s+$", "")
      if txt == "" then return end
      store.add(txt)
      input.text = ""
    end

    local add = widgets.button { id = "task-add", label = "Add Task", icon = "add", variant = "suggested", height = 38,
      on_clicked = submit }
    input_node, input = widgets.entry {
      id = "task-input", height = 38,
      width = function() return math.max(160, W() - 74 - (add.layout_width or 114)) end,
      placeholder = "Add a task handled by Rust…", on_accepted = submit,
    }

    local list_col = ui.Column { gap = 8, width = function() return math.max(200, W() - 64) end }
    local built = {}
    local function rebuild()
      rev:get()
      props.untracked(function()
        for _, n in ipairs(built) do ui.destroy(n, true) end
        built = {}
        local items = store.list()
        for _, item in ipairs(items) do
          local row = ui.Rect {
            width = function() return math.max(200, W() - 64) end, height = 48,
            radius = function() return tokens.shape("card_radius") or 12 end,
            color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
            widgets.check_button {
              x = 12, anchors = { vertical_center = true },
              width = function() return math.max(120, W() - 128) end, height = 28,
              label = item.title, checked = item.done,
              on_toggled = function() store.toggle(item.id) end,
            },
            widgets.button {
              icon = "delete", variant = "flat circular", width = 30, height = 30,
              anchors = { right = true, right_margin = 10, vertical_center = true },
              accessible_name = "Delete task",
              on_clicked = function() store.remove(item.id) end,
            },
          }
          built[#built + 1] = row
          ui.reparent(row, list_col)
        end
      end)
    end

    local ring = widgets.progress_ring {
      size = 64, tone = "success",
      value = function()
        rev:get()
        local stats = store.stats()
        return stats.total > 0 and (stats.done / stats.total) or 0
      end,
    }

    local content = ui.Column {
      x = 32, y = HEADER + 20, gap = 16, width = function() return math.max(200, W() - 64) end,
      ui.Row { gap = 14, align = "center",
        ring,
        ui.Column { gap = 2,
          widgets.label { text = "Rust Backend + Lua UI DSL", variant = "title_4" },
          widgets.label {
            text = function()
              rev:get()
              local stats = store.stats()
              return ("%d of %d tasks completed · live uptime %s"):format(stats.done, stats.total, tostring(uptime:get()))
            end,
            variant = "caption dim",
          } } },
      ui.Row { gap = 10, align = "center",
        input_node, add },
      list_col,
    }

    local root = ui.Rect {
      width = W, height = H, color = tokens.color("window_bg"),
      header,
      ui.Rect { x = 0, y = HEADER - 1, width = W, height = 1, color = tokens.color("border") },
      content,
    }
    morf.effect("task_studio.list", rebuild, { owner = root })
    return root
  end,
}
