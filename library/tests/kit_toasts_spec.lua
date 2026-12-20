-- Toasts by libadwaita's rules (morf-kit's toasts.rs): one at a time, a
-- normal one waiting its turn, a high-priority one shown at once with the
-- shown one sent back to the head; timeouts in virtual time, held while the
-- pointer is over the toast; the button, dismiss and dismiss_all; and a
-- banner's button style.
--
--     MORF_SPEC_FILTER=kit_toasts_spec cargo test -p morf --test lua_specs

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  local kit = require("lib.kit.skins.default").make {}
  package.loaded.kit = kit
  local w = require("lib.kit.widgets")
  local root = ui.Item { width = 800, height = 600 }
  local _, toasts = w.toast_overlay { id = "toasts", root = root }
  local log = {}
  local function note(s) log[#log + 1] = s end
  local made = {}
  morf.ipc.add = function(key, priority, timeout, button)
    made[key] = toasts.add_toast(w.toast { key = key, title = "Toast " .. key, priority = priority,
      timeout = timeout, button_label = button,
      on_button_clicked = function() note("button:" .. key) end,
      on_dismissed = function(_, reason) note("gone:" .. key .. ":" .. reason) end })
  end
  morf.ipc.dismiss = function(key) made[key]:dismiss() end
  morf.ipc.dismiss_all = function() toasts.dismiss_all() end
  morf.ipc.state = function()
    return toasts.t.current, table.concat(toasts.queue(), ","), toasts.count()
  end
  morf.ipc.log = function() local s = table.concat(log, " ") log = {} return s end
  local _, banner = w.banner { id = "banner", y = 0, width = 400, title = "Offline", button_label = "Retry",
    button_style = "suggested", on_button_clicked = function() note("retry") end }
  ui.reparent(banner.node, root)
  morf.ipc.banner = function() return banner.button_style end
]]

local function load() test.load { source = HOST, size = { 800, 600 } } test.settle(100) end

test.it("normal toasts wait their turn; one shows at a time", function()
  load()
  test.ipc("add", "a", "normal", 2) test.ipc("add", "b", "normal", 2) test.settle(300)
  local current, queue, count = test.ipc("state")
  test.eq(current, "a") test.contains(queue, "b") test.eq(count, 2)
  test.truthy(test.find("toasts-toast-a"))
  test.falsy(test.find("toasts-toast-b"), "the next waits")
  test.advance(2100) test.settle(300)
  test.eq(test.ipc("log"), "gone:a:timeout")
  test.eq((test.ipc("state")), "b")
  test.advance(2100) test.settle(300)
  test.eq(test.ipc("log"), "gone:b:timeout")
  test.eq((test.ipc("state")), "")
end)

test.it("a high-priority toast shows at once and sends the shown one back", function()
  load()
  test.ipc("add", "a", "normal", 0) test.ipc("add", "b", "normal", 0) test.settle(200)
  test.ipc("add", "urgent", "high", 0) test.settle(300)
  local current, queue = test.ipc("state")
  test.eq(current, "urgent") test.eq(queue, "a,b")
  test.ipc("dismiss", "urgent") test.settle(300)
  test.eq(test.ipc("log"), "gone:urgent:dismissed")
  test.eq((test.ipc("state")), "a", "the one sent back comes first")
end)

test.it("a pointer over the toast holds its timeout", function()
  load()
  test.ipc("add", "a", "normal", 1) test.settle(300)
  local box = test.get("toasts-toast-a")
  test.move(box.x + 20, box.y + box.height / 2) test.settle(50)
  test.advance(3000) test.settle(100)
  test.eq((test.ipc("state")), "a", "held")
  test.move(5, 5) test.settle(50)
  test.advance(600) test.settle(50)
  test.eq((test.ipc("state")), "a", "let go, the whole timeout again")
  test.advance(600) test.settle(300)
  test.eq(test.ipc("log"), "gone:a:timeout")
end)

test.it("the button and the close button dismiss; dismiss_all clears the queue", function()
  load()
  test.ipc("add", "a", "normal", 0, "Undo") test.ipc("add", "b", "normal", 0) test.ipc("add", "c", "normal", 0)
  test.settle(300)
  local b = test.get("toasts-button-a")
  test.click(b.x + b.width / 2, b.y + b.height / 2) test.settle(300)
  test.eq(test.ipc("log"), "button:a gone:a:button")
  local close = test.get("toasts-close-b")
  test.click(close.x + close.width / 2, close.y + close.height / 2) test.settle(300)
  test.eq(test.ipc("log"), "gone:b:dismissed")
  test.ipc("add", "d", "normal", 0) test.ipc("dismiss_all") test.settle(300)
  test.eq(test.ipc("log"), "gone:c:dismissed gone:d:dismissed")
  test.eq(select(3, test.ipc("state")), 0)
end)

test.it("a banner's button takes its style", function()
  load()
  test.eq(test.ipc("banner"), "suggested")
  local b = test.get("banner-button")
  test.click(b.x + b.width / 2, b.y + b.height / 2) test.settle(50)
  test.eq(test.ipc("log"), "retry")
end)
