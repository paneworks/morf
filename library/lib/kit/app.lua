-- Applications: a configuration run as a program with windows (`morf app
-- <app.lua>`). `application { title, app_id, width, height, build }` opens
-- the main window, decorated client-side, and ends the process when it
-- closes; under `morf app` the configuration's own surface shrinks to
-- nothing. docs/UI.md has the rest.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

--- Whether this configuration runs as an application (`morf app`).
function M.is_app() return morf.env("MORF_APP") == "1" end

--- The application's kit: the configuration's own `kit` module, else the
--- appearance's skin made with `options` and followed (lib.kit.live).
function M.kit(options)
  local loaded = package.loaded.kit
  if type(loaded) == "table" then return loaded end
  local ok, own = pcall(require, "kit")
  if ok and type(own) == "table" then return own end
  package.loaded.kit = nil
  options = options or {}
  -- `MORF_KIT_VARIANT` picks a variant over the desktop's.
  if options.variant == nil then
    local asked = morf.env("MORF_KIT_VARIANT")
    if asked and asked ~= "" then options.variant = asked end
  end
  return require("lib.kit.live").start(options)
end

local initialized = false

--- adw_init: installs the application's kit and returns it.
function M.init(options)
  local kit = M.kit(options)
  initialized = true
  return kit
end

--- adw_is_initialized: whether `M.init` has run.
function M.is_initialized() return initialized end

-- The edges a decorated window resizes from, and their cursors.
local EDGES = {
  { "top", { left = true, right = true, top = true }, "ns_resize" },
  { "bottom", { left = true, right = true, bottom = true }, "ns_resize" },
  { "left", { top = true, bottom = true, left = true }, "ew_resize" },
  { "right", { top = true, bottom = true, right = true }, "ew_resize" },
  { "top_left", { top = true, left = true }, "nwse_resize" },
  { "bottom_right", { bottom = true, right = true }, "nwse_resize" },
  { "top_right", { top = true, right = true }, "nesw_resize" },
  { "bottom_left", { bottom = true, left = true }, "nesw_resize" },
}

-- The kit's windows, for finding where a node is drawn.
local windows = setmetatable({}, { __mode = "v" })

--- Where `node` is drawn, `{ x, y, width, height }` from `root`'s top left, or nil.
function M.rect_in(node, root)
  for _, win in pairs(windows) do
    local ok, a = pcall(win.item_rect, win, node)
    local ok_root, b = pcall(win.item_rect, win, root)
    if ok and ok_root then return { a.x - b.x, a.y - b.y, a.width, a.height } end
  end
end

--- A window: `title`, `app_id`, size and minimum size, `decorated`, `build(win)`
--- its content, `on_closed`, `breakpoints` (lib.kit.archetypes.adaptive),
--- `blend` (default the kit's), `rebuild_on_switch` (true: content built
--- again after lib.kit.live switches skin). Returns the window.
-- Per window: its breakpoints and its adaptive preview.
local extras = setmetatable({}, { __mode = "k" })
M.preview_presets = {
  { name = "Phone", width = 360, height = 720 }, { name = "Phone (landscape)", width = 720, height = 360 },
  { name = "Tablet", width = 768, height = 1024 }, { name = "Tablet (landscape)", width = 1024, height = 768 },
}

local function run_batch(fn)
  if morf.batch then morf.batch(fn) else fn() end
end

function M.window(spec)
  local holder = ui.Item {}
  local following = {}
  local win
  win = morf.window.toplevel {
    root = holder, title = spec.title or "morf", app_id = spec.app_id or "morf",
    width = spec.width or 800, height = spec.height or 600,
    minimum_width = spec.minimum_width, minimum_height = spec.minimum_height,
    visible = spec.visible ~= false,
    blend = spec.blend or (type(package.loaded.kit) == "table" and package.loaded.kit.blend) or nil,
    on_closed = function()
      for _, stop in ipairs(following) do stop() end
      if spec.on_closed then spec.on_closed() end
    end,
  }
  windows[#windows + 1] = win
  -- AdwWindow's adaptive preview: the content laid out at a device's size,
  -- framed and scaled to fit, the window around it.
  local preview = morf.state { on = spec.adaptive_preview == true, preset = 1 }
  local function device() return M.preview_presets[preview.preset] or M.preview_presets[1] end
  local function width() if preview.on then return device().width end return win.width end
  local function height() if preview.on then return device().height end return win.height end
  -- What `build` sees: the window, its size the preview's while it is open.
  local view = setmetatable({ real = win }, { __index = function(_, k)
    if k == "width" then return width() end
    if k == "height" then return height() end
    local v = win[k]
    if type(v) == "function" then return function(self, ...) return v(self == nil and win or (rawget(self, "real") and win or self), ...) end end
    return v
  end })
  local function fit()
    if not preview.on then return 1 end
    return math.min(1, (win.width - 48) / device().width, (win.height - 96) / device().height)
  end
  local frame = ui.Item { width = width, height = height, clip = true,
    x = function() return preview.on and (win.width - width() * fit()) / 2 or 0 end,
    y = function() return preview.on and (72 + (win.height - 72 - height() * fit()) / 2) or 0 end,
    scale = fit, transform_origin_x = 0, transform_origin_y = 0 }
  holder.width = function() return win.width end
  holder.height = function() return win.height end
  -- (Ctrl+Shift+M, as GTK's inspector has it.)
  holder.shortcuts = { ["ctrl+shift+m"] = function() preview.on = not preview.on return true end }
  ui.reparent(frame, holder)
  local content
  if spec.build then
    run_batch(function()
      content = spec.build(view)
      if content then ui.reparent(content, frame) end
    end)
  end
  local preview_built = false
  local function ensure_preview()
    if preview_built then return end
    preview_built = true
    local backdrop = ui.Rect { width = function() return win.width end, height = function() return win.height end,
      color = "#242424", z = -1, visible = function() return preview.on end }
    ui.reparent(backdrop, holder)
    local bar = ui.Row { x = 12, y = 12, gap = 6, z = 10, visible = function() return preview.on end }
    local widgets = require("lib.kit.widgets")
    for i, p in ipairs(M.preview_presets) do
      ui.reparent(widgets.button { id = "adaptive-preview-" .. i, label = ("%s %d×%d"):format(p.name, p.width, p.height),
        height = 34, variant = function() return preview.preset == i and "suggested" or "flat" end,
        on_clicked = function() preview.preset = i end }, bar)
    end
    ui.reparent(widgets.button { id = "adaptive-preview-close", icon = "close", accessible_name = "Close Preview",
      width = 34, height = 34, variant = "flat circular", on_clicked = function() preview.on = false end }, bar)
    ui.reparent(bar, holder)
  end
  if preview.on then ensure_preview() end
  morf.effect("kit.app.preview." .. tostring(holder), function()
    if preview.on and not preview_built then
      require("lib.kit.props").untracked(ensure_preview)
    end
  end, { owner = holder })
  extras[win] = { preview = preview, frame = frame, content = content }
  local live = require("lib.kit.live")
  following[#following + 1] = live.surface(holder, win)
  if spec.build and spec.rebuild_on_switch then
    following[#following + 1] = live.before_switch(function()
      local e = extras[win]
      if e and e.content then ui.destroy(e.content, true) e.content = nil end
    end)
    following[#following + 1] = live.on_switch(function()
      local e = extras[win]
      if not e then return end
      run_batch(function()
        if e.content then ui.destroy(e.content, true) end
        e.content = spec.build(view)
        if e.content then ui.reparent(e.content, frame) end
      end)
    end)
  end
  extras[win].breakpoints = require("lib.kit.archetypes.adaptive").breakpoints(holder, {
    breakpoints = spec.breakpoints or {}, text_scale = spec.text_scale, size = function() return width(), height() end })
  if spec.decorated ~= false then
    local GRIP, CORNER = 5, 12
    for _, edge in ipairs(EDGES) do
      local name, anchors, cursor = edge[1], edge[2], edge[3]
      local corner = name:find("_") ~= nil
      local props = { anchors = anchors, z = 100, cursor = cursor,
        on_pressed = function() win:start_system_resize(name) end }
      if corner then props.width, props.height = CORNER, CORNER
      elseif name == "top" or name == "bottom" then props.height = GRIP
      else props.width = GRIP end
      ui.reparent(ui.MouseArea(props), holder)
    end
  end
  return win
end

--- AdwWindow's adaptive preview: open, or not; `preset` a device of
--- `preview_presets`.
function M.set_adaptive_preview(win, on, preset)
  local e = extras[win]
  if not e then return end
  e.preview.on = on ~= false
  if preset then e.preview.preset = preset end
end
function M.get_adaptive_preview(win) local e = extras[win] return e ~= nil and e.preview.on end
--- AdwWindow's content: what it holds, and another in its place (the one
--- before taken out).
function M.get_content(win) local e = extras[win] return e and e.content end
function M.set_content(win, node)
  local e = extras[win]
  if not e then return end
  if e.content and e.content ~= node then require("lib.kit.props").shelve(e.frame, e.content) end
  e.content = node
  if node then ui.reparent(node, e.frame) end
end
--- AdwWindow's breakpoints: added after, and the one that applies.
function M.add_breakpoint(win, b) local e = extras[win] return e and e.breakpoints.add_breakpoint(b) end
function M.remove_breakpoint(win, b) local e = extras[win] if e then e.breakpoints.remove_breakpoint(b) end end
function M.current_breakpoint(win) local e = extras[win] return e and e.breakpoints.current() end
--- AdwWindow's open dialogs, oldest first, and the one shown (the newest).
function M.dialogs(win)
  local out = {}
  for _, d in ipairs(require("lib.kit.archetypes.popup").open_dialogs()) do
    local root = d.root
    if not win or not root or pcall(win.item_rect, win, root) then out[#out + 1] = d.handle end
  end
  return out
end
function M.visible_dialog(win) local list = M.dialogs(win) return list[#list] end
M.get_current_breakpoint, M.get_dialogs, M.get_visible_dialog = M.current_breakpoint, M.dialogs, M.visible_dialog

--- AdwApplication's style manager (lib.kit.style).
function M.style_manager() return require("lib.kit.style") end
M.get_style_manager = M.style_manager

--- The main window, whose closing ends the process. Returns the window.
function M.application(spec)
  if M.is_app() then
    -- The configuration's own surface is no part of an application.
    morf.surface.layer = "background"
    morf.surface.width, morf.surface.height = 1, 1
    morf.surface.exclusive_zone = 0
    morf.surface.keyboard_focus = "none"
  end
  -- An empty root for the configuration's own surface.
  ui.Item { width = 1, height = 1 }
  local given = spec.on_closed
  local options = {}
  for k, v in pairs(spec) do options[k] = v end
  options.on_closed = function()
    if given then given() end
    if M.is_app() then morf.quit() end
  end
  return M.window(options)
end

return M
