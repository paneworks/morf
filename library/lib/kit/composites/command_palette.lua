-- Modal searchable command palette (Ctrl+K style): fuzzy-filters commands,
-- shows icons and keyboard shortcut badges, and runs the chosen action.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local draw = require("lib.kit.draw")

local M = {}

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 500
  local H = spec.height or 380
  local commands = spec.commands or {}
  local query = morf.signal("kit.cmdpal.query." .. tostring(spec), "")
  local active = morf.signal("kit.cmdpal.active." .. tostring(spec), 1)
  local dialog

  local function filtered()
    local q = query:get():lower()
    local out = {}
    for _, cmd in ipairs(commands) do
      local hay = ((cmd.title or "") .. " " .. (cmd.subtitle or "") .. " " .. (cmd.section or "")):lower()
      if q == "" or hay:find(q, 1, true) then out[#out + 1] = cmd end
    end
    return out
  end

  local function run(cmd)
    if not cmd then return end
    if dialog then dialog.close() end
    if cmd.on_run then cmd.on_run(cmd) end
    if spec.on_activated then spec.on_activated(cmd) end
  end

  local search_entry, field = widgets.search_entry { id = spec.id and (spec.id .. "-search") or nil,
    x = 12, y = 12, width = W - 24, height = 38, icon = "search",
    placeholder = spec.placeholder or "Type a command…",
    on_edited = function(text) query:set(text or "") active:set(1) end,
    on_text_changed = function(text) query:set(text or "") active:set(1) end,
    on_accepted = function() run(filtered()[active:get()]) end,
    on_escape = function() if dialog then dialog.close() end end,
    on_key_pressed = function(_, _, _, _, name)
      if name == "Escape" then if dialog then dialog.close() end return true
      elseif name == "Down" then local n = #filtered() if n > 0 then active:set((active:get() % n) + 1) end return true
      elseif name == "Up" then local n = #filtered() if n > 0 then active:set(((active:get() - 2) % n) + 1) end return true
      elseif name == "Return" then run(filtered()[active:get()]) return true end
      return false
    end }

  local list_col = ui.Column { gap = 2, width = W - 24 }
  local rows = {}
  morf.effect("kit.cmdpal.rows." .. tostring(list_col), function()
    for _, r in ipairs(rows) do ui.destroy(r, true) end
    rows = {}
    local list = filtered()
    if #list == 0 then
      local empty = ui.Item { width = W - 24, height = 96,
        widgets.label { anchors = { center_in = true }, text = "No matching commands", variant = "dim" } }
      rows[1] = empty
      ui.reparent(empty, list_col)
      return
    end
    for i, cmd in ipairs(list) do
      local hovered = morf.signal("kit.cmdpal.row." .. i .. "." .. tostring(cmd), false)
      local row_props = { width = W - 24, height = 42, cursor = "pointer",
        accessible_role = "button", accessible_name = cmd.title or "",
        on_entered = function() hovered:set(true) active:set(i) end,
        on_exited = function() hovered:set(false) end,
        on_clicked = function() run(cmd) end,
        draw.surface { anchors = { fill = true }, size = "small",
          fill = function()
            local fg = tokens.color("window_fg")()
            if active:get() == i then return fg:alpha(0.11) end
            return hovered:get() and fg:alpha(0.06) or fg:alpha(0)
          end } }
      if cmd.icon then
        row_props[#row_props + 1] = widgets.image { icon = cmd.icon, pixel_size = 18, x = 12,
          anchors = { vertical_center = true }, color = tokens.color("window_fg", 0.8) }
      end
      row_props[#row_props + 1] = widgets.label { x = cmd.icon and 42 or 14, anchors = { vertical_center = true },
        width = W - (cmd.shortcut and 160 or 64), elide = "right", text = cmd.title or "" }
      if cmd.shortcut then
        row_props[#row_props + 1] = widgets.shortcut_label {
          anchors = { right = true, right_margin = 12, vertical_center = true },
          accelerator = cmd.shortcut }
      end
      local row = ui.MouseArea(row_props)
      rows[#rows + 1] = row
      ui.reparent(row, list_col)
    end
  end, { owner = list_col })

  local list_wrap = ui.Item { width = W - 24, height = function() return math.max(1, list_col.layout_height or 0) end, list_col }
  local scroller = widgets.scrolled_window { x = 12, y = 60, width = W - 24, height = H - 72, clip = true,
    scroll_policy_x = "never", list_wrap }

  local body = ui.Item { width = W, height = H,
    shortcuts = {
      Down = function()
        local n = #filtered()
        if n > 0 then active:set((active:get() % n) + 1) end
        return true
      end,
      Up = function()
        local n = #filtered()
        if n > 0 then active:set(((active:get() - 2) % n) + 1) end
        return true
      end,
      Return = function() run(filtered()[active:get()]) return true end,
      Escape = function() if dialog then dialog.close() end return true end,
    },
    search_entry,
    ui.Rect { x = 0, y = 58, width = W, height = tokens.hairline(), color = tokens.color("border") },
    scroller }

  dialog = widgets.dialog { id = spec.id, root = spec.root, title = spec.title or "Commands",
    width = W, height = H, content = body, focus_widget = field }

  local handle = {
    open = function() query:set("") active:set(1) if field then field.text = "" end dialog.open() end,
    close = function() dialog.close() end,
    is_open = function() return dialog.is_open() end,
  }
  return body, handle
end

return M
