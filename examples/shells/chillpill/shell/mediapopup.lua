-- The media popup: the track that just started, for a moment, under the
-- pill -- its art, title and artist over the player's controls, gone again
-- after `mediaPopupDuration`.

local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local composites = require("lib.kit.composites")
local config = require("config")
local services = require("services")

local mediapopup = {}

mediapopup.shown = morf.signal("chillpill.mediapopup.shown", false)

local W, ART, PAD = 420, 72, 14
local serial = 0

local function track()
  local p = services.player()
  if not p or p.title == "" then return nil end
  return p.title .. "\n" .. table.concat(p.artist or {}, ", ")
end

local function art()
  local p = services.player()
  local url = p and p.art_url or ""
  return url:match("^file://(.+)$") or ""
end

--- Shows the popup for `mediaPopupDuration`.
function mediapopup.show()
  serial = serial + 1
  local mine = serial
  mediapopup.shown:set(true)
  morf.time.timer(config.mediaPopupDuration, function()
    if serial == mine then mediapopup.shown:set(false) end
  end, false)
end

local last
morf.effect("chillpill.mediapopup.track", function()
  local now = track()
  if now and last ~= nil and now ~= last then mediapopup.show() end
  last = now or ""
end)

--- The popup, `top` px down, unless `hidden()`. Returns the node.
function mediapopup.build(top, hidden)
  local function field(name) return function() local p = services.player() return p and p[name] or 0 end end
  local text_w = W - ART - 3 * PAD
  local body = ui.Column { x = PAD, y = PAD, gap = 10,
    ui.Row { gap = PAD, align = "center",
      ui.Item { width = ART, height = ART,
        widgets.image { width = ART, height = ART, fit = "cover", radius = 8, source = art,
          visible = function() return art() ~= "" end },
        (widgets.image { icon = "music_note", pixel_size = 32, anchors = { center_in = true },
          visible = function() return art() == "" end }) },
      ui.Column { gap = 4,
        widgets.label { variant = "heading", width = text_w, elide = "right",
          text = function() local p = services.player() return p and p.title or "" end },
        widgets.label { variant = "dim", width = text_w, elide = "right",
          text = function() local p = services.player() return p and table.concat(p.artist or {}, ", ") or "" end } } },
    (composites.media_controls { id = "chillpill-popup-player", width = W - 2 * PAD, volume = false,
      playing = function() local p = services.player() return p ~= nil and p.playing end,
      position = field("position"), length = field("length"),
      on_play_pause = function() services.media.play_pause() end,
      on_previous = function() services.media.previous() end,
      on_next = function() services.media.next() end,
      on_seek = function(seconds) services.media.set_position(seconds) end }) }
  return widgets.box { id = "chillpill-mediapopup", variant = "card", orientation = "vertical",
    visible = function() return mediapopup.shown:get() and services.player() ~= nil and not hidden() end,
    anchors = { top = true, horizontal_center = true, top_margin = top },
    ui.Item { width = W, height = function() return (body.layout_height or 0) + 2 * PAD end, body } }
end

return mediapopup
