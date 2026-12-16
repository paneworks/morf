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
--       on_link = function(url) end,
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
-- `license_type`, `acknowledgements` and `legal_sections` (`{ title,
-- copyright, license_type, license }`). Sections added after it first
-- opens are not shown.
--
-- The pages -- "about", "credits", "legal" -- are a view stack under a
-- view switcher: a press on a tab, Ctrl+Tab / Ctrl+Shift+Tab, or
-- `show(page)` changes the page, which slides in from its side. A page
-- with nothing to say (no credits, no legal text or licence) is left
-- out. Escape or the close button closes the dialog and focus goes back to
-- what opened it. `inline = true` returns the dialog as a node to place.
-- Other fields: `width` (420), `height` (460), `developers`, `designers`,
-- `artists`, `translators` (lists of names, folded into the credits),
-- `website` (a first link), `on_closed(reason)`. Ids: `<id>-tabs`,
-- `<id>-tab-<n>`, `<id>-pages`, `<id>-link-<n>`, `<id>-close`,
-- `<id>-popup`.
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local selection = require("lib.kit.archetypes.selection")
local navigation = require("lib.kit.archetypes.navigation")
local scroll = require("lib.kit.archetypes.scroll")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

-- A word on a pill of the accent's tint: the version, the licence.
local function tag(text)
  local label = widgets.label { text = text, variant = "caption_heading accent", anchors = { center_in = true } }
  return ui.Rect { height = 24, radius = 12, color = tokens.color("accent_bg", 0.14),
    width = function() return (label.layout_width or 0) + 20 end, label }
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

local function make(given)
  local spec = {}
  for k, v in pairs(given or {}) do spec[k] = v end
  spec.app_name = spec.app_name or spec.application_name
  spec.icon = spec.icon or spec.application_icon
  spec.license = spec.license or (spec.license_type and (LICENSES[spec.license_type] or spec.license_type))
  local id = spec.id
  local W, H = spec.width or 420, spec.height or 460
  local PAD = 16
  local TAB_H = 64
  local PAGE_Y = PAD + TAB_H + 4
  local PW, PH = W - 2 * PAD, H - PAGE_Y - PAD
  local menu, nav, content
  local function is_open() return menu ~= nil and menu.is_open() end
  local function close(reason) if menu then menu.close(reason or "closed") end end

  -- The credits: given sections, then the named roles.
  local credits = {}
  for _, section in ipairs(spec.credits or {}) do credits[#credits + 1] = section end
  for _, role in ipairs { { "developers", "Developers" }, { "designers", "Design" }, { "artists", "Artwork" },
    { "documenters", "Documentation" }, { "translators", "Translation" } } do
    if spec[role[1]] and #spec[role[1]] > 0 then credits[#credits + 1] = { title = role[2], names = spec[role[1]] } end
  end
  if spec.translator_credits then
    local names = {}
    for line in tostring(spec.translator_credits):gmatch("[^\n]+") do names[#names + 1] = line end
    credits[#credits + 1] = { title = "Translated by", names = names }
  end
  for _, section in ipairs(spec.acknowledgements or {}) do credits[#credits + 1] = section end
  local legal_sections = {}
  for _, section in ipairs(spec.legal_sections or {}) do legal_sections[#legal_sections + 1] = section end
  local links = {}
  if spec.website then links[#links + 1] = { label = "Website", url = spec.website } end
  if spec.support_url then links[#links + 1] = { label = "Support Questions", url = spec.support_url } end
  if spec.issue_url then links[#links + 1] = { label = "Report an Issue", url = spec.issue_url, icon = "bug_report" } end
  for _, link in ipairs(spec.links or {}) do links[#links + 1] = link end
  local order = {}
  local function pages_now()
    for i = #order, 1, -1 do order[i] = nil end
    order[1] = "about"
    if spec.release_notes then order[#order + 1] = "whats_new" end
    if #credits > 0 then order[#order + 1] = "credits" end
    if spec.legal or spec.license or spec.copyright or #legal_sections > 0 then order[#order + 1] = "legal" end
    if spec.debug_info then order[#order + 1] = "troubleshooting" end
  end
  pages_now()
  local current = morf.signal("kit.composites.about." .. tostring(id) .. "." .. tostring(spec), 1)

  local function scrolled(column)
    local node = scroll.make("scrolled_window", { width = PW, height = PH, clip = true, column })
    return node
  end

  local function about_page()
    local mark = ui.Rect { width = 72, height = 72, radius = 20, color = tokens.color("accent_bg", 0.16),
      widgets.image { icon = spec.icon or "apps", pixel_size = 42, variant = "accent", anchors = { center_in = true } } }
    local column = { width = PW, gap = 8, align = "center", mark,
      widgets.label { text = spec.app_name or "Application", width = PW, horizontal_alignment = "center",
        variant = "title_1", elide = "right" },
    }
    if spec.developer_name then
      column[#column + 1] = widgets.label { text = spec.developer_name, width = PW, horizontal_alignment = "center",
        variant = "dim" }
    end
    if spec.version then column[#column + 1] = tag(spec.version) end
    if spec.comments then
      column[#column + 1] = widgets.label { text = spec.comments, width = PW - 24, wrap = true,
        horizontal_alignment = "center", variant = "dim" }
    end
    if #links > 0 then
      local row = { gap = 8, align = "center" }
      for n, link in ipairs(links) do
        local label = tostring(link.label or link.url)
        row[#row + 1] = widgets.button { id = id and (id .. "-link-" .. n) or nil, variant = "flat", label = label,
          icon = link.icon or "open_in_new", height = 34, accessible_name = label, accessible_role = "link",
          on_clicked = function()
            if link.on_clicked then link.on_clicked(link) end
            if spec.on_link then spec.on_link(link.url, link) end
          end }
      end
      column[#column + 1] = ui.Item { width = 1, height = 4 }
      column[#column + 1] = ui.Flex { direction = "row", wrap = true, justify = "center", gap = 8, width = PW,
        table.unpack(row) }
    end
    return scrolled(ui.Column(column))
  end

  local function credits_page()
    local column = { width = PW, gap = 6 }
    for i, section in ipairs(credits) do
      if i > 1 then column[#column + 1] = ui.Item { width = 1, height = 8 } end
      column[#column + 1] = widgets.label { text = section.title or "", variant = "heading" }
      for _, name in ipairs(section.names or {}) do
        column[#column + 1] = widgets.label { text = name, width = PW, elide = "right" }
      end
    end
    return scrolled(ui.Column(column))
  end

  local function legal_page()
    local column = { width = PW, gap = 8 }
    if spec.copyright then column[#column + 1] = widgets.label { text = spec.copyright, width = PW, wrap = true } end
    if spec.license then
      column[#column + 1] = ui.Row { gap = 8, align = "center",
        widgets.label { text = "Licence", variant = "heading" }, tag(spec.license) }
    end
    if spec.legal then
      column[#column + 1] = widgets.label { text = spec.legal, width = PW, wrap = true, variant = "dim" }
    end
    for _, section in ipairs(legal_sections) do
      column[#column + 1] = ui.Item { width = 1, height = 8 }
      column[#column + 1] = widgets.label { text = section.title or "", variant = "heading" }
      if section.copyright then column[#column + 1] = widgets.label { text = section.copyright, width = PW, wrap = true } end
      local license = section.license or (section.license_type and (LICENSES[section.license_type] or section.license_type))
      if license then column[#column + 1] = tag(license) end
    end
    return scrolled(ui.Column(column))
  end

  local function whats_new_page()
    local column = { width = PW, gap = 8 }
    if spec.release_notes_version or spec.version then
      column[#column + 1] = widgets.label { text = "Version " .. tostring(spec.release_notes_version or spec.version),
        variant = "heading" }
    end
    column[#column + 1] = widgets.label { width = PW, wrap = true, text = notes_text(spec.release_notes) }
    return scrolled(ui.Column(column))
  end

  local function troubleshooting_page()
    return scrolled(ui.Column { width = PW, gap = 8,
      widgets.label { text = "To assist in troubleshooting, please include the following information.", width = PW,
        wrap = true, variant = "dim" },
      ui.Rect { width = PW, height = 160, radius = 8, color = tokens.color("window_fg", 0.06), clip = true,
        widgets.label { x = 10, y = 8, width = PW - 20, wrap = true, text = spec.debug_info, font_family = "monospace" } },
      widgets.label { text = spec.debug_info_filename or "", variant = "caption dim",
        visible = spec.debug_info_filename ~= nil } })
  end

  local BUILD = { about = about_page, whats_new = whats_new_page, credits = credits_page, legal = legal_page,
    troubleshooting = troubleshooting_page }

  local function build()
    if content then return content end
    pages_now()
    local pages = {}
    for _, name in ipairs(order) do pages[name] = BUILD[name] end
    local pages_node
    pages_node, nav = navigation.make("view_stack", {
      id = id and (id .. "-pages") or nil, x = PAD, y = PAGE_Y, width = PW, height = PH,
      order = order, pages = pages, current = order[1],
      on_current_changed = function(name)
        for n, page in ipairs(order) do if page == name then current:set(n) end end
      end,
    })
    local names = {}
    for n, page in ipairs(order) do names[n] = { name = TITLES[page], label = TITLES[page] } end
    local TW = W - 2 * PAD - (spec.inline and 0 or 44)
    local tabs = selection.make("view_switcher", {
      id = id and (id .. "-tabs") or nil, x = PAD, y = PAD, items = names, orientation = "horizontal",
      width = TW, height = TAB_H,
      item_width = math.floor(TW / #names), item_height = TAB_H, press_activates = true,
      item_id = id and function(n) return id .. "-tab-" .. n end or nil,
      current = function() return current:get() end,
      on_current_changed = function(n) if order[n] and nav then nav.go(order[n]) end end,
      accessible_name = "Pages",
    })
    local close_button = not spec.inline and widgets.button { id = id and (id .. "-close") or nil, icon = "close",
      variant = "flat circular", width = 34, height = 34, x = W - PAD - 34, y = PAD + 2, accessible_name = "Close",
      on_clicked = function() close("closed") end } or nil
    content = ui.Item { width = W, height = H, z = 1, tabs, close_button, pages_node }
    return content
  end

  local handle = {}
  local node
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
      ensure()
      if nav then nav.go(order[1]) end
      menu.open(anchor)
    end
    handle.close = close
    handle.is_open = is_open
  end
  handle.node = node
  function handle.add_link(label, url) links[#links + 1] = { label = label, url = url } end
  function handle.add_credit_section(title, names) credits[#credits + 1] = { title = title, names = names } end
  handle.add_acknowledgement_section = handle.add_credit_section
  function handle.add_legal_section(title, copyright, license_type, license)
    legal_sections[#legal_sections + 1] = { title = title, copyright = copyright, license_type = license_type,
      license = license }
  end
  handle.pages = function() return order end
  handle.page = function() return order[current:get()] end
  handle.show = function(name) build() if nav then nav.go(name) end end
  return node, handle
end

return { make = make }
