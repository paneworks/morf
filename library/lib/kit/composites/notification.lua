-- A desktop shell's notifications (the shell group's `notification`):
-- cards that come in at the top, newest first, stay for a while and go --
-- by a swipe, their close button or their timeout -- in a non-modal
-- overlay at a corner of the surface (Popup + Collection, swiped away
-- through the kit's `dismiss` verb by lib.kit.gesture; each card a
-- notification card, lib.kit.archetypes.notification).
-- With `mode = "toast"` it is a toast overlay
-- (lib.kit.composites.toast_overlay) instead.
--
--     local node, stack = composites.notification {
--       id = "notes", root = surface_root, width = 360,
--       timeout = 6000,                        -- ms; 0 keeps them until dismissed
--       on_activated = function(note) end, on_dismissed = function(note, reason) end,
--     }
--     local key = stack.notify { title = "Mail", body = "Three new messages", icon = "mail",
--       app = "Mail", actions = { { label = "Open", on_clicked = open_mail } } }
--     stack.dismiss(key) stack.clear() stack.count() stack.expand(key)
--
-- A note is `{ title, body, icon, app, time, urgency ("critical" stays),
-- timeout, actions, key }`. Its card shows the icon, the app and the time,
-- the title, the body's first line and its actions; the chevron expands
-- it to the whole body. Its timeout is held while the pointer is on it.
-- A press on the card is `on_activated`. A
-- drag sideways past `swipe_distance` (80 px) or a fling dismisses it; let
-- go short and it springs back. The overlay opens with the first note and closes
-- with the last; it never takes focus or a press outside it. `inline =
-- true` returns the stack as a node to place instead. Other fields:
-- `max_visible` (4) -- how many cards the stack is tall --
-- `anchor` + `placement` (a corner node of the caller's; by default the
-- root's top right, "bottom-end"),
-- `notifications` (shown at once). Ids: `<id>-list`, `<id>-note-<key>`,
-- `<id>-close-<key>`, `<id>-expand-<key>`, `<id>-action-<key>-<n>`.
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local collection = require("lib.kit.archetypes.collection")
local gesture = require("lib.kit.gesture")
local card = require("lib.kit.archetypes.notification")

local serial = 0

local M = {}

function M.make(spec)
  spec = spec or {}
  if spec.mode == "toast" then return require("lib.kit.composites.toast_overlay").make(spec) end
  serial = serial + 1
  local skey = "kit.composites.notification." .. tostring(spec.id) .. "." .. serial
  local id = spec.id
  local W = spec.width or 360
  local GAP = 8
  local TRAY = 6
  local CARD_H = 84
  local MAX = spec.max_visible or 4
  local TIMEOUT = spec.timeout
  if TIMEOUT == nil then TIMEOUT = 6000 end
  local model = morf.list_model({})
  local version = morf.signal(skey .. ".version", 0)
  local notes = {}          -- key -> the note as given
  local cards = {}          -- key -> its card's handle
  local next_key = 0
  local overlay, content, list_node, list_handle

  local function bump() version:set(version:get() + 1) end
  local function index_of(key)
    for i = 1, model:len() do if model:get(i).key == key then return i end end
  end
  local function total()
    version:get()
    local h, n = 0, 0
    for i = 1, model:len() do
      if n >= MAX then break end
      h, n = h + model:get(i).height, n + 1
    end
    return math.max(1, h - GAP)
  end
  -- An expanded card: its whole body (wrapped, roughly measured) and its
  -- actions.
  local function expanded_height(note)
    local chars = math.max(1, math.floor((W - 90) / 7))
    local lines = math.max(1, math.ceil(utf8.len(tostring(note.body or "")) / chars))
    return CARD_H + (lines - 1) * 18 + ((note.actions and #note.actions > 0) and 44 or 0) + GAP
  end

  -- A card at rest: its title, the body's first line and its actions.
  local function collapsed(note)
    return CARD_H + GAP + ((note and note.actions and #note.actions > 0) and 40 or 0)
  end

  local function sync_overlay()
    if spec.inline or not overlay then return end
    if model:len() > 0 and not overlay.is_open() then overlay.open(spec.anchor or overlay.corner)
    elseif model:len() == 0 and overlay.is_open() then overlay.close("closed") end
  end

  local function dismiss(key, reason)
    local i = index_of(key)
    if not i then return end
    model:remove(i)
    bump()
    local note = notes[key]
    notes[key] = nil
    cards[key] = nil
    if note and note.on_dismissed then note.on_dismissed(note, reason or "dismissed") end
    if spec.on_dismissed then spec.on_dismissed(note, reason or "dismissed") end
    sync_overlay()
  end

  local function expand(key, on)
    local i = index_of(key)
    if not i then return end
    local row = model:get(i)
    local note = notes[key]
    if on == nil then on = not row.expanded end
    if row.expanded == on then return end
    local next_row = {}
    for k, v in pairs(row) do next_row[k] = v end
    next_row.expanded = on
    next_row.height = on and expanded_height(note) or collapsed(note)
    model:set(i, next_row)
    bump()
  end

  -- ------------------------------------------------------------ a card --
  -- Each card is a notification card (the Notification archetype): its
  -- timeout, held while the pointer is on it, its close button, chevron
  -- and actions; the row round it is what a press and a swipe reach.
  local function part_id(key, part)
    if not id then return nil end
    local n = part:match("^action%-(%d+)$")
    if n then return ("%s-action-%s-%s"):format(id, key, n) end
    if part == "close" or part == "expand" then return ("%s-%s-%s"):format(id, part, key) end
    return ("%s-card-%s-%s"):format(id, key, part)
  end

  local delegates = 0
  local function delegate(row, s)
    -- The row this delegate is bound to, kept here: a row the model keeps
    -- across a keyed replace keeps its delegate but not its index, and the
    -- collection's own row state reads by index.
    delegates = delegates + 1
    local cur, seen = row, morf.signal(skey .. ".bound." .. delegates, 0)
    local function now() seen:get() return cur end
    local function rebind(next_row) cur = next_row seen:set(seen:get() + 1) end
    local function key() return now().key end
    local area
    area = ui.MouseArea { id = id and ("%s-note-%s"):format(id, row.key) or nil, width = W,
      height = function() return now().height end, cursor = "pointer",
      accessible_role = "alert", accessible_name = function() return now().title or "" end,
      accessible_description = function() return now().body or "" end,
      on_clicked = function()
        local note = notes[key()]
        if note and note.on_activated then note.on_activated(note) end
        if note and spec.on_activated then spec.on_activated(note) end
      end }
    -- Swiped sideways it goes through the kit's `dismiss` verb; a fling
    -- short of the distance sends it off too.
    local gone = false
    local swipe = gesture.swipe(area, { ways = { left = true, right = true }, distance = spec.swipe_distance or 80,
      on_dismiss = function()
        if gone then return end
        gone = true
        dismiss(key(), "swiped")
      end })
    area.on_pressed = function(x, y) swipe.press(x, y) end
    area.on_dragged = function(x, y) swipe.drag(x, y) end
    area.on_released = function() swipe.release() end
    area.on_swiped = function(way) if not gone and (way == "left" or way == "right") then swipe.dismiss(way) end end
    local face, drawn
    local function draw(r)
      local note = notes[r.key]
      if note == drawn then return end
      if face then ui.destroy(face, true) end
      drawn = note or {}
      local actions = {}
      for n, action in ipairs(drawn.actions or {}) do actions[n] = { key = tostring(n), label = action.label } end
      local timeout = drawn.timeout
      if timeout == nil then timeout = TIMEOUT end
      local ctl
      face, _, ctl = card.make("notification_card", {
        names = function(part) return part_id(r.key, part) end, width = W,
        height = function() return now().height - GAP end, padding = 10, lines = 1,
        app = r.app, time = r.time, icon = r.icon or "notifications", summary = r.title, body = r.body,
        urgency = r.urgency or "normal", timeout = (timeout and timeout > 0) and timeout or 0,
        actions = actions, resident = true, expanded = r.expanded == true, focus_policy = "none",
        on_toggled = function(on) expand(r.key, on) end,
        on_dismissed = function(reason) dismiss(r.key, reason) end,
        on_action_invoked = function(k)
          local action = (drawn.actions or {})[tonumber(k)]
          if not action then return end
          if action.on_clicked then action.on_clicked(drawn) end
          if action.keep ~= true then dismiss(r.key, "action") end
        end })
      -- A press on the card is the row's, which a swipe drags.
      face.accepted_buttons = {}
      cards[r.key] = ctl
      ui.reparent(face, area)
    end
    draw(row)
    return area, function(next_row)
      if next_row.key ~= cur.key then gone = false swipe.reset() end
      rebind(next_row)
      if id then area.id = ("%s-note-%s"):format(id, next_row.key) end
      draw(next_row)
    end
  end

  local function build()
    if content then return content end
    list_node, list_handle = collection.make("list_view", {
      id = id and (id .. "-list") or nil, rows = model, width = W, height = MAX * (CARD_H + GAP) + 400,
      row_height = CARD_H + GAP, size_field = "height", focus_policy = "none", accessible_name = "Notifications",
      delegate = delegate,
    })
    -- Only as tall as its cards: the rest of the corner stays the surface's.
    list_node.height = total
    list_handle.view.height = total
    content = ui.Item { width = W, height = total, z = 1, list_node }
    return content
  end

  local handle = { model = model }
  local node, corner
  if spec.inline then
    build()
    node = ui.Item { id = id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = total, content }
  elseif not spec.anchor and spec.root then
    -- A corner of the root's to open beside.
    corner = ui.Item { width = 1, height = 1, accessible_hidden = true,
      anchors = { top = true, right = true, top_margin = 8, right_margin = 8 } }
    ui.reparent(corner, spec.root)
    node = corner
  end
  -- The overlay is made with the first note: until then its cards would
  -- hang from nothing.
  local function ensure()
    if spec.inline or overlay then return end
    build()
    overlay = popup.make("notification", {
      -- (The popup's ground is a tray round the cards.)
      id = id and (id .. "-popup") or nil, content = content, padding = TRAY, width = W + 2 * TRAY,
      height = function() return total() + 2 * TRAY end, root = spec.root,
      placement = spec.placement or "bottom-end", close_policy = "none",
      focus_on_open = false, modal = false,
    })
    overlay.corner = corner
    handle.list = list_handle
  end

  function handle.notify(note)
    note = note or {}
    ensure()
    next_key = next_key + 1
    local key = note.key and tostring(note.key) or tostring(next_key)
    if notes[key] then dismiss(key, "replaced") end
    notes[key] = note
    local has_actions = note.actions ~= nil and #note.actions > 0
    -- Newest first, at the top of the stack.
    local row = { key = key, title = tostring(note.title or ""), body = tostring(note.body or ""), icon = note.icon,
      app = note.app, time = note.time, urgency = note.urgency, expanded = false, has_actions = has_actions,
      height = collapsed(note) }
    model:insert(1, row)
    bump()
    -- Past what the stack shows, the oldest go.
    while model:len() > MAX * 3 do dismiss(model:get(model:len()).key, "overflow") end
    sync_overlay()
    return key
  end
  handle.dismiss = dismiss
  function handle.expand(key, on)
    if cards[key] then
      local i = index_of(key)
      if on == nil then on = not (i and model:get(i).expanded) end
      cards[key].expand(on)
    else
      expand(key, on)
    end
  end
  function handle.clear() while model:len() > 0 do dismiss(model:get(1).key, "cleared") end end
  function handle.count() version:get() return model:len() end
  function handle.keys()
    local out = {}
    for i = 1, model:len() do out[i] = model:get(i).key end
    return out
  end
  function handle.is_open() return overlay ~= nil and overlay.is_open() end
  handle.node = node
  handle.list = list_handle
  for _, note in ipairs(spec.notifications or {}) do handle.notify(note) end
  return node, handle
end

return M
