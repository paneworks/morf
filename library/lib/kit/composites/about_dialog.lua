-- AdwAboutDialog: an application's name, developer, version, icon and
-- links, with pages for what is new, its credits and acknowledgements, its
-- legal text and troubleshooting (Popup, dialog + Navigation).
--
--     local node, about = composites.about_dialog {
--       id = "about", root = surface_root,
--       app_name = "Morf", version = "0.15", icon = "deployed_code",
--       comments = "A UI engine for shells and apps.",
--       links = { { label = "Website", url = "https://morf.dev" }, { label = "Report an issue", url = "..." } },
--       credits = { { title = "Developers", names = { "Ada", "Linus" } }, { title = "Design", names = { "Grace" } } },
--       copyright = "© 2026 The Morf authors", license = "MIT",
--       legal = "Permission is hereby granted, ...",
--       on_link = function(url) end,              -- or on_activate_link(url): true when handled
--     }
--     about.open() about.close() about.show("credits") about.page()
--     about.add_link("Donate", "https://morf.dev/donate") about.add_credit_section("Sponsors", { "Ada" })
--     about.add_acknowledgement_section("Thanks", { "Grace" })
--     about.add_legal_section("Fonts", "© 2026 Adwaita", "mit_x11")
--
-- libadwaita's names work too: `application_name`, `application_icon`,
-- `developer_name`, `release_notes` and `release_notes_version` (a "What's
-- New" page), `support_url` and `issue_url` (links), `debug_info` (a
-- "Troubleshooting" page), `documenters`, `translator_credits`,
-- `appdata_resource_path` (a metainfo file's fields, under the given ones),
-- `other_apps` (`{ appid, name, summary }`, under `other_apps_title`,
-- "Other Apps by <developer>" by default; `add_other_app`),
-- `license_type`, `acknowledgements` and `legal_sections` (`{ title,
-- copyright, license_type, license }`). Sections added after it first
-- opens are not shown. A link opens through lib.kit.uri_launcher unless
-- `on_activate_link(url)` returns true or `on_link(url)` takes it.
--
-- The first page shows the icon, the name, the developer, the version on
-- an accent pill and the comments, over a boxed list of the links and one
-- of the other pages -- "whats_new", "credits", "legal",
-- "troubleshooting" -- a navigation view whose rows push them, each under
-- a back button and its title. A page with nothing to say is left out.
-- `show(page)` goes to a page. Escape or the close button closes the
-- dialog and focus goes back to what opened it. `inline = true` returns
-- the dialog as a node to place. Other fields: `width` (360), `height`
-- (as tall as the first page), `developers`, `designers`, `artists`, `translators` (lists of
-- names, folded into the credits), `website` (a first link),
-- `on_closed(reason)`. Ids: `<id>-pages`, `<id>-row-<page>`,
-- `<id>-link-<n>`, `<id>-back-<page>`, `<id>-close`, `<id>-popup`.
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local navigation = require("lib.kit.archetypes.navigation")
local scroll = require("lib.kit.archetypes.scroll")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local preferences_group = require("lib.kit.composites.rows.preferences_group").make

-- A word on a pill of the accent's tint: the version, the licence.
local function tag(text, height)
  height = height or 24
  local label = widgets.label { text = text, variant = height > 24 and "heading accent" or "caption_heading accent",
    anchors = { center_in = true } }
  return ui.Rect { height = height,
    radius = function()
      local r = tokens.shape("button_radius") or 0
      return r == 0 and 0 or (r >= 9 and height / 2 or r)
    end,
    color = tokens.color("accent_bg", 0.14),
    width = function() return (label.layout_width or 0) + height end, label }
end

-- AppStream description markup as text: paragraphs, and items as bullets.
local function notes_text(markup)
  local s = tostring(markup or "")
  s = s:gsub("%s*</p>%s*", "\n\n"):gsub("%s*<li>%s*", "• "):gsub("%s*</li>%s*", "\n"):gsub("<[^>]+>", "")
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local TITLES = { about = "About", whats_new = "What's New", credits = "Credits", legal = "Legal",
  troubleshooting = "Troubleshooting" }
-- AdwLicense by name, as it shows.
local LICENSES = { gpl_2_0 = "GPL 2.0", gpl_3_0 = "GPL 3.0", lgpl_2_1 = "LGPL 2.1", lgpl_3_0 = "LGPL 3.0",
  bsd = "BSD", mit_x11 = "MIT", artistic = "Artistic", gpl_2_0_only = "GPL 2.0 only", gpl_3_0_only = "GPL 3.0 only",
  lgpl_2_1_only = "LGPL 2.1 only", lgpl_3_0_only = "LGPL 3.0 only", agpl_3_0 = "AGPL 3.0",
  agpl_3_0_only = "AGPL 3.0 only", bsd_3 = "BSD 3", apache_2_0 = "Apache 2.0", mpl_2_0 = "MPL 2.0", ["0bsd"] = "0BSD" }

local M = {}

function M.make(given)
  local spec = {}
  -- `appdata_resource_path`: a metainfo file's fields under the given ones
  -- (AdwAboutDialog.new_from_appdata).
  if given and given.appdata_resource_path then
    local xml = morf.fs.read(given.appdata_resource_path)
    local from = xml and require("lib.kit.archetypes.dialog").appdata(xml, given.release_notes_version)
    for k, v in pairs(from or {}) do spec[k] = v end
  end
  for k, v in pairs(given or {}) do spec[k] = v end
  spec.app_name = spec.app_name or spec.application_name
  spec.icon = spec.icon or spec.application_icon
  local given_license = spec.license
  local id = spec.id
  local W, H = spec.width or 360, spec.height or 0
  local PAD, HEAD = 12, 48
  local PW = W - 2 * PAD
  local menu, nav, content
  local function is_open() return menu ~= nil and menu.is_open() end
  local function close(reason) if menu then menu.close(reason or "closed") end end

  -- What the pages show, from the spec and what was added to it; derived
  -- again when a setter changes the spec.
  local credits, legal_sections, others, links, order = {}, {}, {}, {}, {}
  local added = { credits = {}, legal = {}, others = {}, links = {} }
  local function refill(list, ...)
    for i = #list, 1, -1 do list[i] = nil end
    for _, more in ipairs { ... } do for _, v in ipairs(more) do list[#list + 1] = v end end
  end
  local function pages_now()
    refill(order, { "about" })
    if spec.release_notes then order[#order + 1] = "whats_new" end
    if #credits > 0 then order[#order + 1] = "credits" end
    if spec.legal or spec.license or spec.copyright or #legal_sections > 0 then order[#order + 1] = "legal" end
    if spec.debug_info then order[#order + 1] = "troubleshooting" end
  end
  local function derive()
    spec.license = given_license or (spec.license_type and (LICENSES[spec.license_type] or spec.license_type))
    -- The credits: given sections, then the named roles.
    local roles = {}
    for _, role in ipairs { { "developers", "Code by" }, { "designers", "Design by" }, { "artists", "Artwork by" },
      { "documenters", "Documentation by" }, { "translators", "Translated by" } } do
      if spec[role[1]] and #spec[role[1]] > 0 then roles[#roles + 1] = { title = role[2], names = spec[role[1]] } end
    end
    if spec.translator_credits then
      local names = {}
      for line in tostring(spec.translator_credits):gmatch("[^\n]+") do names[#names + 1] = line end
      roles[#roles + 1] = { title = "Translated by", names = names }
    end
    refill(credits, spec.credits or {}, roles, spec.acknowledgements or {}, added.credits)
    refill(legal_sections, spec.legal_sections or {}, added.legal)
    -- AdwAboutDialog's other apps by the developer: `{ appid, name, summary }`.
    refill(others, spec.other_apps or {}, added.others)
    local named = {}
    if spec.website then named[#named + 1] = { label = "Website", url = spec.website } end
    if spec.support_url then named[#named + 1] = { label = "Support Questions", url = spec.support_url } end
    if spec.issue_url then named[#named + 1] = { label = "Report an Issue", url = spec.issue_url } end
    refill(links, named, spec.links or {}, added.links)
    pages_now()
    -- Without a `height`, as tall as the first page's column.
    if not spec.height then
      local row_h = tokens.space("row_height") or 54
      local lines = spec.comments and math.ceil(#tostring(spec.comments) * 7.6 / math.max(1, PW - 24)) or 0
      H = HEAD + 172 + (spec.developer_name and 24 or 0) + (spec.version and 42 or 0)
        + (spec.comments and 12 + 20 * lines or 0)
        + (#links > 0 and 24 + (row_h + 1) * #links or 0)
        + (#order > 1 and (#links > 0 and 18 or 24) + (row_h + 1) * (#order - 1) or 0) + PAD * 2
        + (#others > 0 and 18 + 28 + (row_h + 4) * #others or 0)
      local root_h = spec.root and (spec.root.layout_height or (type(spec.root.height) == "number" and spec.root.height))
      local max_h = (root_h and root_h > 424) and math.min(620, math.floor(root_h - 64)) or 620
      H = math.max(360, math.min(max_h, H))
    end
  end
  derive()
  local current = morf.signal("kit.composites.about." .. tostring(id) .. "." .. tostring(spec), 1)

  -- A page's column, centred and scrolled below `top`; groups of rows.
  local function space(h) return ui.Item { width = 1, height = h } end
  local function scrolled(top, items)
    local column = { width = W, align = "center" }
    for _, item in ipairs(items) do column[#column + 1] = item end
    column[#column + 1] = space(PAD * 2)
    local node = scroll.make("scrolled_window", { y = top, width = W, height = H - top, clip = true, ui.Column(column) })
    return node
  end
  local function group(title, rows)
    return (preferences_group { title = title, width = PW, rows = rows })
  end
  local function subpage(name, items)
    local back = widgets.button { id = id and (id .. "-back-" .. name) or nil, icon = "arrow_back",
      variant = "flat circular", width = 34, height = 34, x = 7, y = (HEAD - 34) / 2, accessible_name = "Back",
      on_clicked = function() if nav then nav.pop() end end }
    local title = ui.Item { x = 48, width = W - 96, height = HEAD,
      widgets.label { text = TITLES[name], variant = "heading", width = W - 96, horizontal_alignment = "center",
        elide = "right", anchors = { vertical_center = true } } }
    return ui.Item { width = W, height = H, title, back, scrolled(HEAD, items) }
  end

  local function about_page()
    local items = { space(HEAD),
      ui.Rect { width = 128, height = 128,
        radius = function()
          local r = tokens.shape("card_radius") or 0
          return r == 0 and 0 or (r >= 12 and 32 or r)
        end,
        color = tokens.color("accent_bg", 0.14),
        widgets.image { icon = spec.icon or "apps", pixel_size = 72, variant = "accent", anchors = { center_in = true } } },
      space(12),
      widgets.label { text = spec.app_name or "Application", width = PW, horizontal_alignment = "center",
        variant = "title_1", elide = "right" } }
    if spec.developer_name then
      items[#items + 1] = space(4)
      items[#items + 1] = widgets.label { text = spec.developer_name, width = PW, horizontal_alignment = "center" }
    end
    if spec.version then
      items[#items + 1] = space(12)
      items[#items + 1] = tag(spec.version, 30)
    end
    if spec.comments then
      items[#items + 1] = space(12)
      items[#items + 1] = widgets.label { text = spec.comments, width = PW - 24, wrap = true,
        horizontal_alignment = "center" }
    end
    if #links > 0 then
      local rows = {}
      for n, link in ipairs(links) do
        rows[n] = { kind = "action_row", id = id and (id .. "-link-" .. n) or nil, title = tostring(link.label or link.url),
          suffix = widgets.image { icon = link.icon or "open_in_new", pixel_size = 16 },
          on_activated = function()
            if link.on_clicked then link.on_clicked(link) end
            if spec.on_activate_link and spec.on_activate_link(link.url, link) == true then return end
            if spec.on_link then return spec.on_link(link.url, link) end
            require("lib.kit.uri_launcher").launch(link.url)
          end }
      end
      items[#items + 1] = space(24)
      items[#items + 1] = group(nil, rows)
    end
    if #order > 1 then
      local rows = {}
      for n = 2, #order do
        local name = order[n]
        rows[#rows + 1] = { kind = "action_row", id = id and (id .. "-row-" .. name) or nil, title = TITLES[name],
          on_activated = function() if nav then nav.push(name) end end }
      end
      items[#items + 1] = space(#links > 0 and 18 or 24)
      items[#items + 1] = group(nil, rows)
    end
    if #others > 0 then
      local rows = {}
      for n, app in ipairs(others) do
        rows[n] = { kind = "action_row", id = id and (id .. "-other-" .. n) or nil, title = app.name or app.appid,
          subtitle = app.summary, icon = app.icon or "apps",
          suffix = widgets.image { icon = "open_in_new", pixel_size = 16 },
          on_activated = function()
            local url = "appstream://" .. tostring(app.appid)
            if spec.on_activate_link and spec.on_activate_link(url, app) == true then return end
            if spec.on_link then return spec.on_link(url, app) end
            require("lib.kit.uri_launcher").launch(url)
          end }
      end
      items[#items + 1] = space(18)
      items[#items + 1] = group(spec.other_apps_title or (spec.developer_name and ("Other Apps by " .. spec.developer_name))
        or "Other Apps", rows)
    end
    return ui.Item { width = W, height = H, scrolled(0, items) }
  end

  local function credits_page()
    local items = { space(6) }
    for i, section in ipairs(credits) do
      local rows = {}
      for _, name in ipairs(section.names or {}) do rows[#rows + 1] = { kind = "action_row", title = name } end
      if i > 1 then items[#items + 1] = space(18) end
      items[#items + 1] = group(section.title, rows)
    end
    return subpage("credits", items)
  end

  local function legal_page()
    local items = { space(6) }
    local card_pad = 16
    local inner_w = PW - card_pad * 2
    local function make_card(parts)
      local col = ui.Column { x = card_pad, y = card_pad, width = inner_w, gap = 8 }
      for _, p in ipairs(parts) do ui.reparent(p, col) end
      return widgets.box { variant = "card", width = PW,
        height = function() return (col.layout_height or 0) + card_pad * 2 end, col }
    end
    local function block_parts(title, copyright, license, text)
      local parts = {}
      if title then parts[#parts + 1] = widgets.label { text = title, width = inner_w, variant = "heading" } end
      if copyright then parts[#parts + 1] = widgets.label { text = copyright, width = inner_w, wrap = true } end
      if license then
        parts[#parts + 1] = widgets.label { width = inner_w, wrap = true, variant = "dim",
          text = "This application comes with absolutely no warranty. See the " .. license .. " licence for details." }
      end
      if text then parts[#parts + 1] = widgets.label { text = text, width = inner_w, wrap = true, variant = "dim" } end
      return parts
    end
    local main_parts = block_parts(spec.app_name, spec.copyright, spec.license, spec.legal)
    if #main_parts > 0 then items[#items + 1] = make_card(main_parts) end
    for _, section in ipairs(legal_sections) do
      items[#items + 1] = space(12)
      local license = section.license or (section.license_type and (LICENSES[section.license_type] or section.license_type))
      local parts = block_parts(section.title or "", section.copyright, nil, nil)
      if license then parts[#parts + 1] = ui.Item { width = inner_w, height = 24, tag(license) } end
      items[#items + 1] = make_card(parts)
    end
    return subpage("legal", items)
  end

  local function whats_new_page()
    local items = { space(6) }
    if spec.release_notes_version or spec.version then
      items[#items + 1] = widgets.label { text = "Version " .. tostring(spec.release_notes_version or spec.version),
        width = PW, variant = "heading" }
      items[#items + 1] = space(8)
    end
    items[#items + 1] = widgets.label { width = PW, wrap = true, text = notes_text(spec.release_notes) }
    return subpage("whats_new", items)
  end

  local function troubleshooting_page()
    local items = { space(6),
      widgets.label { text = "To assist in troubleshooting, please include the following information.", width = PW,
        wrap = true, variant = "dim" },
      space(8),
      ui.Rect { width = PW, height = 160,
        radius = function() return math.min(10, tokens.shape("button_radius") or 0) end,
        color = tokens.color("window_fg", 0.06), clip = true,
        widgets.label { x = 10, y = 8, width = PW - 20, wrap = true, text = spec.debug_info,
          font_family = function() local m = tokens.type("monospace") return m and m.family or "monospace" end } } }
    if spec.debug_info_filename then
      items[#items + 1] = space(6)
      items[#items + 1] = widgets.label { text = spec.debug_info_filename, width = PW, variant = "caption dim" }
    end
    return subpage("troubleshooting", items)
  end

  local BUILD = { about = about_page, whats_new = whats_new_page, credits = credits_page, legal = legal_page,
    troubleshooting = troubleshooting_page }

  local function build()
    if content then return content end
    pages_now()
    local pages = {}
    for _, name in ipairs(order) do
      pages[name] = name == "about" and BUILD[name]
        or navigation.page { title = TITLES[name], can_pop = true, child = BUILD[name] }
    end
    local pages_node
    pages_node, nav = navigation.make("navigation_view", {
      id = id and (id .. "-pages") or nil, width = W, height = H, pages = pages, current = "about",
      on_current_changed = function(name)
        for n, page in ipairs(order) do if page == name then current:set(n) end end
      end,
    })
    local close_button = not spec.inline and widgets.button { id = id and (id .. "-close") or nil, icon = "close",
      variant = "flat circular titlebutton", width = 32, height = 32, x = W - 40, y = (HEAD - 32) / 2, z = 5,
      accessible_name = "Close", on_clicked = function() close("closed") end } or nil
    content = ui.Item { width = W, height = H, z = 1, clip = true, pages_node, close_button }
    return content
  end

  local handle = {}
  local node
  -- After a set: made again in place when inline, at once while shut, on
  -- its next opening while open.
  local dirty = false
  local function stale()
    derive()
    if spec.inline then
      if content then ui.destroy(content, true) end
      content, nav = nil, nil
      current:set(1)
      node.height = H
      ui.reparent(build(), node)
    elseif is_open() then dirty = true
    else menu, content, nav = nil, nil, nil end
  end
  if spec.inline then
    build()
    node = ui.Item { id = id, x = spec.x, y = spec.y, width = W, height = H, anchors = spec.anchors,
      widgets.box { variant = "card", anchors = { fill = true } }, content }
    handle.open, handle.close = function() end, function() end
    handle.is_open = function() return true end
  else
    local function ensure()
      if menu then return menu end
      build()
      menu = popup.make("about_dialog", {
        id = id and (id .. "-popup") or nil, content = content, width = W, height = H, root = spec.root,
        placement = "center", close_policy = "escape", modal = true, dim = true,
        on_opened = spec.on_opened,
        on_closed = function(reason) if spec.on_closed then spec.on_closed(reason) end end,
      })
      handle.popup = menu
      return menu
    end
    function handle.open(anchor)
      if is_open() then return end
      if dirty then dirty, menu, content, nav = false, nil, nil, nil end
      ensure()
      if nav then nav.pop_to_tag("about") end
      menu.open(anchor)
    end
    handle.close = close
    handle.is_open = is_open
  end
  handle.node = node
  function handle.add_link(label, url) added.links[#added.links + 1] = { label = label, url = url } stale() end
  function handle.add_other_app(appid, name, summary)
    added.others[#added.others + 1] = { appid = appid, name = name, summary = summary }
    stale()
  end
  function handle.add_credit_section(title, names)
    added.credits[#added.credits + 1] = { title = title, names = names }
    stale()
  end
  handle.add_acknowledgement_section = handle.add_credit_section
  function handle.add_legal_section(title, copyright, license_type, license)
    added.legal[#added.legal + 1] = { title = title, copyright = copyright, license_type = license_type,
      license = license }
    stale()
  end
  handle.pages = function() return order end
  -- AdwAboutDialog's properties, by Adw's names, each set making it again.
  local KEY = { application_icon = "icon", application_name = "app_name" }
  for _, f in ipairs { "application_icon", "application_name", "artists", "comments", "copyright", "debug_info",
    "debug_info_filename", "designers", "developer_name", "developers", "documenters", "issue_url", "license_type",
    "other_apps_title", "release_notes", "release_notes_version", "support_url", "translator_credits", "version",
    "website" } do
    handle["get_" .. f] = function() return spec[KEY[f] or f] end
    handle["set_" .. f] = function(v) spec[KEY[f] or f] = v stale() end
  end
  function handle.get_license() return given_license end
  function handle.set_license(text) given_license = text stale() end
  function handle.get_appdata_resource_path() return spec.appdata_resource_path end
  handle.page = function() return order[current:get()] end
  handle.show = function(name)
    build()
    if not nav then return end
    nav.pop_to_tag("about")
    if name ~= "about" then nav.push(name) end
  end
  return node, handle
end

return M
