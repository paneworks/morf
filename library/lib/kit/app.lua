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
--- default look made with `options`, installed as `require("kit")`.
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
  local kit = require("lib.kit.skins.default").make(options)
  package.loaded.kit = kit
  return kit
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
  holder.width = function() return win.width end
  holder.height = function() return win.height end
  local content = spec.build and spec.build(win)
  if content then ui.reparent(content, holder) end
  local live = require("lib.kit.live")
  following[#following + 1] = live.surface(holder, win)
  if spec.build and spec.rebuild_on_switch then
    following[#following + 1] = live.on_switch(function()
      if content then ui.destroy(content, true) end
      content = spec.build(win)
      if content then ui.reparent(content, holder) end
    end)
  end
  if spec.breakpoints then
    require("lib.kit.archetypes.adaptive").breakpoints(holder, { breakpoints = spec.breakpoints,
      text_scale = spec.text_scale, size = function() return win.width, win.height end })
  end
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
