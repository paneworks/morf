-- AdwToastOverlay and AdwToast: one toast at a time at the bottom centre
-- of a surface, on the dark pill -- its title, a button when it has a
-- label, and a close button -- the rest waiting their turn in morf-kit's
-- Toasts queue (toasts.rs): a high-priority toast shows at once and sends
-- the shown one back to the head. A pointer over the shown toast holds its
-- timeout; let go, it starts again.
--
--     local node, toasts = composites.toast_overlay { id = "toasts", root = surface_root }
--     local toast = toasts.toast { title = "Copied", button_label = "Undo",
--       on_button_clicked = undo, timeout = 5, priority = "normal" }
--     toasts.add_toast(toast)
--     toast.dismiss()  toasts.dismiss_all()
--
-- A toast is `{ title, custom_title (a node), use_markup, button_label,
-- action (a function), timeout (seconds; 0 until dismissed), priority
-- ("normal" or "high"), on_dismissed, on_button_clicked, action_name,
-- action_target }` (`action_name` is lib.kit.actions'; `set_detailed_action_name`). `notify` takes
-- the notification stack's toasts (`{ title, timeout (ms), actions }`).
-- Given `child` (or no `root`), it is AdwToastOverlay's box, `width` by
-- `height`, the toasts `toast_height` tall over its child, which
-- `set_child` sets at any time.
-- Ids: `<id>-toast-<key>`, `<id>-button-<key>`, `<id>-close-<key>`.
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local control = require("lib.kit.control")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

local M = {}
M.priorities = { "normal", "high" }

local TOAST = {}

--- A toast record, for `add_toast`.
function M.toast(spec)
  local toast = setmetatable({}, TOAST)
  for k, v in pairs(spec or {}) do toast[k] = v end
  toast.timeout = toast.timeout == nil and 5 or toast.timeout
  toast.priority = toast.priority or "normal"
  function toast.dismiss() if toast.overlay then toast.overlay.dismiss(toast.key) end end
  -- AdwToast's action: the button activates `action_name` (lib.kit.actions) with `action_target`.
  function toast.set_detailed_action_name(detailed)
    toast.action_name, toast.action_target = require("lib.kit.actions").parse_detailed_name(detailed)
  end
  function toast.set_action_target_value(v) toast.action_target = v end
  toast.set_action_target = toast.set_action_target_value
  function toast.get_action_target_value() return toast.action_target end
  if toast.detailed_action_name then toast.set_detailed_action_name(toast.detailed_action_name) end
  -- AdwToast's properties: the title shows at once on a toast in view, the
  -- rest from its next showing.
  local revision, revisions = morf.signal("kit.toast." .. tostring(toast), 0), 0
  function toast.shown_title() revision:get() return tostring(toast.title or "") end
  for _, f in ipairs { "title", "button_label", "custom_title", "use_markup", "timeout", "priority", "action_name" } do
    toast["get_" .. f] = function() return toast[f] end
    toast["set_" .. f] = function(v) toast[f] = v revisions = revisions + 1 revision:set(revisions) end
  end
  return toast
end

local serial = 0
local read = require("lib.kit.props").read

function M.make(spec)
  spec = spec or {}
  local id = spec.id
  local W_raw = spec.width
  -- Over a child (given now or by `set_child`) unless it floats over a
  -- surface's `root`.
  local over = spec.child ~= nil or spec.root == nil
  local H = over and (spec.toast_height or 48) or (spec.height or 48)
  local function sid(part, key) return id and ("%s-%s-%s"):format(id, part, key) or nil end
  local corner = ui.Item { width = 1, height = 1, accessible_hidden = true,
    anchors = { bottom = true, horizontal_center = true, bottom_margin = 16 } }
  -- AdwToastOverlay's child: the content the toasts float over.
  local wrap
  if over then
    wrap = ui.Item { id = id and (id .. "-overlay") or nil, x = spec.x, y = spec.y, anchors = spec.anchors,
      width = spec.width, height = spec.height, spec.child }
    ui.reparent(corner, wrap)
  elseif spec.root then ui.reparent(corner, spec.root) end
  local function max_w()
    if wrap then
      local w = read(W_raw) or (wrap and wrap.layout_width) or 360
      return math.min(540, math.max(240, w - 32))
    end
    if W_raw ~= nil then
      local w = read(W_raw) or 360
      return w > 540 and math.min(540, w - 32) or w
    end
    local host_w = spec.root and (spec.root.layout_width or read(spec.root.width))
    if host_w and host_w > 0 then return math.min(540, math.max(240, host_w - 32)) end
    return 540
  end
  local toasts, cards = {}, {}
  local q, timer
  local handle = { node = corner }

  local function card(toast)
    local key = toast.key
    local white = tokens.role("ink_inverse")
    local button = toast.button_label and widgets.button { id = sid("button", key), variant = "toast",
      label = toast.button_label, use_underline = toast.use_underline ~= false, height = 34,
      on_clicked = function() q.send("button", key) end } or nil
    local close = widgets.button { id = sid("close", key), icon = "close", variant = "flat circular toast",
      width = 32, height = 32, accessible_name = "Dismiss", on_clicked = function() q.send("dismiss", key) end }
    -- As wide as its words and buttons, up to the overlay's width.
    local function tail() return 6 + 32 + (button and ((button.layout_width or 0) + 8) or 0) end
    local function room() return math.max(1, max_w() - 18 - 12 - tail()) end
    local function shown() if toast.shown_title then return toast.shown_title() end return tostring(toast.title or "") end
    local text = not toast.use_markup and shown or nil
    local markup = toast.use_markup and shown or nil
    local measure = not toast.custom_title and widgets.label { variant = "body", text = text, markup = markup,
      opacity = 0, accessible_hidden = true } or nil
    local function natural()
      if measure then return measure.layout_width or 0 end
      return toast.custom_title.layout_width or room()
    end
    local function width() return math.min(max_w(), 18 + math.min(natural(), room()) + 12 + tail()) end
    local title = toast.custom_title
      or widgets.label { color = white, variant = "body", elide = "right", text = text, markup = markup,
        width = function() return math.max(1, math.min(natural(), room())) end }
    local area = ui.MouseArea { id = sid("toast", key), width = width, height = H,
      accessible_role = "alert", accessible_name = shown,
      on_entered = function() q.send("hover", true) end,
      on_exited = function() q.send("hover", false) end,
      ui.Item { anchors = { left = true, left_margin = 18, vertical_center = true }, width = room, height = H, title,
        measure },
      ui.Row { anchors = { right = true, right_margin = 6, vertical_center = true }, gap = 8, align = "center",
        button, close } }
    title.anchors = { vertical_center = true }
    return area, width
  end

  -- The shown toast's popup opens; the one before it leaves.
  local function show(key)
    local toast = toasts[key]
    if not toast then return end
    local content, width = card(toast)
    local p = popup.make("toast", { content = content, padding = 0, width = width, height = H, root = spec.root,
      placement = spec.placement or "top", close_policy = "none", focus_on_open = false, modal = false })
    cards[key] = p
    p.open(spec.anchor or corner)
  end
  local function hide(key)
    local p = cards[key]
    cards[key] = nil
    if not p then return end
    p.close("closed")
    morf.time.timer(1000, function() if p.node and not cards[key] then ui.destroy(p.node, true) end end, false)
  end

  serial = serial + 1
  local anchor = ui.Item { accessible_hidden = true }
  ui.reparent(anchor, corner)
  q = control.headless("Toasts", { owner = anchor,
    on_shown = function(key) show(key) end,
    on_hidden = function(key) hide(key) end,
    on_button_clicked = function(key)
      local toast = toasts[key]
      if not toast then return end
      if toast.action then toast.action(toast) end
      if toast.action_name then require("lib.kit.actions").activate(toast.action_name, toast.action_target) end
      if toast.on_button_clicked then toast.on_button_clicked(toast) end
    end,
    on_dismissed = function(key, reason)
      hide(key)
      local toast = toasts[key]
      toasts[key] = nil
      if toast then
        toast.overlay = nil
        if toast.on_dismissed then toast.on_dismissed(toast, reason) end
        if spec.on_dismissed then spec.on_dismissed(toast, reason) end
      end
    end })
  local t = q.t
  handle.t = t
  -- The shown toast's clock: a timer for what remains, stale once the
  -- queue starts it again.
  morf.effect("kit.toasts.clock." .. serial, function()
    local remaining, mark = t.remaining or -1, t.serial
    if timer then timer:cancel() timer = nil end
    if remaining > 0 then
      timer = morf.time.timer(math.ceil(remaining), function()
        timer = nil
        if t.serial == mark then q.send("advance", remaining) end
      end, false)
    end
  end, { owner = anchor })

  local next_key = 0
  handle.toast = M.toast
  function handle.add_toast(toast)
    if getmetatable(toast) ~= TOAST then toast = M.toast(toast) end
    if not toast.key then next_key = next_key + 1 toast.key = tostring(next_key) end
    toast.key = tostring(toast.key)
    toast.overlay = handle
    toasts[toast.key] = toast
    q.send("add", toast.key, toast.priority, toast.timeout)
    return toast
  end
  function handle.dismiss(key) q.send("dismiss", tostring(key)) end
  function handle.dismiss_all() q.send("dismiss_all") end
  function handle.current() return t.current ~= "" and toasts[t.current] or nil end
  function handle.count() return t.count or 0 end
  --- The keys waiting, in turn.
  function handle.queue()
    local keys = {}
    for key in tostring(t.queue or ""):gmatch("[^,]+") do keys[#keys + 1] = key end
    return keys
  end
  function handle.is_open() return t.current ~= nil and t.current ~= "" end
  --- The notification stack's toast: its first action is the button.
  function handle.notify(note)
    note = note or {}
    local action = note.actions and note.actions[1]
    local timeout = note.timeout
    local toast = handle.add_toast(M.toast { key = note.key, title = note.title or note.body,
      button_label = action and action.label,
      on_button_clicked = action and action.on_clicked and function() action.on_clicked(note) end,
      timeout = timeout and timeout / 1000 or nil, on_dismissed = note.on_dismissed and function(_, reason)
        note.on_dismissed(note, reason)
      end })
    return toast.key
  end
  handle.clear = handle.dismiss_all
  for _, toast in ipairs(spec.toasts or {}) do handle.add_toast(toast) end
  function handle.get_child() return spec.child end
  function handle.set_child(n)
    if not wrap then return end
    if spec.child and spec.child ~= n then ui.destroy(spec.child, true) end
    spec.child = n
    if n then ui.reparent(n, wrap) ui.reparent(corner, wrap) end
  end
  if wrap then handle.node = wrap return wrap, handle end
  return corner, handle
end

return M
