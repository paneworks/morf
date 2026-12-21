-- morf's build recipes (library-only Rust + Lua UI engine workspace).
--
--   make            list recipes
--   make build      compile the workspace
--   make test       run Rust tests, Lua specs, and skin/kit checks
--   make verify     full local verification gate

local make = oslo.make

local NAME = "morf"
local VERSION = oslo.fs.read("Cargo.toml"):match('\nversion%s*=%s*"([^"]+)"')
assert(VERSION, "Cargo.toml is missing its workspace version")

local function need(tool, why)
  assert(oslo.run{ "sh", "-c", "command -v " .. tool, capture = true }.ok, why)
end

make.recipe{ name = "version", desc = "what this checkout calls itself",
             run = function() print(("%s v%s"):format(NAME, VERSION)) end }

make.recipe{
  name = "release",
  desc = "cut a version: --type patch | minor | major | M.m.p",
  params = { { "--type", desc = "patch | minor | major | M.m.p" } },
  run = function(a)
    need("git-rel", "git-rel is not installed; install it first")
    assert(type(a.type) == "string",
           "which release? make release --type patch|minor|major|M.m.p")
    sh.git("rel", a.type)
  end,
}

make.recipe{
  name = "changelog",
  desc = "regenerate CHANGELOG.md",
  run = function()
    need("git-cliff", "git-cliff is not installed; install it first")
    sh.git("cliff", "-o", "CHANGELOG.md")
  end,
}

make.recipe{ name = "build", desc = "compile the workspace",
             run = function() sh.cargo("build", "--release", "--workspace") end }
make.alias("b", "build")

make.recipe{
  name = "lua-test",
  desc = "run library and example Lua specs and shipped skin/kit contract checks",
  run = function()
    sh.cargo("test", "-p", "morf", "--test", "lua_specs", "--test", "example_specs", "--test", "skin_checks")
  end,
}

make.recipe{ name = "test", desc = "run the workspace test suite",
             run = function() sh.cargo("test", "--workspace", "--all-targets") end }
make.alias("t", "test")

make.recipe{ name = "test-all", desc = "run the suite with every feature enabled",
             run = function() sh.cargo("test", "--workspace", "--all-targets", "--all-features") end }

make.recipe{ name = "check", desc = "type-check every target",
             run = function() sh.cargo("check", "--workspace", "--all-targets") end }

make.recipe{ name = "check-all", desc = "type-check every target with every feature",
             run = function() sh.cargo("check", "--workspace", "--all-targets", "--all-features") end }

make.recipe{ name = "clippy", desc = "run clippy with warnings denied",
             run = function()
               sh.cargo("clippy", "--workspace", "--all-targets", "--all-features", "--", "-Dwarnings")
             end }

make.recipe{
  name = "rustdoc",
  desc = "build rustdoc with warnings denied",
  run = function()
    local built = oslo.run{ "env", "RUSTDOCFLAGS=-Dwarnings",
                            "cargo", "doc", "--workspace", "--all-features", "--no-deps" }
    assert(built.ok, "rustdoc failed")
  end,
}

make.recipe{ name = "fmt", desc = "format the workspace",
             run = function() sh.cargo("fmt", "--all") end }

make.recipe{ name = "fmt-check", desc = "fail if anything is unformatted",
             run = function() sh.cargo("fmt", "--all", "--", "--check") end }

make.recipe{
  name = "rust-loc-check",
  desc = "fail when a Rust source exceeds 500 lines",
  run = function()
    local listed = oslo.run{
      "git", "ls-files", "--cached", "--others", "--exclude-standard", "--", "*.rs",
      capture = true,
    }
    assert(listed.ok, "could not inventory Rust sources")
    local oversized = {}
    for path in (listed.out or ""):gmatch("[^\n]+") do
      if not path:match("^vendor/") then
        local source = oslo.fs.read(path) or ""
        local _, lines = source:gsub("\n", "")
        if #source > 0 and source:sub(-1) ~= "\n" then lines = lines + 1 end
        if lines > 500 then
          oversized[#oversized + 1] = ("%s: %d lines"):format(path, lines)
        end
      end
    end
    table.sort(oversized)
    assert(#oversized == 0,
           "Rust sources exceed 500 lines:\n" .. table.concat(oversized, "\n"))
  end,
}

make.recipe{
  name = "layer-check",
  desc = "enforce crate layering (tools/layers.py)",
  run = function()
    assert(oslo.run{ "python3", "tools/layers.py", "--strict" }.ok,
           "a crate breaks the layering; see tools/layers.py")
  end,
}

make.recipe{
  name = "docs-check",
  desc = "check docs/UI.md, IO.md and SKINS.md against emitted Lua types",
  run = function()
    sh.cargo("build", "-p", "morf", "--example", "morf_dev")
    assert(oslo.run{ "env", "MORF_BIN=target/debug/examples/morf_dev", "python3", "tools/test_docs_check.py" }.ok,
           "docs_check unit tests failed")
    assert(oslo.run{ "env", "MORF_BIN=target/debug/examples/morf_dev", "python3", "tools/docs_check.py", "--strict" }.ok,
           "documentation disagrees with engine; see tools/docs_check.py")
  end,
}

make.recipe{
  name = "gpu-smoke",
  desc = "initialize the GPU and submit an SDF frame",
  run = function()
    sh.cargo("build", "--release", "--package", "morf-render", "--example", "gpu_smoke")
    local command = { "target/release/examples/gpu_smoke" }
    local wrapper = oslo.run{ "sh", "-c", "command -v nixVulkan", capture = true }
    if wrapper.ok then
      command = { (wrapper.out or ""):match("[^\n]+"), command[1] }
    end
    assert(oslo.run(command).ok, "GPU smoke failed")
  end,
}

make.recipe{
  name = "gpu-test",
  desc = "run the GPU tests, ignored ones too, on lavapipe (software Vulkan)",
  run = function()
    local found = oslo.run{ "sh", "-c", "command -v nixLavapipe", capture = true }
    assert(found.ok, "nixLavapipe is not on PATH; run inside the flake's dev shell")
    local lavapipe = (found.out or ""):match("[^\n]+")
    assert(oslo.run{ lavapipe, "cargo", "test", "-p", "morf-render", "--lib", "--", "--include-ignored" }.ok,
           "morf-render's GPU tests failed on lavapipe")
    assert(oslo.run{ lavapipe, "cargo", "test", "-p", "morf", "--tests" }.ok,
           "morf's drawing suites failed on lavapipe")
  end,
}

make.recipe{
  name = "wayland-smoke",
  desc = "present a layer surface and receive its frame callback",
  run = function()
    sh.cargo("build", "--release", "--package", "morf-desktop", "--example", "layer_smoke")
    local command = { "target/release/examples/layer_smoke" }
    local wrapper = oslo.run{ "sh", "-c", "command -v nixVulkan", capture = true }
    if wrapper.ok then
      command = { (wrapper.out or ""):match("[^\n]+"), command[1] }
    end
    assert(oslo.run(command).ok, "Wayland smoke failed")
  end,
}

make.recipe{
  name = "popup-smoke",
  desc = "present an xdg popup anchored to a layer-surface click",
  run = function()
    sh.cargo("build", "--release", "--package", "morf-app", "--example", "popup_smoke")
    local command = { "target/release/examples/popup_smoke" }
    local wrapper = oslo.run{ "sh", "-c", "command -v nixVulkan", capture = true }
    if wrapper.ok then
      command = { (wrapper.out or ""):match("[^\n]+"), command[1] }
    end
    assert(oslo.run(command).ok, "popup smoke failed")
  end,
}

make.recipe{
  name = "io-smoke",
  desc = "exchange bytes through a Unix-domain socket",
  run = function() sh.cargo("run", "--release", "--package", "morf-io", "--example", "socket_smoke") end,
}

make.recipe{
  name = "dbus-smoke",
  desc = "call and introspect the session message bus",
  run = function()
    sh.cargo("run", "--release", "--package", "morf-io", "--example", "dbus_smoke")
    sh.cargo("run", "--release", "--package", "morf-lua", "--example", "lua_dbus_smoke")
  end,
}

make.recipe{
  name = "pam-smoke",
  desc = "load PAM and reject invalid credentials",
  run = function() sh.cargo("run", "--release", "--package", "morf-system", "--example", "pam_smoke") end,
}

make.recipe{
  name = "udev-smoke",
  desc = "open the native kernel uevent monitor",
  run = function() sh.cargo("run", "--release", "--package", "morf-system", "--example", "udev_smoke") end,
}

make.recipe{ name = "clean", desc = "remove every build output",
             run = function() sh.cargo("clean") end }

make.recipe{ name = "compile", desc = "clean, then build", deps = { "clean", "build" } }
make.alias("c", "compile")

make.recipe{
  name = "verify",
  desc = "run the full local verification gate",
  deps = { "layer-check", "rust-loc-check", "fmt-check", "check", "test",
           "check-all", "test-all", "clippy", "rustdoc" },
}
make.alias("v", "verify")
