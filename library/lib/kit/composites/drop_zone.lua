-- A drop zone: a dashed area to drop or browse for files, and the files
-- taken so far as removable chips under it -- a press (the Press
-- archetype) that browses.
--
--     local node, zone = composites.drop_zone { width = 420,
--       on_browse = function(add) add("report.pdf") end, on_files_changed = function(files) end }
--
-- A press, Space or Return calls `on_browse(add)`, which adds what it
-- found with `add(name)`; a chip's remove button, or Delete on it, takes
-- a file out. `on_files_changed(files)` hears each change. `title`,
-- `subtitle`, `icon`, `files`. The handle: `get_files()`, `add(name)`,
-- `remove(index)`. Ids: `<id>`.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local chip = require("lib.kit.composites.chip").make
local tokens = require("lib.kit.tokens")
local draw = require("lib.kit.draw")
local style = require("lib.kit.style")
local control = require("lib.kit.control")
local props = require("lib.kit.props")
local read = props.read

local M = {}

function M.make(spec)
  spec = spec or {}
  local W = spec.width or 420
  local H = spec.height or 154
  local init_files = {}
  for i, f in ipairs(spec.files or {}) do init_files[i] = f end
  local files_sig = morf.signal("kit.drop_zone.files." .. tostring(spec), init_files)
  local rev = morf.signal("kit.drop_zone.rev." .. tostring(spec), 0)

  local function add_file(name)
    local cur = files_sig:get()
    local next_f = {}
    for i, f in ipairs(cur) do next_f[i] = f end
    next_f[#next_f + 1] = name
    files_sig:set(next_f)
    rev:set(rev:get() + 1)
    if spec.on_files_changed then spec.on_files_changed(next_f) end
  end

  local function remove_file(idx)
    local cur = files_sig:get()
    local next_f = {}
    for i, f in ipairs(cur) do if i ~= idx then next_f[#next_f + 1] = f end end
    files_sig:set(next_f)
    rev:set(rev:get() + 1)
    if spec.on_files_changed then spec.on_files_changed(next_f) end
  end

  local file_flow = ui.Flex { direction = "row", wrap = true, gap = 6,
    width = function() return math.max(120, read(W) - 32) end, justify = "center", align = "center" }
  local built = {}
  morf.effect("kit.drop_zone.chips." .. tostring(file_flow), function()
    rev:get()
    for _, n in ipairs(built) do ui.destroy(n, true) end
    built = {}
    for i, name in ipairs(files_sig:get()) do
      local c = chip { label = tostring(name), icon = "description", height = 26,
        selectable = false, closable = true, on_removed = function() remove_file(i) end }
      built[#built + 1] = c
      ui.reparent(c, file_flow)
    end
  end, { owner = file_flow })

  local function dash_d()
    local w, h = read(W), H
    return ("M8 1 H%.1f Q%.1f 1 %.1f 8 V%.1f Q%.1f %.1f %.1f %.1f H8 Q1 %.1f 1 %.1f V8 Q1 1 8 1 Z"):format(
      w - 8, w - 1, w - 1, h - 8, w - 1, h - 1, w - 8, h - 1, h - 1, h - 8)
  end

  local function card_radius() return tokens.shape("card_radius") or 12 end
  local node, t = control.make("Press", "drop_zone", {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = W, height = function() return H + (#files_sig:get() > 0 and ((file_flow.layout_height or 28) + 12) or 0) end,
    cursor = "pointer", enabled = spec.enabled, ring_radius = card_radius,
    title = spec.title or "Drop files here or click to browse",
    on_clicked = function()
      if spec.on_browse then spec.on_browse(add_file) end
    end,
  })
  local function hovered() return t.hovered == true end
  for _, child in ipairs {
    ui.Item { width = W, height = H,
      draw.surface { anchors = { fill = true },
        size = "large",
        fill = function()
          if hovered() then return tokens.color("accent_bg")():alpha(style.dark() and 0.14 or 0.08) end
          return tokens.color("window_fg")():alpha(style.dark() and 0.04 or 0.03)
        end },
      ui.Path { anchors = { fill = true }, d = dash_d, fill_color = "transparent",
        stroke_width = 1.5, dash = { 6, 5 },
        stroke_color = function()
          return hovered() and tokens.color("accent_bg")() or tokens.color("border")()
        end },
      ui.Column { anchors = { center_in = true }, gap = 6, align = "center", width = function() return read(W) - 40 end,
        widgets.image { icon = spec.icon or "cloud_upload", pixel_size = 30,
          color = function() return hovered() and tokens.color("accent")() or tokens.color("window_fg", 0.65)() end },
        widgets.label { text = spec.title or "Drop files here or click to browse", variant = "heading",
          horizontal_alignment = "center" },
        widgets.label { text = spec.subtitle or "PNG, SVG, JSON, or Lua files up to 25 MB", variant = "caption dim",
          horizontal_alignment = "center" } } },
    ui.Item { x = 16, y = H + 10, width = function() return math.max(120, read(W) - 32) end,
      visible = function() return #files_sig:get() > 0 end, file_flow },
  } do ui.reparent(child, node) end

  local handle = { node = node, add = add_file, remove = remove_file }
  function handle.get_files() return files_sig:get() end
  props.keep(node, handle)
  return node, handle
end

return M
