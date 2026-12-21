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
  { "top", "ns_resize" }, { "bottom", "ns_resize" }, { "left", "ew_resize" }, { "right", "ew_resize" },
  { "top_left", "nwse_resize" }, { "bottom_right", "nwse_resize" },
  { "top_right", "nesw_resize" }, { "bottom_left", "nesw_resize" },
}

-- The kit's windows, for finding where a node is drawn.
local windows = setmetatable({}, { __mode = "v" })

local NO_FRAME = { left = 0, top = 0, right = 0, bottom = 0, grip = 0 }
--- What the compositor says of `win`: its states (`win:state()`), what it
--- lets it do (`win:capabilities()`) and the frame shown round it
--- (`win:frame()`); empty, all and none for anything that is no toplevel.
function M.states(win)
  local ok, s = pcall(function() return win:state() end)
  return ok and type(s) == "table" and s or {}
end
function M.capabilities(win)
  local ok, c = pcall(function() return win:capabilities() end)
  return ok and type(c) == "table" and c or {}
end
function M.frame(win)
  local ok, f = pcall(function() return win:frame() end)
  return ok and type(f) == "table" and f or NO_FRAME
end
--- Whether `side` (left, top, right, bottom) of a window in states `s` is
--- free: neither filling the screen nor laid against a tile or its edge.
function M.free(s, side)
  return not (s.maximized or s.fullscreen or s["tiled_" .. side])
end

--- The kit window `node` is drawn in, or nil.
function M.window_of(node)
  for _, win in pairs(windows) do
    if pcall(win.item_rect, win, node) then return win end
  end
end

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

--- The frame a decorated window wears, as the skin in use sizes it:
--- `{ margin, grip }`, shadow round the window and how far into it a
--- resize edge reaches.
local function chrome_size()
  local chrome = require("lib.kit.skin").find("Window")
  local size = type(chrome) == "table" and chrome.size or nil
  return { margin = size and size.margin or 0, grip = size and size.grip or 0 }
end

-- The window's chrome, drawn by the skin's `Window` slots.
local function chrome(win, holder, box, decorated)
  local tokens = require("lib.kit.tokens")
  local function radius(a, b)
    local s = M.states(win)
    if not (decorated and M.free(s, a) and M.free(s, b)) then return 0 end
    local f = M.frame(win)
    if f[a] == 0 and f[b] == 0 then return 0 end
    return tokens.shape("window_radius") or 0
  end
  local t = setmetatable({}, { __index = function(_, k)
    if k == "corners" then
      return { radius("top", "left"), radius("top", "right"), radius("bottom", "right"), radius("bottom", "left") }
    end
    if k == "width" then return box.width() end
    if k == "height" then return box.height() end
    local f = M.frame(win)
    if f[k] ~= nil then return f[k] end
    return M.states(win)[k]
  end })
  local built = require("lib.kit.skin").build("window", "Window", { "shadow", "frame" }, t, {}, nil, holder)
  for _, slot in ipairs { "shadow", "frame" } do
    if built[slot] then ui.reparent(built[slot], holder) end
  end
  return t
end

-- A mask of the window's box cut as the skin cuts a large surface's
-- corners (`kind`), in as many grid steps as a stepped surface's frame.
local function cut_mask(t, box, kind)
  local tokens = require("lib.kit.tokens")
  local function r(i) return function() return t.corners[i] end end
  return ui.Sdf { fill_color = "#ffffff",
    edge = function() return tokens.shape("edge") or "smooth" end,
    edge_grid = function() return tokens.shape("edge_grid") or 1 end,
    ui.SdfShape { shape = "box", anchors = { fill = true }, corner = kind,
      top_left_radius = r(1), top_right_radius = r(2), bottom_right_radius = r(3), bottom_left_radius = r(4),
      corner_steps = function()
        local grid = tokens.shape("edge_grid") or 1
        return math.max(1, math.floor(math.min(t.corners[1], box.width() / 2, box.height() / 2) / grid + 0.5))
      end } }
end

-- A decorated window's resize edges: each a grip along its side of the
-- window reaching `grip` px out into the frame, gone while that side is
-- not free.
local function grips(win, holder, box, id)
  local GRIP, CORNER = 5, 12
  local skin = require("lib.kit.skin")
  local function reach(side)
    local f = M.frame(win)
    return math.min(f.grip or 0, f[side] or 0)
  end
  local function rect(name)
    local f = M.frame(win)
    local x, y, w, h = f.left, f.top, box.width(), box.height()
    local l, t, r, b = reach("left"), reach("top"), reach("right"), reach("bottom")
    if name == "top" then return x, y - t, w, t + GRIP end
    if name == "bottom" then return x, y + h - GRIP, w, GRIP + b end
    if name == "left" then return x - l, y, l + GRIP, h end
    if name == "right" then return x + w - GRIP, y, GRIP + r, h end
    if name == "top_left" then return x - l, y - t, l + CORNER, t + CORNER end
    if name == "top_right" then return x + w - CORNER, y - t, CORNER + r, t + CORNER end
    if name == "bottom_left" then return x - l, y + h - CORNER, l + CORNER, CORNER + b end
    return x + w - CORNER, y + h - CORNER, CORNER + r, CORNER + b
  end
  for _, edge in ipairs(EDGES) do
    local name, cursor = edge[1], edge[2]
    local function part(i) return function() return select(i, rect(name)) end end
    local area = ui.MouseArea { id = id .. "-resize-" .. name, z = 100, cursor = cursor,
      x = part(1), y = part(2), width = part(3), height = part(4),
      visible = function()
        local s = M.states(win)
        for side in name:gmatch("%a+") do if not M.free(s, side) then return false end end
        return true
      end,
      on_pressed = function() win:start_system_resize(name) end }
    local look = skin.build("window", "Window", { "resize_edge" }, {}, { edge = name }, nil, area).resize_edge
    if look then ui.reparent(look, area) end
    ui.reparent(area, holder)
  end
end

function M.window(spec)
  local holder = ui.Item {}
  local following = {}
  local decorated = spec.decorated ~= false
  local size = decorated and chrome_size() or { margin = 0, grip = 0 }
  local win
  win = morf.window.toplevel {
    root = holder, title = spec.title or "morf", app_id = spec.app_id or "morf",
    width = spec.width or 800, height = spec.height or 600,
    frame = size.margin > 0 and { margin = size.margin, grip = size.grip } or nil,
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
  -- The window inside the frame round it.
  local box = {
    width = function() local f = M.frame(win) return math.max(1, win.width - f.left - f.right) end,
    height = function() local f = M.frame(win) return math.max(1, win.height - f.top - f.bottom) end,
  }
  local function width() if preview.on then return device().width end return box.width() end
  local function height() if preview.on then return device().height end return box.height() end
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
    return math.min(1, (box.width() - 48) / device().width, (box.height() - 96) / device().height)
  end
  local frame = ui.Item { width = width, height = height, clip = true,
    x = function() return preview.on and (box.width() - width() * fit()) / 2 or 0 end,
    y = function() return preview.on and (72 + (box.height() - 72 - height() * fit()) / 2) or 0 end,
    scale = fit, transform_origin_x = 0, transform_origin_y = 0 }
  holder.width = function() return win.width end
  holder.height = function() return win.height end
  -- (Ctrl+Shift+M, as GTK's inspector has it.)
  holder.shortcuts = { ["ctrl+shift+m"] = function() preview.on = not preview.on return true end }
  -- The window's box inside its frame, its corners cut as the skin cuts a
  -- large surface's: a rounded clip, or a mask of any other cut.
  local t = chrome(win, holder, box, decorated)
  local function kind()
    local c = require("lib.kit.tokens").shape("corner")
    return c and c.large and c.large.kind or "round"
  end
  local function corner(i) return function() return kind() == "round" and t.corners[i] or 0 end end
  local inside = ui.ClipRect { id = (spec.id or "window") .. "-box", color = "transparent",
    x = function() return M.frame(win).left end, y = function() return M.frame(win).top end,
    width = box.width, height = box.height,
    top_left_radius = corner(1), top_right_radius = corner(2),
    bottom_right_radius = corner(3), bottom_left_radius = corner(4) }
  ui.reparent(inside, holder)
  ui.reparent(frame, inside)
  local mask
  morf.effect("kit.app.cut." .. tostring(holder), function()
    local cut = kind() ~= "round"
    if cut and not mask then
      mask = require("lib.kit.props").untracked(function() return cut_mask(t, box, kind) end)
      inside.mask = mask
    end
    if mask then mask.visible = cut end
  end, { owner = holder })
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
    local backdrop = ui.Rect { width = box.width, height = box.height,
      color = "#242424", z = -1, visible = function() return preview.on end }
    ui.reparent(backdrop, inside)
    local bar = ui.Row { x = 12, y = 12, gap = 6, z = 10, visible = function() return preview.on end }
    local widgets = require("lib.kit.widgets")
    for i, p in ipairs(M.preview_presets) do
      ui.reparent(widgets.button { id = "adaptive-preview-" .. i, label = ("%s %d×%d"):format(p.name, p.width, p.height),
        height = 34, variant = function() return preview.preset == i and "suggested" or "flat" end,
        on_clicked = function() preview.preset = i end }, bar)
    end
    ui.reparent(widgets.button { id = "adaptive-preview-close", icon = "close", accessible_name = "Close Preview",
      width = 34, height = 34, variant = "flat circular", on_clicked = function() preview.on = false end }, bar)
    ui.reparent(bar, inside)
  end
  if preview.on then ensure_preview() end
  morf.effect("kit.app.preview." .. tostring(holder), function()
    if preview.on and not preview_built then
      require("lib.kit.props").untracked(ensure_preview)
    end
  end, { owner = holder })
  extras[win] = { preview = preview, frame = frame, content = content, chrome = t }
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
  if decorated then grips(win, holder, box, spec.id or "window") end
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
--- The window's corner radii now, `{ top_left, top_right, bottom_right,
--- bottom_left }`: rounded while floating, square where a side is not free.
function M.corners(win) local e = extras[win] return e and e.chrome.corners or { 0, 0, 0, 0 } end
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
