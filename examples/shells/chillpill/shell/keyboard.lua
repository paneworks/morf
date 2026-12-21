-- A layer surface of its own that takes the keyboard while it is open:
-- the launcher's, the clipboard's, the wallpapers' and the password's.

local morf = require("morf")
local ui = require("morf.ui")

local keyboard = {}

--- `spec`: `name`, `width`, `height`, `build()` its content,
--- `on_open()`; `mount(holder, build, window)` places what it builds.
--- Returns a handle with `open`, `close`, `toggle` and `is_open`.
function keyboard.surface(spec, mount)
  local holder = ui.Item { width = spec.width, height = spec.height }
  local window = morf.window.layer { namespace = "chillpill-" .. spec.name, layer = "overlay",
    keyboard_focus = "exclusive", width = spec.width, height = spec.height, visible = false, root = holder }
  mount(holder, spec.build, window)
  local shown = morf.signal("chillpill." .. spec.name .. ".open", false)
  local handle = {}
  function handle.open()
    if spec.on_open then spec.on_open() end
    window:open()
    shown:set(true)
  end
  function handle.close()
    window:close()
    shown:set(false)
  end
  function handle.toggle()
    if shown:get() then handle.close() else handle.open() end
    return shown:get()
  end
  function handle.is_open() return shown:get() end
  return handle
end

return keyboard
