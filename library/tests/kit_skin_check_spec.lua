-- `lib.kit.check.skin` and its parts: what `morf check --skin` reports.
local test = morf.test

local function run(source)
  test.load { source = source }
  return test.ipc("out")
end

test.it("passes every shipped skin in each variant", function()
  test.load { source = [[
    morf.ipc.out = function(id) return table.concat(require("lib.kit.check").skin(id), "\n") end
  ]] }
  for _, id in ipairs { "base", "adwaita", "pixel", "tsugumori", "material" } do
    test.eq(test.ipc("out", id), "", id)
  end
end)

test.it("holds an ink under its ratio to the ground it sits on", function()
  local out = run [[
    morf.ipc.out = function()
      local kit = { tokens = { roles = { surface = "#ffffff", ink = "#202020", ink_dim = "#d0d0d0",
        accent_fill = "#3070f0", accent_ink = "#ffffff80" } } }
      local problems = require("lib.kit.check").contrast(kit, {})
      return table.concat(problems, "\n")
    end
  ]]
  test.eq(out:find("contrast ink_dim on surface is 1.5", 1, true) ~= nil, true, out)
  test.eq(out:find("contrast accent_ink on accent_fill", 1, true) ~= nil, true, out)
  test.eq(out:find("contrast ink on surface", 1, true), nil, out)
end)

test.it("turns a shortfall the package accepts into a note", function()
  local out = run [[
    morf.ipc.out = function()
      local kit = { tokens = { roles = { surface = "#ffffff", accent_fill = "#3584e4", accent_ink = "#ffffff" } } }
      local problems, notes = require("lib.kit.check").contrast(kit, { accent_ink = 3.5 })
      return #problems .. " " .. table.concat(notes, "\n")
    end
  ]]
  test.eq(out:sub(1, 2), "0 ", out)
  test.eq(out:find("(accepted)", 1, true) ~= nil, true, out)
end)

test.it("names a missing verb and one no verb is called", function()
  local out = run [[
    morf.ipc.out = function()
      local motion = {}
      for _, name in ipairs(require("lib.kit.motion").VERBS) do motion[name] = function() end end
      motion.press = nil
      local kit = { motion = motion, package = { motion = { wobble = function() end } } }
      return table.concat(require("lib.kit.check").verbs(kit), "\n")
    end
  ]]
  test.eq(out, "it replaces wobble, which is no verb\nmotion verb press is missing")
end)

test.it("refuses a package that is not there", function()
  local out = run [[
    morf.ipc.out = function()
      return table.concat(require("lib.kit.check").skin("nowhere"), "\n")
    end
  ]]
  test.eq(out:find("^refused: its manifest did not load") ~= nil, true, out)
end)

test.it("holds the shape tokens to what the contract takes", function()
  local out = run [[
    morf.ipc.out = function()
      local shape = {}
      for k, v in pairs(require("skins.base.tokens").shape) do shape[k] = v end
      shape.corner = { none = { kind = "round", radius = 0 }, small = { kind = "wavy", radius = 6 },
        medium = { kind = "round", radius = -1 }, large = { kind = "round", radius = 12 } }
      shape.edge, shape.edge_grid, shape.seam = "fuzzy", 0, { profile = "chamfer" }
      shape.pill, shape.lift, shape.field, shape.fab = "oval", "float", "round", "blob"
      shape.depth = { shadow = { offset_y = 1, blur = 6, spread = 0, opacity = 2 } }
      return table.concat(require("lib.kit.check").shape({ tokens = { shape = shape } }), "\n")
    end
  ]]
  for _, problem in ipairs {
    "token shape.corner.small.kind is not one of round, chamfer, notch, square, steps",
    "token shape.corner.medium.radius is not a number of 0 or more",
    "token shape.corner.full is not a { kind, radius }",
    "token shape.edge is not one of smooth, hard, grid",
    "token shape.edge_grid is not a number of 1 or more",
    "token shape.seam.blend is not a number of 0 or more",
    "token shape.depth.shadow.opacity is not a number from 0 to 1",
    "token shape.depth.glow.blur is not a number from 0 up",
    "token shape.pill is not one of round, cut, square",
    "token shape.lift is not one of shade, outline",
    "token shape.field is not one of box, pill",
    "token shape.fab is not one of disc, box",
  } do
    test.eq(out:find(problem, 1, true) ~= nil, true, problem .. " in:\n" .. out)
  end
  test.eq(out:find("corner.none", 1, true), nil, out)
end)

test.it("passes the shipped skins' shape tokens, each its own look", function()
  local out = run [[
    morf.ipc.out = function()
      local check, line = require("lib.kit.check"), {}
      for _, id in ipairs { "base", "adwaita", "material", "tsugumori", "pixel" } do
        local shape = require("skins." .. id .. ".tokens").shape
        local problems = check.shape({ tokens = { shape = shape } })
        line[#line + 1] = ("%s:%s:%s:%s:%d"):format(id, shape.corner.medium.kind, shape.edge, shape.seam.profile,
          #problems)
      end
      return table.concat(line, " ")
    end
  ]]
  test.eq(out, "base:round:smooth:quadratic:0 adwaita:round:smooth:circular:0 material:round:smooth:quadratic:0 "
    .. "tsugumori:chamfer:hard:chamfer:0 pixel:round:smooth:quadratic:0")
end)
