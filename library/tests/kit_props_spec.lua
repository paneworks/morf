-- Display widgets' libadwaita setters, through widgets.handle(node): each
-- set shows -- an avatar resized, a status page's words and child, a
-- shortcut label's keys, a window title's subtitle, a button's label.
--
--     MORF_SPEC_FILTER=kit_props_spec cargo test -p morf --test lua_specs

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

test.it("rows, groups and pages take their properties again", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local c = require("lib.kit.composites")
    local action_node, action = c.action_row { id = "action", width = 300, title = "Title", subtitle = "Sub" }
    local exp_node, exp = c.expander_row { id = "exp", y = 60, width = 300, title = "More" }
    local button_node, button = c.button_row { id = "brow", y = 120, width = 300, title = "Go" }
    local group_node, group = c.preferences_group { id = "group", x = 320, width = 300, title = "Group",
      rows = { { kind = "action_row", title = "A" }, { kind = "action_row", title = "B" } } }
    local page_node, page = c.preferences_page { id = "page", x = 320, y = 200, width = 300, height = 200 }
    local spin_node, spin = c.spin_row { id = "spin", y = 180, width = 300, title = "N", value = 3 }
    local entry_node, entry = c.entry_row { id = "entry", y = 240, width = 300, title = "E" }
    ui.Item { width = 640, height = 420, action_node, exp_node, button_node, group_node, page_node, spin_node, entry_node }
    morf.ipc.before = function() return group_node.layout_height, exp.get_subtitle() end
    morf.ipc.set = function()
      action.set_use_underline(true) action.set_title_lines(2)
      exp.set_subtitle("Details") exp.set_show_enable_switch(true)
      button.set_start_icon_name("go-next")
      group.set_description("What the group holds") group.set_separate_rows(true)
      page.set_description("About these settings")
      spin.set_wrap(true) spin.set_numeric(true)
      entry.set_max_length(4) entry.set_show_apply_button(true)
      return action.get_title_lines(), exp.get_show_enable_switch(), spin.get_wrap(), entry.get_max_length(),
        group.get_separate_rows(), page.get_description()
    end
    morf.ipc.after = function() return group_node.layout_height end
  ]==], size = { 640, 420 } }
  test.settle(30)
  local h1, sub = test.ipc("before")
  test.eq(sub, nil)
  local lines, switch, wraps, most, separate, about = test.ipc("set")
  test.eq(lines, 2) test.eq(switch, true) test.eq(wraps, true) test.eq(most, 4)
  test.eq(separate, true) test.eq(about, "About these settings")
  test.settle(30)
  test.truthy(test.ipc("after") > h1, "the group grows with its description and gaps")
  test.find("exp-switch")
  test.find("page-description")
end)

test.it("a combo row's drop-down is made again by its setters, its choice kept", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local c = require("lib.kit.composites")
    local node, combo = c.combo_row { id = "combo", width = 360, title = "Fruit", items = { "Apple", "Pear", "Plum" },
      selected = 2 }
    ui.Item { width = 400, height = 200, node }
    morf.ipc.set = function()
      combo.set_use_subtitle(true)
      combo.set_enable_search(true)
      combo.set_search_match_mode("substring")
      return combo.get_selected(), combo.get_use_subtitle(), combo.get_enable_search(), combo.get_search_match_mode(),
        combo.subtitle()
    end
  ]==], size = { 400, 200 } }
  test.settle(30)
  local selected, sub, search, mode, shown = test.ipc("set")
  test.eq(selected, 2) test.eq(sub, true) test.eq(search, true) test.eq(mode, "substring") test.eq(shown, "Pear")
end)

test.it("dialogs, banners, toasts and sheets take their properties again", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local w = require("lib.kit.widgets")
    local c = require("lib.kit.composites")
    morf.surface.width, morf.surface.height = 640, 480
    local root = ui.Item { width = 640, height = 480 }
    local outer = ui.Item { width = 640, height = 480, root }
    local dialog = w.dialog { id = "dlg", root = root, title = "First", body = "B", content_width = 300 }
    local about_node, about = c.about_dialog { id = "about", inline = true, app_name = "One", width = 320, height = 400 }
    ui.reparent(about_node, root)
    local banner_node, banner = c.banner { id = "banner", width = 400, title = "Offline", revealed = false }
    local sheet_node, sheet = w.bottom_sheet { id = "sheet", width = 400, height = 300,
      sheet = ui.Item { width = 10, height = 120 }, content = ui.Item {} }
    ui.reparent(banner_node, root) ui.reparent(sheet_node, root)
    local toast = w.toast { title = "Saved" }
    morf.ipc.open = function() dialog.open() end
    morf.ipc.set = function()
      dialog.set_title("Second")
      dialog.set_content_width(420)
      local swapped = ui.Item { id = "swapped", width = 200, height = 80 }
      dialog.set_child(swapped)
      about.set_application_name("Two")
      about.set_developers { "Ada" }
      banner.set_title("Online") banner.set_revealed(true) banner.set_use_markup(true)
      sheet.set_full_width(false) sheet.set_align(0) sheet.set_show_drag_handle(false)
      toast.set_title("Kept") toast.set_timeout(0)
      sheet.set_open(true)
      assert(dialog.get_content_width() == 420, "content width as set")
      assert(sheet.get_open() == true, "open as set, before the slide ends")
      return dialog.get_title(), dialog.get_child() == swapped, about.get_application_name(), about.pages()[2],
        banner.get_revealed(), sheet.get_full_width(), toast.get_title(), toast.get_timeout()
    end
    return outer
  ]==], size = { 640, 480 } }
  test.settle(20)
  test.ipc("open") test.settle(400)
  local title, swapped, name, second, revealed, full, toast, timeout = test.ipc("set")
  test.eq(title, "Second") test.eq(swapped, true) test.eq(name, "Two") test.eq(second, "credits")
  test.eq(revealed, true) test.eq(full, false) test.eq(toast, "Kept") test.eq(timeout, 0)
  test.settle(30)
  test.eq(math.floor(test.get("dlg").width), 420)
  test.find("swapped")
end)

test.it("pages, header bars, clamps and split views take their properties again", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local w = require("lib.kit.widgets")
    local navigation = require("lib.kit.archetypes.navigation")
    local adaptive = require("lib.kit.archetypes.adaptive")
    local stack_node, stack = navigation.make("view_stack", { id = "stack", width = 300, height = 200,
      pages = { one = navigation.page { title = "One", child = function() return ui.Item {} end },
        two = navigation.page { title = "Two", child = function() return ui.Item {} end } } })
    local switcher = w.view_switcher { id = "switch", y = 210, width = 300, stack = stack }
    local header_node = w.header_bar { id = "hb", y = 260, width = 400, title = "Title" }
    local header = w.handle(header_node)
    local clamp_node, clamp = adaptive.clamp { y = 320, width = 400, height = 40, maximum_size = 300,
      child = ui.Item { id = "clamped", height = 40 } }
    local split_node, split = w.overlay_split_view { id = "split", x = 420, width = 400, height = 300,
      sidebar = ui.Item {}, content = ui.Item {} }
    morf.ipc.set = function()
      stack.find_page("two").set_badge_number(3)
      stack.find_page("one").set_title("First")
      header.set_show_title(false) header.set_centering_policy("strict")
      clamp.set_maximum_size(200)
      split.set_collapsed(true) split.set_sidebar_position("end") split.set_pin_sidebar(true)
      local swapped = ui.Item { id = "swapped" }
      split.set_content(swapped)
      return stack.find_page("two").get_badge_number(), stack.find_page("one").title, header.get_show_title(),
        clamp.get_maximum_size(), split.get_collapsed(), split.get_sidebar_position(), split.get_content() == swapped
    end
    return ui.Item { width = 840, height = 400, stack_node, switcher, header_node, clamp_node, split_node }
  ]==], size = { 840, 400 } }
  test.settle(30)
  local badge, title, shown, max, collapsed, position, swapped = test.ipc("set")
  test.eq(badge, 3) test.eq(title, "First") test.eq(shown, false) test.eq(max, 200)
  test.eq(collapsed, true) test.eq(position, "end") test.eq(swapped, true)
  test.settle(30)
  test.eq(math.floor(test.get("clamped").width), 200)
  test.find("swapped")
end)

test.it("sidebars, tabs, split buttons and shortcut items take their properties again", function()
  test.load { source = [==[
    local ui = require("morf.ui")
    package.loaded.kit = require("lib.kit.skins.default").make {}
    local w = require("lib.kit.widgets")
    local c = require("lib.kit.composites")
    local item = w.sidebar_item { key = "inbox", title = "Inbox" }
    local section = w.sidebar_section { title = "Mail", items = { item } }
    local side_node, side = c.sidebar { id = "side", width = 240, height = 300, sections = { section } }
    local view_node, view = w.tab_view { id = "tv", x = 260, width = 400, height = 200 }
    local bar_node, bar = c.tab_bar { id = "bar", x = 260, y = 210, width = 400, view = view, autohide = false }
    local overview_node, overview = c.tab_overview { id = "ov", x = 260, y = 260, width = 400, height = 200, view = view }
    local split_node, split = c.split_button { id = "split", y = 320, label = "Save", items = { { label = "As" } } }
    local keys_node = c.shortcuts_item { id = "keys", y = 370, width = 240, title = "Save", accelerator = "Ctrl+S" }
    local keys = w.handle(keys_node)
    morf.ipc.set = function()
      item.set_title("Letters") item.set_subtitle("3 new")
      section.set_title("Post")
      side.set_placeholder(ui.Item { id = "empty", width = 10, height = 10 })
      bar.set_expand_tabs(false) bar.set_inverted(true)
      overview.set_enable_new_tab(true) overview.set_inverted(true)
      split.set_label("Keep") split.set_icon_name("document-save")
      keys.set_accelerator("Ctrl+Shift+S")
      return item.get_title(), item.get_index(), section.get_title(), bar.get_inverted(), overview.get_enable_new_tab(),
        split.get_label(), keys.get_accelerator()
    end
    return ui.Item { width = 700, height = 480, side_node, view_node, bar_node, overview_node, split_node, keys_node }
  ]==], size = { 700, 480 } }
  test.settle(30)
  local title, index, section, inverted, new_tab, label, accel = test.ipc("set")
  test.eq(title, "Letters") test.eq(index, 1) test.eq(section, "Post") test.eq(inverted, true)
  test.eq(new_tab, true) test.eq(label, "Keep") test.eq(accel, "Ctrl+Shift+S")
  test.settle(30)
  test.find("split")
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
