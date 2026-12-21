-- A popup on a surface of its own: an xdg popup beside its anchor that
-- the compositor flips and slides to keep on screen, the popup drawn
-- inside it with room round it for the skin's shadow. `layer()` opens
-- and closes one as `morf.overlay` does in the window.
local ui = require("morf.ui")

local M = {}

-- Room round the popup inside its surface: the shadow and the arrow.
M.room = 16

-- The popup surfaces showing now; a menu opened from one hangs from it.
local showing = setmetatable({}, { __mode = "k" })

--- The window `node` is drawn in: a popup surface, a kit window, or nil
--- for the shell's own surface.
function M.window_of(node)
  for win in pairs(showing) do
    if pcall(win.item_rect, win, node) then return win end
  end
  return require("lib.kit.app").window_of(node)
end

--- Whether popups open on surfaces of their own here.
function M.available()
  return type(morf.window) == "table" and type(morf.window.popup) == "function"
end

-- Each side's anchor edge, and which way a gap pushes off it.
local SIDES = { bottom = { 0, 1 }, top = { 0, -1 }, left = { -1, 0 }, right = { 1, 0 } }

--- The positioner for `placement` ("bottom", "top-start", ...) `gap` off
--- the anchor, the room inside the surface counted.
function M.positioner(placement, gap)
  local side, align = tostring(placement):match("^(%a+)%-?(%a*)$")
  if not SIDES[side] then side, align = "bottom", "" end
  local dx, dy = SIDES[side][1], SIDES[side][2]
  local push = (gap or 4) - M.room
  local p = { anchor_edge = side, gravity = side, offset_x = dx * push, offset_y = dy * push }
  if align == "start" or align == "end" then
    local first = align == "start"
    if dx == 0 then
      p.anchor_edge = side .. (first and "_left" or "_right")
      p.gravity = side .. (first and "_right" or "_left")
      p.offset_x = first and -M.room or M.room
    else
      p.anchor_edge = (first and "top_" or "bottom_") .. side
      p.gravity = (first and "bottom_" or "top_") .. side
      p.offset_y = first and -M.room or M.room
    end
  end
  return p
end

local function whole(v) return math.max(1, math.ceil(v)) end

--- A layer for one popup: `open(root, options)` takes `morf.overlay.open`'s
--- options (`anchor`, `placement`, `gap`, `escape`, `outside`, `focus`,
--- `except`, `on_close`) and `grab`, or `ghost` to keep what is open
--- showing, taking no input and without the keyboard, while its exit
--- plays, and says whether it opened (not beside an anchor on no surface
--- it can watch for presses); `close(reason)` takes it down and tells
--- `on_close(reason)` ("closed" by default); `drop()` takes it down
--- untold; `at()` is where the popup's top left is on its anchor's
--- surface, once placed. A popup that grabbed the keyboard gives focus
--- back to what had it as it opened, ring and all, unless a press outside
--- closed it.
function M.layer()
  local layer = {}
  -- The surface showing it, and the hidden one that holds it between openings.
  local win, spare, root, told
  local tracked, ghost = {}, false
  -- What had focus as it opened, `{ node, ring }`, when it grabbed the keyboard.
  local before
  local function untrack()
    local list = tracked
    tracked = {}
    for _, node in ipairs(list) do morf.overlay.close(node) end
  end
  local function hide()
    local was = win
    if not was then return end
    win, told, ghost = nil, nil, false
    showing[was] = nil
    untrack()
    was:close()
    spare = was
  end
  -- Closed for `reason`: told, then gone unless told to stay as a ghost;
  -- focus goes back unless a press outside closed it.
  local function closed(reason)
    local tell, back = told, before
    told, ghost, before = nil, false, nil
    untrack()
    if tell then tell(reason) end
    if not ghost then hide() end
    if back and reason ~= "outside" then pcall(morf.focus.set, back.node, back.ring) end
  end
  function layer.open(node, o)
    if o.ghost then
      if win and root == node then
        ghost, told = true, o.on_close
        win:grab_focus(false)
      end
      return
    end
    hide()
    before = nil
    if o.grab == true then
      local had = morf.focus.get()
      if had then before = { node = had, ring = had.visual_focus == true } end
    end
    local mine
    local function heard(reason) if mine and win == mine and not ghost and reason ~= "closed" then closed(reason) end end
    -- A press outside it on the anchor's surface, the anchor and `except` aside.
    if not pcall(morf.overlay.track, o.anchor, { escape = o.escape, outside = o.outside, focus = false,
      restore = false, except = o.except, on_close = heard }) then
      return false
    end
    root = node
    local parent = M.window_of(o.anchor)
    local holder = ui.Item {}
    local frame = ui.Item { x = M.room, y = M.room }
    ui.reparent(frame, holder)
    ui.reparent(root, frame)
    local function size(axis) return whole((root["layout_" .. axis] or 0) + 2 * M.room) end
    local p = M.positioner(o.placement, o.gap)
    mine = morf.window.popup {
      root = holder, anchor = { node = o.anchor, window = parent },
      width = size("width"), height = size("height"),
      anchor_edge = p.anchor_edge, gravity = p.gravity, offset_x = p.offset_x, offset_y = p.offset_y,
      constraints = { flip_x = true, flip_y = true, slide_x = true, slide_y = true },
      grab_focus = o.grab == true, visible = true,
    }
    if spare then spare:destroy() spare = nil end
    win, told, tracked = mine, o.on_close, { root, o.anchor }
    showing[mine] = true
    mine:on_closed(function() if win == mine and not ghost then closed("outside") end end)
    -- Escape and the focus on its own surface.
    morf.overlay.track(root, { escape = o.escape, outside = o.outside, focus = o.focus, restore = false,
      on_close = heard })
    morf.effect("kit.popup.surface." .. tostring(holder), function()
      local w, h = size("width"), size("height")
      if win == mine then mine:size(w, h) end
    end, { owner = holder })
    return true
  end
  function layer.close(reason) if win then closed(reason or "closed") end end
  layer.drop = hide
  function layer.at()
    if not win then return nil end
    local ok, x, y = pcall(function() return win.x, win.y end)
    if ok and x and y then return x + M.room, y + M.room end
  end
  return layer
end

return M
