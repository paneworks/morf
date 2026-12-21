-- Writes docs/UI.md's widgets chapter reference sections from the contract
-- (library/lib/kit/contract.lua, its archetypes' lists read from morf-kit)
-- and the head comments of the archetype modules and composites, so the
-- guide says what the code does:
--
--     cargo run -p morf --example morf_dev -- lua tools/widgets_guide.lua > /tmp/widgets.md
--
-- Run from the repository root.
local morf = require("morf")
local contract = require("lib.kit.contract")

local function head(path)
  local text = morf.fs.read(path)
  if not text then return "" end
  local out = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local comment = line:match("^%-%-%s?(.*)$")
    if not comment then break end
    out[#out + 1] = comment
  end
  -- An indented block (`--     code`) is a code example.
  local md, code = {}, false
  for _, line in ipairs(out) do
    local is_code = line:match("^    ") ~= nil
    if is_code and not code then md[#md + 1] = "```lua" code = true end
    if not is_code and code and line ~= "" then
      while md[#md] == "" do md[#md] = nil end
      md[#md + 1] = "```"
      md[#md + 1] = ""
      code = false
    end
    md[#md + 1] = is_code and line:sub(5) or line
  end
  if code then md[#md + 1] = "```" end
  return table.concat(md, "\n")
end

local function list(t) return t and table.concat(t, ", ") or "" end

local function handlers(signals)
  local out = {}
  for i, signal in ipairs(signals) do out[i] = "on_" .. signal end
  return list(out)
end

local function names(entries)
  local out = {}
  for _, e in ipairs(entries) do
    out[#out + 1] = "`" .. e.name .. "`" .. (e.variants and (" (" .. list(e.variants) .. ")") or "")
  end
  return table.concat(out, ", ")
end

local function file_of(name) return (name:gsub("(%l)(%u)", "%1_%2"):lower()) end
local ORDER = { "Press", "Range", "Plane", "Selection", "Popup", "TextField", "Scroll", "Collection", "Disclosure",
  "Drag", "Navigation", "Shell" }
local ROWS = { action_row = true, switch_row = true, combo_row = true, entry_row = true, password_entry_row = true,
  spin_row = true, expander_row = true, button_row = true, preferences_group = true, preferences_page = true,
  preferences_row = true }

local out = {}
local function p(s) out[#out + 1] = s or "" end

local function archetype(name, a)
  p()
  p("#### " .. name .. (a.adw and (" (" .. a.adw .. ")") or ""))
  p()
  p("| | |")
  p("|---|---|")
  p("| roles | " .. list(a.roles) .. " |")
  p("| settings | " .. list(a.settings) .. " |")
  p("| state | " .. list(a.state) .. " |")
  if a.tools then p("| tools | " .. list(a.tools) .. " |") end
  if a.surface then p("| surface | " .. a.surface .. " |") end
  p("| signals | " .. handlers(a.signals) .. " |")
  p("| keys | " .. (#a.keys > 0 and list(a.keys) or "none") .. " |")
  p("| slots | " .. list(a.slots) .. " |")
  if #a.widgets > 0 then p("| widgets | " .. names(a.widgets) .. " |") end
  p()
  p(head("library/lib/kit/archetypes/" .. file_of(name) .. ".lua"))
end

p("### The archetypes")
p()
p("Each archetype below, as morf-kit gives it: its accessible roles, the settings it")
p("takes, its state (fields of `t`), the signals it raises (each to the spec's")
p("`on_<signal>`), the keys it answers, the slots its skin fills and the widgets made")
p("from it, with their variants -- then how its module is used. Every widget is made")
p("through `lib.kit.widgets`: `widgets.<name> { ... }`.")
local archetypes = contract.archetypes()
for _, name in ipairs(ORDER) do archetype(name, archetypes[name]) end

p()
p("### Shell archetypes")
p()
p("What a desktop shell is made of, from morf-kit's desktop state machines, in")
p("the same tables: each for the surface it names, made through")
p("`lib.kit.widgets` like the rest. Every skin draws every slot of each, the")
p("base's in `skins/base/draw/desktop/`, a package's own over them")
p("(`check.shell(kit)` lists what a kit leaves undrawn).")
local SHELL = { "Panel", "AppDock", "Launcher", "Workspaces", "TrayItem", "Notification", "NotificationList", "Osd",
  "QuickTile", "AuthForm", "Greeter", "Keyboard", "WindowSwitcher", "Backdrop" }
for _, name in ipairs(SHELL) do archetype(name, contract.shell.archetypes[name]) end

p()
p("### Display widgets")
p()
p("No input, each drawn by the current theme's skin of its name")
p("(`widgets.<name>(spec)`, through `lib.kit.skin.draw`):")
p()
p("| widget | class | variants |")
p("|---|---|---|")
for _, e in ipairs(contract.widgets.display) do p(("| `%s` | %s | %s |"):format(e.name, e.adw or "", list(e.variants))) end

p()
p("### Composites")
p()
p("Shared by every theme, built only from archetypes, in")
p("`library/lib/kit/composites/` (`widgets.<name>(spec)`, or")
p("`require(\"lib.kit.composites\").<name>(spec)`).")
local composites = {}
for _, list in ipairs { contract.widgets.composites, contract.windows.composites } do
  for _, c in ipairs(list) do composites[#composites + 1] = c end
end
table.sort(composites, function(a, b) return a.name < b.name end)
for _, c in ipairs(composites) do
  p()
  p("#### " .. c.name .. (c.adw and (" (" .. c.adw .. ")") or ""))
  p()
  if #c.parts > 0 then
    p("Built from " .. list(c.parts) .. (c.variants and ("; variants: " .. list(c.variants)) or "") .. ".")
    p()
  end
  p(head("library/lib/kit/composites/" .. (ROWS[c.name] and "rows/" or "") .. c.name .. ".lua"))
end

p()
p("### Shell widgets")
p()
p("What a desktop shell needs that libadwaita lacks, each for the surface that")
p("needs it.")
for _, s in ipairs(contract.shell.composites) do
  p()
  p("#### " .. s.name)
  p()
  p("For " .. s.surface .. "; built from " .. list(s.parts) .. ".")
  p()
  p(head("library/lib/kit/composites/" .. s.name .. ".lua"))
end

p()
p("### Shell controls")
p()
p("Drawings every skin gives by name, `kit.skins.<name>(...)`, for a shell's own")
p("controls (`t` a Press's state where a control has one, `spec` its settings):")
p()
p("| control | called with | draws |")
p("|---|---|---|")
for _, s in ipairs(contract.shell.controls) do p(("| `%s` | %s | %s |"):format(s.name, list(s.args), s.draws)) end

p()
p("### The editor group")
p()
p("The Canvas and Dock archetypes, for editor-like applications; a theme may")
p("skip the group (`morf check --kit` warns of what it lacks).")
for _, name in ipairs { "Canvas", "Dock" } do archetype(name, contract.widgets.editor[name]) end
return table.concat(out, "\n")
