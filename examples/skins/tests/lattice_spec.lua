-- Lattice (examples/skins/lattice), a whole skin written in Lua with its
-- own shape in WGSL, copied into the run's scratch site folder and chosen
-- in the appearance file: the gallery's buttons and toggles in it are
-- hexagonal plates that take a press only on the hexagon, and a bar's
-- panel is one whose input region the shape's Lua twin cuts.
--
--     MORF_SPEC_FILTER=lattice_spec cargo test -p morf --test example_specs
local test = morf.test

local HERE = morf.paths.shell()
local FILES = { "skin.lua", "palette.lua", "tokens.lua", "motion.lua", "shape.lua", "draw.lua" }

-- The gallery, and what its kit's tokens hold.
local GALLERY = [==[
  require("app")
  local tokens = require("lib.kit.tokens")
  morf.ipc["lattice-tokens"] = function() return tokens.shape("corner").small.kind, tokens.all().extra.slant end
]==]

-- A bar along the top: a panel on the hexagon, and the hexagon's region
-- as the surface's input region, row by row.
local BAR = [==[
  local ui = require("morf.ui")
  morf.surface.namespace = "lattice-bar"
  morf.surface.anchors = { top = true, left = true }
  morf.surface.width, morf.surface.height = 1280, 44
  morf.surface.layer = "top"
  morf.surface.keyboard_focus = "none"
  local live = require("lib.kit.live")
  live.start()
  local shape = require("skins.lattice.shape")
  local region = shape.region { width = 1280, height = 44 }
  morf.surface.mask = region
  local rows = {}
  local function walk(r)
    if (r.width or 0) > 0 and (r.height or 0) > 0 then rows[#rows + 1] = r end
    for _, child in ipairs(r.regions or {}) do walk(child) end
  end
  walk(region)
  table.sort(rows, function(a, b) return a.y < b.y end)
  morf.ipc["lattice-rows"] = function(i) return #rows, rows[i].x, rows[i].width end
  local w = require("lib.kit.widgets")
  local root = ui.Rect { width = 1280, height = 44, color = "transparent",
    (w.panel { id = "bar", edge = "top", size = 44, width = 1280 }) }
  live.surface(root)
]==]

local function install()
  local site = morf.env("XDG_DATA_HOME") .. "/morf/site/skins/lattice"
  morf.fs.mkdir(site, { parents = true })
  for _, name in ipairs(FILES) do
    morf.fs.write(site .. "/" .. name, morf.fs.read(HERE .. "/../lattice/" .. name))
  end
  local dir = morf.env("XDG_CONFIG_HOME") .. "/morf"
  morf.fs.mkdir(dir, { parents = true })
  morf.fs.write(dir .. "/appearance.json", '{ "skin": "lattice" }')
end

-- What was logged as a warning or worse, past the layout's lints.
local function errors()
  local out = {}
  for _, e in ipairs(test.logs("warn")) do
    local text = tostring(e.message or e.text or e)
    if not text:match("^lint:") then out[#out + 1] = text end
  end
  return table.concat(out, "\n")
end

local function open(page)
  install()
  test.source(GALLERY, { size = { 1280, 900 }, runtime_path = { HERE .. "/../../apps/adwaita" } })
  test.settle(1500)
  test.eq(test.ipc("gallery-skin"), "lattice")
  test.ipc("gallery-page", page)
  test.settle(1500)
end

-- The node `id` whose box holds the middle of the text `text`.
local function under(text, id)
  local label = test.get { text = text, visible = true }
  local x, y = label.x + label.width / 2, label.y + label.height / 2
  for _, node in ipairs(test.find_all { id = id }) do
    if x >= node.x and x <= node.x + node.width and y >= node.y and y <= node.y + node.height then return node end
  end
end

local function children(node, element)
  local out = {}
  for _, child in ipairs(test.nodes()) do
    if child.parent == node.handle and child.element == element then out[#out + 1] = child end
  end
  return out
end

-- The layers of surface `node`'s field (the node, or the one under it
-- when it holds more): at least `least`, each on the hexagon.
local function hexagonal(node, what, least)
  test.truthy(node, what .. ": its surface")
  local field = node.element == "Sdf" and node or children(node, "Sdf")[1]
  test.truthy(field, what .. ": its field")
  local layers = children(field, "SdfShape")
  test.truthy(#layers >= least, ("%s: %d layers, fewer than %d"):format(what, #layers, least))
  for _, layer in ipairs(layers) do test.eq(layer.id, "lattice-hex", what .. ": a layer off the hexagon") end
end

test.it("takes its tokens and draws buttons on the hexagon", function()
  open("buttons")
  local corner, slant = test.ipc("lattice-tokens")
  test.eq(corner, "chamfer", "a small corner")
  test.eq(slant, 0.35, "the plates' slant")
  for _, label in ipairs { "Regular", "Suggested", "Destructive" } do hexagonal(under(label, "lattice-plate"), label, 3) end
  test.eq(under("Flat", "lattice-plate"), nil, "a flat button keeps base's ground")
  test.eq(errors(), "", "warnings or errors were logged")
end)

test.it("toggles only on a press inside the hexagon", function()
  open("controls")
  local NAME = "Toggle Indeterminate Pulse"
  local plate = under(NAME, "lattice-plate")
  hexagonal(plate, "the toggle", 4)
  local function checked() return test.accessible({ name = NAME })[1].checked end
  local on = { surface = plate.surface }
  test.eq(checked(), false, "at first")
  local cx, cy = plate.x + 3, plate.y + 3
  test.move(cx, cy, on)
  test.click(cx, cy, on)
  test.settle(300)
  test.eq(checked(), false, "a press on the corner off the hexagon")
  test.move(plate)
  test.click(plate)
  test.settle(300)
  test.eq(checked(), true, "a press in the middle")
  test.eq(errors(), "", "warnings or errors were logged")
end)

test.it("draws a panel on the hexagon its input region follows", function()
  install()
  test.source(BAR, { size = { 1280, 44 } })
  test.settle(1500)
  hexagonal(test.get { id = "lattice-panel" }, "the panel", 1)
  local count, x, width = test.ipc("lattice-rows", 1)
  test.eq(count, 44, "a row of the region per pixel row")
  test.truthy(x > 10 and width < 1260, "the top row starts past the slant")
  local _, mx, mw = test.ipc("lattice-rows", 23)
  test.eq(mx, 0, "the middle row from the left edge")
  test.eq(mw, 1280, "the middle row to the right edge")
  test.eq(errors(), "", "warnings or errors were logged")
end)
