-- Display widgets' libadwaita setters, through widgets.handle(node): each
-- set shows -- an avatar resized, a status page's words and child, a
-- shortcut label's keys, a window title's subtitle, a button's label.
--
--     morf test --no-dbus library/tests/kit_props_spec.lua

local test = morf.test

local HOST = [[
  local ui = require("morf.ui")
  package.loaded.kit = require("lib.kit.skins.default").make {}
  local w = require("lib.kit.widgets")
  local root
  local avatar = w.avatar { id = "avatar", text = "Ada Lovelace", size = 32 }
  local status = w.status_page { id = "status", y = 60, width = 300, title = "Empty" }
  local keys = w.shortcut_label { id = "keys", y = 400, accelerator = "Ctrl+S" }
  local title = w.window_title { id = "title", x = 300, y = 400, width = 200, title = "Files" }
  local content = w.button_content { id = "content", x = 300, y = 450, label = "Go", icon_name = "go-next" }
  local bin = w.bin { id = "bin", x = 500, y = 10, child = ui.Rect { id = "first", width = 5, height = 5 } }
  root = ui.Item { width = 700, height = 500, avatar, status, keys, title, content, bin }
  local H = w.handle
  morf.ipc.sizes = function()
    return avatar.layout_width, status.layout_height, keys.layout_width, title.layout_height, content.layout_width
  end
  morf.ipc.set = function()
    H(avatar).set_size(64)
    H(avatar).set_text("Grace Hopper")
    H(status).set_description("Nothing here yet")
    H(status).set_child(ui.Rect { id = "status-child", width = 40, height = 40 })
    H(keys).set_accelerator("Ctrl+Shift+Alt+S")
    H(title).set_subtitle("~/Documents")
    H(content).set_label("Go somewhere else")
    H(bin).set_child(ui.Rect { id = "second", width = 5, height = 5 })
    return H(avatar).get_text(), H(status).get_title(), H(bin).get_child() ~= nil
  end
  morf.ipc.texture = function() local pic = H(avatar).draw_to_texture(2) pic.id = "pic" ui.reparent(pic, root) end
]]

test.it("a display widget's setters show at once", function()
  test.load { source = HOST, size = { 700, 500 } }
  test.settle(30)
  local a, s, k, t, c = test.ipc("sizes")
  local text, got_title, has_child = test.ipc("set")
  test.eq(text, "Grace Hopper") test.eq(got_title, "Empty") test.eq(has_child, true)
  test.settle(30)
  local a2, s2, k2, t2, c2 = test.ipc("sizes")
  test.eq(a, 32) test.eq(a2, 64)
  test.truthy(s2 > s, "the status page grows: " .. s .. " -> " .. s2)
  test.truthy(k2 > k, "more keys: " .. k .. " -> " .. k2)
  test.truthy(t2 > t, "a subtitle line: " .. t .. " -> " .. t2)
  test.truthy(c2 > c, "a longer label: " .. c .. " -> " .. c2)
  test.find("status-child")
  test.find("second")
end)

test.it("what an effect reads untracked does not run it again", function()
  test.load { source = [==[
    local props = require("lib.kit.props")
    local a, b = morf.signal("spec.a", 0), morf.signal("spec.b", 0)
    local runs = 0
    morf.effect("spec.untracked", function()
      a:get()
      props.untracked(function() return b:get() end)
      runs = runs + 1
    end)
    morf.ipc.bump = function(which) if which == "a" then a:set(a:get() + 1) else b:set(b:get() + 1) end end
    morf.ipc.runs = function() return runs end
  ]==], size = { 100, 100 } }
  test.settle(10)
  test.eq(test.ipc("runs"), 1)
  test.ipc("bump", "b") test.settle(10)
  test.eq(test.ipc("runs"), 1)
  test.ipc("bump", "a") test.settle(10)
  test.eq(test.ipc("runs"), 2)
end)

test.it("an avatar drawn again keeps what was set", function()
  test.load { source = HOST, size = { 700, 500 } }
  test.settle(30)
  test.ipc("set")
  test.settle(30)
  test.ipc("texture")
  test.settle(30)
  test.eq(test.get("pic").height, 128)
end)
