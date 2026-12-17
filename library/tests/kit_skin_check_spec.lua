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
